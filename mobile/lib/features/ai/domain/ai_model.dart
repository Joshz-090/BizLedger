import 'package:decimal/decimal.dart';

class AIConversationModel {
  const AIConversationModel({
    required this.id,
    required this.businessId,
    required this.userId,
    required this.title,
    required this.status,
    this.summary,
    required this.lastMessageAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String businessId;
  final String userId;
  final String title;
  final String status;
  final String? summary;
  final DateTime lastMessageAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory AIConversationModel.fromJson(Map<String, dynamic> json) {
    return AIConversationModel(
      id: json['id'].toString(),
      businessId: json['business_id'].toString(),
      userId: json['user_id'].toString(),
      title: json['title'] as String? ?? 'Business Chat',
      status: json['status'] as String? ?? 'active',
      summary: json['summary'] as String?,
      lastMessageAt: DateTime.parse(json['last_message_at'] as String),
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }
}

class AIMessageModel {
  const AIMessageModel({
    required this.id,
    required this.businessId,
    required this.conversationId,
    required this.role,
    required this.content,
    required this.messageType,
    this.provider,
    this.model,
    this.referencedTools = const [],
    this.structuredData,
    this.totalTokens = 0,
    this.latencyMs = 0,
    required this.createdAt,
  });

  final String id;
  final String businessId;
  final String conversationId;
  final String role;
  final String content;
  final String messageType;
  final String? provider;
  final String? model;
  final List<String> referencedTools;
  final Map<String, dynamic>? structuredData;
  final int totalTokens;
  final int latencyMs;
  final DateTime createdAt;

  factory AIMessageModel.fromJson(Map<String, dynamic> json) {
    final tools = (json['referenced_tools'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList();
    return AIMessageModel(
      id: json['id'].toString(),
      businessId: json['business_id'].toString(),
      conversationId: json['conversation_id'].toString(),
      role: json['role'] as String,
      content: json['content'] as String,
      messageType: json['message_type'] as String? ?? 'text',
      provider: json['provider'] as String?,
      model: json['model'] as String?,
      referencedTools: tools,
      structuredData: json['structured_data'] as Map<String, dynamic>?,
      totalTokens: (json['total_tokens'] as num?)?.toInt() ?? 0,
      latencyMs: (json['latency_ms'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

class AIChatTurnModel {
  const AIChatTurnModel({
    required this.conversation,
    required this.userMessage,
    required this.assistantMessage,
  });

  final AIConversationModel conversation;
  final AIMessageModel userMessage;
  final AIMessageModel assistantMessage;

  factory AIChatTurnModel.fromJson(Map<String, dynamic> json) {
    return AIChatTurnModel(
      conversation: AIConversationModel.fromJson(
        json['conversation'] as Map<String, dynamic>,
      ),
      userMessage: AIMessageModel.fromJson(
        json['user_message'] as Map<String, dynamic>,
      ),
      assistantMessage: AIMessageModel.fromJson(
        json['assistant_message'] as Map<String, dynamic>,
      ),
    );
  }
}

class AISuggestionModel {
  const AISuggestionModel({
    required this.title,
    required this.prompt,
    required this.category,
  });

  final String title;
  final String prompt;
  final String category;

  factory AISuggestionModel.fromJson(Map<String, dynamic> json) {
    return AISuggestionModel(
      title: json['title'] as String,
      prompt: json['prompt'] as String,
      category: json['category'] as String,
    );
  }
}

class AIBusinessInsightModel {
  const AIBusinessInsightModel({
    required this.category,
    required this.severity,
    required this.title,
    required this.finding,
    required this.supportingData,
    required this.whyItMatters,
    required this.nextStep,
    this.limitation,
  });

  final String category;
  final String severity;
  final String title;
  final String finding;
  final String supportingData;
  final String whyItMatters;
  final String nextStep;
  final String? limitation;

  factory AIBusinessInsightModel.fromJson(Map<String, dynamic> json) {
    return AIBusinessInsightModel(
      category: json['category'] as String,
      severity: json['severity'] as String? ?? 'info',
      title: json['title'] as String,
      finding: json['finding'] as String,
      supportingData: json['supporting_data'] as String,
      whyItMatters: json['why_it_matters'] as String,
      nextStep: json['next_step'] as String,
      limitation: json['limitation'] as String?,
    );
  }
}

class AIInsightsResponseModel {
  const AIInsightsResponseModel({
    required this.currency,
    required this.generatedAt,
    required this.insights,
  });

  final String currency;
  final DateTime generatedAt;
  final List<AIBusinessInsightModel> insights;

  factory AIInsightsResponseModel.fromJson(Map<String, dynamic> json) {
    final raw = json['insights'] as List<dynamic>? ?? const [];
    return AIInsightsResponseModel(
      currency: json['currency'] as String? ?? 'ETB',
      generatedAt: DateTime.parse(json['generated_at'] as String),
      insights: raw
          .map(
            (e) => AIBusinessInsightModel.fromJson(e as Map<String, dynamic>),
          )
          .toList(),
    );
  }
}

class AIUsageSummaryModel {
  const AIUsageSummaryModel({
    required this.provider,
    required this.model,
    required this.isConfigured,
    required this.requestsToday,
    required this.tokensUsedToday,
    required this.dailyTokenLimit,
    required this.tokensRemainingToday,
    required this.rateLimitPerMinute,
    required this.estimatedCostUsdToday,
    required this.totalTokensAllTime,
  });

  final String provider;
  final String model;
  final bool isConfigured;
  final int requestsToday;
  final int tokensUsedToday;
  final int dailyTokenLimit;
  final int tokensRemainingToday;
  final int rateLimitPerMinute;
  final Decimal estimatedCostUsdToday;
  final int totalTokensAllTime;

  factory AIUsageSummaryModel.fromJson(Map<String, dynamic> json) {
    return AIUsageSummaryModel(
      provider: json['provider'] as String? ?? 'disabled',
      model: json['model'] as String? ?? '',
      isConfigured: json['is_configured'] as bool? ?? false,
      requestsToday: (json['requests_today'] as num?)?.toInt() ?? 0,
      tokensUsedToday: (json['tokens_used_today'] as num?)?.toInt() ?? 0,
      dailyTokenLimit: (json['daily_token_limit'] as num?)?.toInt() ?? 0,
      tokensRemainingToday:
          (json['tokens_remaining_today'] as num?)?.toInt() ?? 0,
      rateLimitPerMinute:
          (json['rate_limit_per_minute'] as num?)?.toInt() ?? 20,
      estimatedCostUsdToday:
          Decimal.tryParse(json['estimated_cost_usd_today']?.toString() ?? '0') ??
              Decimal.zero,
      totalTokensAllTime: (json['total_tokens_all_time'] as num?)?.toInt() ?? 0,
    );
  }
}
