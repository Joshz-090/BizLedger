import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/core/api/api_client.dart';
import 'package:bizledger/features/ai/domain/ai_model.dart';
import 'package:bizledger/features/authentication/data/auth_repository.dart';

abstract class AIRepository {
  Future<List<AIConversationModel>> listConversations(String businessId);
  Future<AIConversationModel> createConversation(
    String businessId, {
    String? title,
  });
  Future<AIConversationModel> renameConversation(
    String businessId,
    String conversationId,
    String title,
  );
  Future<void> deleteConversation(String businessId, String conversationId);
  Future<List<AIMessageModel>> listMessages(
    String businessId,
    String conversationId,
  );
  Future<AIChatTurnModel> sendMessage(
    String businessId,
    String conversationId,
    String content,
  );
  Future<List<AISuggestionModel>> getSuggestions(String businessId);
  Future<AIInsightsResponseModel> getInsights(String businessId);
  Future<AIUsageSummaryModel> getUsage(String businessId);
  Future<List<AIActionProposalModel>> listProposals(
    String businessId, {
    String? status,
  });
  Future<AIActionProposalModel> approveProposal(
    String businessId,
    String proposalId,
  );
  Future<AIActionProposalModel> rejectProposal(
    String businessId,
    String proposalId, {
    String? reason,
  });
}

class RemoteAIRepository implements AIRepository {
  RemoteAIRepository(this._api);

  final ApiClient _api;

  @override
  Future<List<AIConversationModel>> listConversations(String businessId) async {
    final json =
        await _api.get('/businesses/$businessId/ai/conversations')
            as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    return list
        .map((e) => AIConversationModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<AIConversationModel> createConversation(
    String businessId, {
    String? title,
  }) async {
    final json = await _api.post(
      '/businesses/$businessId/ai/conversations',
      data: {'title': ?title},
    ) as Map<String, dynamic>;
    return AIConversationModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<AIConversationModel> renameConversation(
    String businessId,
    String conversationId,
    String title,
  ) async {
    final json = await _api.patch(
      '/businesses/$businessId/ai/conversations/$conversationId',
      data: {'title': title},
    ) as Map<String, dynamic>;
    return AIConversationModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<void> deleteConversation(
    String businessId,
    String conversationId,
  ) async {
    await _api.delete('/businesses/$businessId/ai/conversations/$conversationId');
  }

  @override
  Future<List<AIMessageModel>> listMessages(
    String businessId,
    String conversationId,
  ) async {
    final json = await _api.get(
      '/businesses/$businessId/ai/conversations/$conversationId/messages',
    ) as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    return list
        .map((e) => AIMessageModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<AIChatTurnModel> sendMessage(
    String businessId,
    String conversationId,
    String content,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/ai/conversations/$conversationId/messages',
      data: {'content': content},
    ) as Map<String, dynamic>;
    return AIChatTurnModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<List<AISuggestionModel>> getSuggestions(String businessId) async {
    final json =
        await _api.get('/businesses/$businessId/ai/suggestions')
            as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    return list
        .map((e) => AISuggestionModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<AIInsightsResponseModel> getInsights(String businessId) async {
    final json =
        await _api.get('/businesses/$businessId/ai/insights')
            as Map<String, dynamic>;
    return AIInsightsResponseModel.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }

  @override
  Future<AIUsageSummaryModel> getUsage(String businessId) async {
    final json =
        await _api.get('/businesses/$businessId/ai/usage')
            as Map<String, dynamic>;
    return AIUsageSummaryModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<List<AIActionProposalModel>> listProposals(
    String businessId, {
    String? status,
  }) async {
    final json = await _api.get(
      '/businesses/$businessId/ai/proposals',
      queryParameters: {
        'status': ?status,
      },
    ) as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    return list
        .map((e) => AIActionProposalModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<AIActionProposalModel> approveProposal(
    String businessId,
    String proposalId,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/ai/proposals/$proposalId/approve',
    ) as Map<String, dynamic>;
    return AIActionProposalModel.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }

  @override
  Future<AIActionProposalModel> rejectProposal(
    String businessId,
    String proposalId, {
    String? reason,
  }) async {
    final json = await _api.post(
      '/businesses/$businessId/ai/proposals/$proposalId/reject',
      data: {'reason': ?reason},
    ) as Map<String, dynamic>;
    return AIActionProposalModel.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }
}

final aiRepositoryProvider = Provider<AIRepository>(
  (ref) => RemoteAIRepository(ref.watch(apiClientProvider)),
);
