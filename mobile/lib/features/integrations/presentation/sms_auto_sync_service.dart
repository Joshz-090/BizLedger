import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/dashboard/data/dashboard_repository.dart';
import 'package:bizledger/features/integrations/data/integration_repository.dart';
import 'package:bizledger/features/integrations/data/sms_native_bridge.dart';
import 'package:bizledger/features/integrations/domain/integration_model.dart';
import 'package:bizledger/features/integrations/presentation/integration_controller.dart';

final smsSyncBusyProvider = StateProvider<bool>((ref) => false);

final smsAutoSyncControllerProvider = Provider<SmsAutoSyncController>((ref) {
  final ctrl = SmsAutoSyncController(ref);
  ref.onDispose(ctrl.dispose);
  return ctrl;
});

/// Coordinates Android background/inbox SMS reading for the user's selected
/// banks/wallets (e.g. Telebirr & CBE) and keeps balances & candidates synced.
class SmsAutoSyncController {
  SmsAutoSyncController(this._ref) {
    _bridge = _ref.read(smsNativeBridgeProvider);
    _sub = _bridge.incomingStream.listen((item) {
      unawaited(_handleIncomingItem(item));
    });
    if (_bridge.isAndroid) {
      _periodicTimer = Timer.periodic(const Duration(minutes: 15), (_) {
        unawaited(syncNow(lookbackDays: 1));
      });
    }
  }

  final Ref _ref;
  late final SmsNativeBridge _bridge;
  StreamSubscription<NativeSmsItem>? _sub;
  Timer? _periodicTimer;
  bool _syncing = false;

  SmsSourceConfigModel? get _androidSource {
    final sources = _ref.read(smsSourcesProvider).valueOrNull;
    if (sources == null) return null;
    for (final s in sources) {
      if (s.sourceType == 'android_sms_limited') return s;
    }
    return null;
  }

  Future<void> syncWatcherConfiguration() async {
    final biz = _ref.read(activeBusinessProvider);
    final src = _androidSource;
    final enabled =
        biz != null &&
        biz.hasPermission('sms:process') &&
        src != null &&
        src.consentGranted &&
        src.isEnabled;
    final providers = src?.selectedProviders ?? const ['telebirr', 'cbe'];
    await _bridge.configureWatcher(enabled: enabled, providers: providers);
  }

  Future<void> _handleIncomingItem(NativeSmsItem item) async {
    await syncNow(lookbackDays: 1, singleItems: [item]);
  }

  Future<SmsBatchSyncResultModel?> enableAutoReader({
    required List<String> selectedProviders,
  }) async {
    final biz = _ref.read(activeBusinessProvider);
    if (biz == null || !biz.hasPermission('sms:process')) return null;

    if (_bridge.isAndroid) {
      final granted = await _bridge.requestSmsPermissions();
      if (!granted) {
        throw StateError(
          'SMS permission is required to read Telebirr and bank messages automatically.',
        );
      }
    }

    final cleanProviders = selectedProviders.isEmpty
        ? const ['telebirr', 'cbe']
        : selectedProviders;

    await _ref
        .read(integrationRepositoryProvider)
        .updateSmsSource(biz.id, 'android_sms_limited', {
          'consent_granted': true,
          'is_enabled': true,
          'selected_providers': cleanProviders,
        });

    await _bridge.configureWatcher(enabled: true, providers: cleanProviders);
    _ref.invalidate(smsSourcesProvider);
    return syncNow(lookbackDays: 1, forceProviders: cleanProviders);
  }

  Future<void> disableAutoReader() async {
    final biz = _ref.read(activeBusinessProvider);
    await _bridge.configureWatcher(enabled: false, providers: const []);
    if (biz != null && biz.hasPermission('sms:process')) {
      await _ref
          .read(integrationRepositoryProvider)
          .updateSmsSource(biz.id, 'android_sms_limited', {
            'consent_granted': false,
            'is_enabled': false,
          });
      _ref.invalidate(smsSourcesProvider);
    }
  }

  Future<SmsBatchSyncResultModel?> updateSelectedProviders(
    List<String> providers,
  ) async {
    final biz = _ref.read(activeBusinessProvider);
    if (biz == null || !biz.hasPermission('sms:process')) return null;
    if (providers.isEmpty) {
      throw StateError('Select at least one provider (e.g. Telebirr or CBE).');
    }

    await _ref
        .read(integrationRepositoryProvider)
        .updateSmsSource(biz.id, 'android_sms_limited', {
          'selected_providers': providers,
        });
    _ref.invalidate(smsSourcesProvider);

    final src = _androidSource;
    final isActive = src != null && src.consentGranted && src.isEnabled;
    await _bridge.configureWatcher(enabled: isActive, providers: providers);
    _ref.invalidate(smsBalancesProvider);

    if (isActive) {
      return syncNow(lookbackDays: 1, forceProviders: providers);
    }
    return null;
  }

  /// Drains queued background messages + scans recent inbox SMS (default 1 day) matching selected providers.
  Future<SmsBatchSyncResultModel?> syncNow({
    int lookbackDays = 1,
    List<NativeSmsItem>? singleItems,
    List<String>? forceProviders,
  }) async {
    if (_syncing) return null;
    final biz = _ref.read(activeBusinessProvider);
    if (biz == null || !biz.hasPermission('sms:process')) return null;

    final src = _androidSource;
    if (forceProviders == null &&
        (src == null || !src.consentGranted || !src.isEnabled)) {
      return null;
    }

    if (!_bridge.isAndroid) return null;
    final permOk = await _bridge.hasSmsPermissions();
    if (!permOk) return null;

    _syncing = true;
    _ref.read(smsSyncBusyProvider.notifier).state = true;
    try {
      final providers = forceProviders ??
          src?.selectedProviders ??
          const ['telebirr', 'cbe'];
      await _bridge.configureWatcher(enabled: true, providers: providers);

      final pending = await _bridge.drainPendingMessages();
      final sinceMs = DateTime.now()
          .subtract(Duration(days: lookbackDays))
          .millisecondsSinceEpoch;
      final inbox = await _bridge.scanInbox(
        providers: providers,
        sinceMs: sinceMs,
        limit: 50,
      );

      final combined = <String, NativeSmsItem>{};
      for (final m in [...?singleItems, ...pending, ...inbox]) {
        final key =
            '${m.sender}|${m.body.trim().hashCode}|${m.receivedAt.millisecondsSinceEpoch}';
        combined[key] = m;
      }

      if (combined.isEmpty) {
        _ref.invalidate(smsBalancesProvider);
        return null;
      }

      final payloadMsgs = combined.values
          .take(50)
          .map((e) => e.toSyncPayload())
          .toList();

      final result = await _ref
          .read(integrationRepositoryProvider)
          .syncSmsBatch(biz.id, payloadMsgs);

      _ref.invalidate(smsBalancesProvider);
      _ref.invalidate(smsCandidatesProvider);
      _ref.invalidate(dashboardOverviewProvider);
      return result;
    } finally {
      _syncing = false;
      _ref.read(smsSyncBusyProvider.notifier).state = false;
    }
  }

  void dispose() {
    _periodicTimer?.cancel();
    _sub?.cancel();
  }
}
