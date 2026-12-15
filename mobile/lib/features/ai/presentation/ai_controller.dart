import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/features/ai/data/ai_repository.dart';
import 'package:bizledger/features/ai/domain/ai_model.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';

final aiConversationsProvider = FutureProvider<List<AIConversationModel>>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  if (biz == null) return const [];
  return ref.read(aiRepositoryProvider).listConversations(biz.id);
});

final aiSuggestionsProvider = FutureProvider<List<AISuggestionModel>>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  if (biz == null) return const [];
  return ref.read(aiRepositoryProvider).getSuggestions(biz.id);
});

final aiInsightsProvider = FutureProvider<AIInsightsResponseModel?>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  if (biz == null) return null;
  return ref.read(aiRepositoryProvider).getInsights(biz.id);
});

final aiUsageProvider = FutureProvider<AIUsageSummaryModel?>((ref) async {
  final biz = ref.watch(activeBusinessProvider);
  if (biz == null) return null;
  return ref.read(aiRepositoryProvider).getUsage(biz.id);
});

final aiMessagesProvider =
    FutureProvider.family<List<AIMessageModel>, String>((
      ref,
      conversationId,
    ) async {
      final biz = ref.watch(activeBusinessProvider);
      if (biz == null) return const [];
      return ref
          .read(aiRepositoryProvider)
          .listMessages(biz.id, conversationId);
    });

final aiProposalFilterProvider = StateProvider<String?>((ref) => null);

final aiProposalsProvider = FutureProvider<List<AIActionProposalModel>>((
  ref,
) async {
  final biz = ref.watch(activeBusinessProvider);
  if (biz == null) return const [];
  final status = ref.watch(aiProposalFilterProvider);
  return ref.read(aiRepositoryProvider).listProposals(biz.id, status: status);
});
