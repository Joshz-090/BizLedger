import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/integrations/data/integration_repository.dart';
import 'package:bizledger/features/integrations/data/sms_native_bridge.dart';
import 'package:bizledger/features/integrations/domain/integration_model.dart';

final smsNativeBridgeProvider = Provider<SmsNativeBridge>((ref) {
  return SmsNativeBridge();
});

final smsSourcesProvider = FutureProvider<List<SmsSourceConfigModel>>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  if (biz == null) return const [];
  return ref.read(integrationRepositoryProvider).listSmsSources(biz.id);
});

final smsBalancesProvider = FutureProvider<SmsProviderBalanceSummaryModel?>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  if (biz == null || !biz.hasPermission('sms:read')) return null;
  return ref.read(integrationRepositoryProvider).getSmsBalances(biz.id);
});

final smsCandidateFilterProvider = StateProvider<String?>((ref) => 'pending');

final smsCandidatesProvider = FutureProvider<List<TransactionCandidateModel>>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  final status = ref.watch(smsCandidateFilterProvider);
  if (biz == null) return const [];
  return ref
      .read(integrationRepositoryProvider)
      .listSmsCandidates(biz.id, status: status);
});

final integrationProvidersCatalogProvider =
    FutureProvider<List<IntegrationProviderModel>>((ref) async {
      return ref.read(integrationRepositoryProvider).listProviders();
    });

final businessIntegrationsProvider =
    FutureProvider<List<BusinessIntegrationModel>>((ref) async {
      final biz = ref.watch(activeBusinessProvider);
      if (biz == null) return const [];
      return ref
          .read(integrationRepositoryProvider)
          .listBusinessIntegrations(biz.id);
    });

final integrationSyncLogsProvider =
    FutureProvider<List<IntegrationSyncLogModel>>((ref) async {
      final biz = ref.watch(activeBusinessProvider);
      if (biz == null) return const [];
      return ref.read(integrationRepositoryProvider).listSyncLogs(biz.id);
    });
