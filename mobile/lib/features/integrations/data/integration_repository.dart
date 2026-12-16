import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/core/api/api_client.dart';
import 'package:bizledger/features/authentication/data/auth_repository.dart';
import 'package:bizledger/features/integrations/domain/integration_model.dart';

abstract class IntegrationRepository {
  Future<List<SmsSourceConfigModel>> listSmsSources(String businessId);
  Future<SmsSourceConfigModel> updateSmsSource(
    String businessId,
    String sourceType,
    Map<String, dynamic> body,
  );
  Future<TransactionCandidateModel> submitSmsMessage(
    String businessId, {
    required String messageText,
    String inputMethod = 'manual_paste',
    String? senderLabel,
  });
  Future<List<TransactionCandidateModel>> listSmsCandidates(
    String businessId, {
    String? status,
  });
  Future<TransactionCandidateModel> confirmSmsCandidate(
    String businessId,
    String candidateId,
    Map<String, dynamic> body,
  );
  Future<TransactionCandidateModel> rejectSmsCandidate(
    String businessId,
    String candidateId,
    String reason,
  );
  Future<SmsProviderBalanceSummaryModel> getSmsBalances(String businessId);
  Future<SmsBatchSyncResultModel> syncSmsBatch(
    String businessId,
    List<Map<String, dynamic>> messages, {
    String inputMethod = 'android_sms_limited',
  });
  Future<List<IntegrationProviderModel>> listProviders();
  Future<List<BusinessIntegrationModel>> listBusinessIntegrations(
    String businessId,
  );
  Future<BusinessIntegrationModel> configureIntegration(
    String businessId,
    String providerCode,
    Map<String, dynamic> body,
  );
  Future<(bool, String)> testIntegration(
    String businessId,
    String providerCode,
  );
  Future<int> importCsvTransactions(
    String businessId,
    String csvContent, {
    String? providerHint,
  });
  Future<List<IntegrationSyncLogModel>> listSyncLogs(String businessId);
}

class RemoteIntegrationRepository implements IntegrationRepository {
  RemoteIntegrationRepository(this._api);

  final ApiClient _api;

  @override
  Future<List<SmsSourceConfigModel>> listSmsSources(String businessId) async {
    final json =
        await _api.get('/businesses/$businessId/sms-intelligence/sources')
            as Map<String, dynamic>;
    return (json['data'] as List<dynamic>)
        .map((e) => SmsSourceConfigModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<SmsSourceConfigModel> updateSmsSource(
    String businessId,
    String sourceType,
    Map<String, dynamic> body,
  ) async {
    final json = await _api.patch(
      '/businesses/$businessId/sms-intelligence/sources/$sourceType',
      data: body,
    ) as Map<String, dynamic>;
    return SmsSourceConfigModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<TransactionCandidateModel> submitSmsMessage(
    String businessId, {
    required String messageText,
    String inputMethod = 'manual_paste',
    String? senderLabel,
  }) async {
    final json = await _api.post(
      '/businesses/$businessId/sms-intelligence/messages',
      data: {
        'message_text': messageText,
        'input_method': inputMethod,
        'sender_label': ?senderLabel,
      },
    ) as Map<String, dynamic>;
    return TransactionCandidateModel.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }

  @override
  Future<List<TransactionCandidateModel>> listSmsCandidates(
    String businessId, {
    String? status,
  }) async {
    final json = await _api.get(
      '/businesses/$businessId/sms-intelligence/candidates',
      queryParameters: {
        if (status != null && status.isNotEmpty) 'status': status,
      },
    ) as Map<String, dynamic>;
    return (json['data'] as List<dynamic>)
        .map(
          (e) => TransactionCandidateModel.fromJson(e as Map<String, dynamic>),
        )
        .toList();
  }

  @override
  Future<TransactionCandidateModel> confirmSmsCandidate(
    String businessId,
    String candidateId,
    Map<String, dynamic> body,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/sms-intelligence/candidates/$candidateId/confirm',
      data: body,
    ) as Map<String, dynamic>;
    return TransactionCandidateModel.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }

  @override
  Future<TransactionCandidateModel> rejectSmsCandidate(
    String businessId,
    String candidateId,
    String reason,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/sms-intelligence/candidates/$candidateId/reject',
      data: {'reason': reason},
    ) as Map<String, dynamic>;
    return TransactionCandidateModel.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }

  @override
  Future<SmsProviderBalanceSummaryModel> getSmsBalances(
    String businessId,
  ) async {
    final json =
        await _api.get('/businesses/$businessId/sms-intelligence/balances')
            as Map<String, dynamic>;
    return SmsProviderBalanceSummaryModel.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }

  @override
  Future<SmsBatchSyncResultModel> syncSmsBatch(
    String businessId,
    List<Map<String, dynamic>> messages, {
    String inputMethod = 'android_sms_limited',
  }) async {
    final json = await _api.post(
      '/businesses/$businessId/sms-intelligence/sync-batch',
      data: {'input_method': inputMethod, 'messages': messages},
    ) as Map<String, dynamic>;
    return SmsBatchSyncResultModel.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }

  @override
  Future<List<IntegrationProviderModel>> listProviders() async {
    final json =
        await _api.get('/integrations/providers') as Map<String, dynamic>;
    return (json['data'] as List<dynamic>)
        .map(
          (e) => IntegrationProviderModel.fromJson(e as Map<String, dynamic>),
        )
        .toList();
  }

  @override
  Future<List<BusinessIntegrationModel>> listBusinessIntegrations(
    String businessId,
  ) async {
    final json =
        await _api.get('/businesses/$businessId/integrations')
            as Map<String, dynamic>;
    return (json['data'] as List<dynamic>)
        .map(
          (e) => BusinessIntegrationModel.fromJson(e as Map<String, dynamic>),
        )
        .toList();
  }

  @override
  Future<BusinessIntegrationModel> configureIntegration(
    String businessId,
    String providerCode,
    Map<String, dynamic> body,
  ) async {
    final json = await _api.put(
      '/businesses/$businessId/integrations/$providerCode',
      data: body,
    ) as Map<String, dynamic>;
    return BusinessIntegrationModel.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }

  @override
  Future<(bool, String)> testIntegration(
    String businessId,
    String providerCode,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/integrations/$providerCode/test',
    ) as Map<String, dynamic>;
    final d = json['data'] as Map<String, dynamic>;
    return (d['ok'] as bool? ?? false, d['message'] as String? ?? '');
  }

  @override
  Future<int> importCsvTransactions(
    String businessId,
    String csvContent, {
    String? providerHint,
  }) async {
    final json = await _api.post(
      '/businesses/$businessId/integrations/csv/import',
      data: {
        'csv_content': csvContent,
        'provider_hint': ?providerHint,
      },
    ) as Map<String, dynamic>;
    return ((json['data'] as Map<String, dynamic>)['rows_imported'] as num)
        .toInt();
  }

  @override
  Future<List<IntegrationSyncLogModel>> listSyncLogs(String businessId) async {
    final json =
        await _api.get('/businesses/$businessId/integrations/logs')
            as Map<String, dynamic>;
    return (json['data'] as List<dynamic>)
        .map((e) => IntegrationSyncLogModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}

final integrationRepositoryProvider = Provider<IntegrationRepository>(
  (ref) => RemoteIntegrationRepository(ref.watch(apiClientProvider)),
);
