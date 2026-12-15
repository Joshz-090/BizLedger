import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/notifications/data/notification_repository.dart';
import 'package:bizledger/features/notifications/domain/notification_model.dart';

final notificationsUnreadOnlyProvider = StateProvider<bool>((ref) => false);

final notificationsListProvider =
    FutureProvider.autoDispose<List<AppNotificationModel>>((ref) async {
  final biz = ref.watch(activeBusinessProvider);
  if (biz == null) return const [];
  final unreadOnly = ref.watch(notificationsUnreadOnlyProvider);
  return ref
      .read(notificationRepositoryProvider)
      .listNotifications(biz.id, unreadOnly: unreadOnly);
});

final notificationPreferencesProvider =
    FutureProvider.autoDispose<List<NotificationPreferenceModel>>((ref) async {
  final biz = ref.watch(activeBusinessProvider);
  if (biz == null) return const [];
  return ref.read(notificationRepositoryProvider).getPreferences(biz.id);
});

class NotificationActions {
  NotificationActions(this._ref);
  final Ref _ref;

  String get _businessId {
    final biz = _ref.read(activeBusinessProvider);
    if (biz == null) throw StateError('No active business selected');
    return biz.id;
  }

  Future<({int createdCount, int totalUnread})> scanAlerts() async {
    final result = await _ref
        .read(notificationRepositoryProvider)
        .scanAlerts(_businessId);
    _ref.invalidate(notificationsListProvider);
    return result;
  }

  Future<void> markRead(String notificationId) async {
    await _ref
        .read(notificationRepositoryProvider)
        .markRead(_businessId, notificationId);
    _ref.invalidate(notificationsListProvider);
  }

  Future<int> markAllRead() async {
    final count = await _ref
        .read(notificationRepositoryProvider)
        .markAllRead(_businessId);
    _ref.invalidate(notificationsListProvider);
    return count;
  }

  Future<void> updatePreference(
    String category, {
    bool? inAppEnabled,
    bool? emailEnabled,
    bool? pushEnabled,
  }) async {
    await _ref.read(notificationRepositoryProvider).updatePreference(
          _businessId,
          category,
          inAppEnabled: inAppEnabled,
          emailEnabled: emailEnabled,
          pushEnabled: pushEnabled,
        );
    _ref.invalidate(notificationPreferencesProvider);
  }
}

final notificationActionsProvider = Provider<NotificationActions>((ref) {
  return NotificationActions(ref);
});
