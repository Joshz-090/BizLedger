import 'package:decimal/decimal.dart';

Decimal _dec(dynamic val) {
  if (val == null) return Decimal.zero;
  if (val is Decimal) return val;
  return Decimal.tryParse(val.toString()) ?? Decimal.zero;
}

Decimal? _decNull(dynamic val) {
  if (val == null) return null;
  if (val is Decimal) return val;
  return Decimal.tryParse(val.toString());
}

class SmsSourceConfigModel {
  const SmsSourceConfigModel({
    required this.id,
    required this.sourceType,
    required this.isEnabled,
    required this.consentGranted,
    this.consentGrantedAt,
    required this.retentionDays,
    required this.filterOtp,
    required this.autoDetectDuplicates,
    this.selectedProviders = const ['telebirr', 'cbe'],
  });

  final String id;
  final String sourceType;
  final bool isEnabled;
  final bool consentGranted;
  final DateTime? consentGrantedAt;
  final int retentionDays;
  final bool filterOtp;
  final bool autoDetectDuplicates;
  final List<String> selectedProviders;

  factory SmsSourceConfigModel.fromJson(Map<String, dynamic> json) {
    final rawProv = json['selected_providers'] as List<dynamic>?;
    return SmsSourceConfigModel(
      id: json['id'].toString(),
      sourceType: json['source_type'] as String,
      isEnabled: json['is_enabled'] as bool? ?? true,
      consentGranted: json['consent_granted'] as bool? ?? false,
      consentGrantedAt: json['consent_granted_at'] != null
          ? DateTime.parse(json['consent_granted_at'] as String)
          : null,
      retentionDays: (json['retention_days'] as num?)?.toInt() ?? 90,
      filterOtp: json['filter_otp'] as bool? ?? true,
      autoDetectDuplicates: json['auto_detect_duplicates'] as bool? ?? true,
      selectedProviders: rawProv == null
          ? const ['telebirr', 'cbe']
          : rawProv.map((e) => e.toString()).toList(),
    );
  }
}

class TransactionMatchSuggestionModel {
  const TransactionMatchSuggestionModel({
    required this.id,
    required this.matchType,
    required this.targetId,
    required this.targetLabel,
    this.outstandingAmount,
    required this.confidenceScore,
    required this.reason,
  });

  final String id;
  final String matchType;
  final String targetId;
  final String targetLabel;
  final Decimal? outstandingAmount;
  final Decimal confidenceScore;
  final String reason;

  factory TransactionMatchSuggestionModel.fromJson(Map<String, dynamic> json) {
    return TransactionMatchSuggestionModel(
      id: json['id'].toString(),
      matchType: json['match_type'] as String,
      targetId: json['target_id'].toString(),
      targetLabel: json['target_label'] as String,
      outstandingAmount: _decNull(json['outstanding_amount']),
      confidenceScore: _dec(json['confidence_score']),
      reason: json['reason'] as String? ?? '',
    );
  }
}

class TransactionDetectionModel {
  const TransactionDetectionModel({
    required this.id,
    required this.isFinancialTransaction,
    required this.transactionCategory,
    required this.direction,
    this.amount,
    this.feeAmount,
    this.reportedBalance,
    this.currency,
    this.counterpartyName,
    this.accountHint,
    this.providerName,
    this.transactionReference,
    this.description,
    required this.confidenceScore,
    this.duplicateWarning,
    this.confirmedActionType,
    this.rejectionReason,
  });

  final String id;
  final bool isFinancialTransaction;
  final String transactionCategory;
  final String direction;
  final Decimal? amount;
  final Decimal? feeAmount;
  final Decimal? reportedBalance;
  final String? currency;
  final String? counterpartyName;
  final String? accountHint;
  final String? providerName;
  final String? transactionReference;
  final String? description;
  final Decimal confidenceScore;
  final String? duplicateWarning;
  final String? confirmedActionType;
  final String? rejectionReason;

  factory TransactionDetectionModel.fromJson(Map<String, dynamic> json) {
    return TransactionDetectionModel(
      id: json['id'].toString(),
      isFinancialTransaction:
          json['is_financial_transaction'] as bool? ?? false,
      transactionCategory:
          json['transaction_category'] as String? ?? 'unknown',
      direction: json['direction'] as String? ?? 'unknown',
      amount: _decNull(json['amount']),
      feeAmount: _decNull(json['fee_amount']),
      reportedBalance: _decNull(json['reported_balance']),
      currency: json['currency'] as String?,
      counterpartyName: json['counterparty_name'] as String?,
      accountHint: json['account_hint'] as String?,
      providerName: json['provider_name'] as String?,
      transactionReference: json['transaction_reference'] as String?,
      description: json['description'] as String?,
      confidenceScore: _dec(json['confidence_score']),
      duplicateWarning: json['duplicate_warning'] as String?,
      confirmedActionType: json['confirmed_action_type'] as String?,
      rejectionReason: json['rejection_reason'] as String?,
    );
  }
}

class TransactionCandidateModel {
  const TransactionCandidateModel({
    required this.id,
    required this.inputMethod,
    required this.sanitizedPreview,
    this.senderLabel,
    required this.status,
    required this.isOtpFiltered,
    required this.receivedAt,
    this.detection,
    this.suggestions = const [],
  });

  final String id;
  final String inputMethod;
  final String sanitizedPreview;
  final String? senderLabel;
  final String status;
  final bool isOtpFiltered;
  final DateTime receivedAt;
  final TransactionDetectionModel? detection;
  final List<TransactionMatchSuggestionModel> suggestions;

  factory TransactionCandidateModel.fromJson(Map<String, dynamic> json) {
    final rawSugs = json['suggestions'] as List<dynamic>? ?? const [];
    return TransactionCandidateModel(
      id: json['id'].toString(),
      inputMethod: json['input_method'] as String,
      sanitizedPreview: json['sanitized_preview'] as String,
      senderLabel: json['sender_label'] as String?,
      status: json['status'] as String,
      isOtpFiltered: json['is_otp_filtered'] as bool? ?? false,
      receivedAt: DateTime.parse(json['received_at'] as String),
      detection: json['detection'] != null
          ? TransactionDetectionModel.fromJson(
              json['detection'] as Map<String, dynamic>,
            )
          : null,
      suggestions: rawSugs
          .map(
            (e) => TransactionMatchSuggestionModel.fromJson(
              e as Map<String, dynamic>,
            ),
          )
          .toList(),
    );
  }
}

class IntegrationProviderModel {
  const IntegrationProviderModel({
    required this.code,
    required this.name,
    required this.category,
    required this.isSandboxSupported,
    required this.isLiveSupported,
    required this.capabilities,
    required this.limitationsNote,
  });

  final String code;
  final String name;
  final String category;
  final bool isSandboxSupported;
  final bool isLiveSupported;
  final List<String> capabilities;
  final String limitationsNote;

  factory IntegrationProviderModel.fromJson(Map<String, dynamic> json) {
    return IntegrationProviderModel(
      code: json['code'] as String,
      name: json['name'] as String,
      category: json['category'] as String,
      isSandboxSupported: json['is_sandbox_supported'] as bool? ?? true,
      isLiveSupported: json['is_live_supported'] as bool? ?? false,
      capabilities: (json['capabilities'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      limitationsNote: json['limitations_note'] as String? ?? '',
    );
  }
}

class BusinessIntegrationModel {
  const BusinessIntegrationModel({
    required this.id,
    required this.providerCode,
    required this.displayName,
    required this.environment,
    required this.status,
    this.maskedConfigSummary,
    required this.hasWebhookSecret,
    this.lastSyncedAt,
  });

  final String id;
  final String providerCode;
  final String displayName;
  final String environment;
  final String status;
  final String? maskedConfigSummary;
  final bool hasWebhookSecret;
  final DateTime? lastSyncedAt;

  factory BusinessIntegrationModel.fromJson(Map<String, dynamic> json) {
    return BusinessIntegrationModel(
      id: json['id'].toString(),
      providerCode: json['provider_code'] as String,
      displayName: json['display_name'] as String,
      environment: json['environment'] as String,
      status: json['status'] as String,
      maskedConfigSummary: json['masked_config_summary'] as String?,
      hasWebhookSecret: json['has_webhook_secret'] as bool? ?? false,
      lastSyncedAt: json['last_synced_at'] != null
          ? DateTime.parse(json['last_synced_at'] as String)
          : null,
    );
  }
}

class IntegrationSyncLogModel {
  const IntegrationSyncLogModel({
    required this.id,
    required this.direction,
    required this.status,
    required this.recordsProcessed,
    required this.recordsFailed,
    required this.message,
    required this.createdAt,
  });

  final String id;
  final String direction;
  final String status;
  final int recordsProcessed;
  final int recordsFailed;
  final String message;
  final DateTime createdAt;

  factory IntegrationSyncLogModel.fromJson(Map<String, dynamic> json) {
    return IntegrationSyncLogModel(
      id: json['id'].toString(),
      direction: json['direction'] as String,
      status: json['status'] as String,
      recordsProcessed: (json['records_processed'] as num?)?.toInt() ?? 0,
      recordsFailed: (json['records_failed'] as num?)?.toInt() ?? 0,
      message: json['message'] as String? ?? '',
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

const List<(String, String)> kSupportedSmsProviders = [
  ('telebirr', 'Telebirr'),
  ('cbe', 'CBE (Commercial Bank of Ethiopia)'),
  ('abyssinia', 'Bank of Abyssinia'),
  ('dashen', 'Dashen Bank / Amole'),
  ('awash', 'Awash Bank'),
  ('chapa', 'Chapa'),
  ('mpesa', 'M-Pesa Ethiopia'),
  ('coop', 'COOP Bank'),
];

class SmsAccountBalanceModel {
  const SmsAccountBalanceModel({
    required this.providerCode,
    required this.providerName,
    this.accountHint,
    required this.balance,
    required this.currency,
    required this.lastMessageAt,
    this.lastTransactionReference,
    this.lastDirection,
    this.lastAmount,
  });

  final String providerCode;
  final String providerName;
  final String? accountHint;
  final Decimal balance;
  final String currency;
  final DateTime lastMessageAt;
  final String? lastTransactionReference;
  final String? lastDirection;
  final Decimal? lastAmount;

  factory SmsAccountBalanceModel.fromJson(Map<String, dynamic> json) {
    return SmsAccountBalanceModel(
      providerCode: json['provider_code'] as String,
      providerName: json['provider_name'] as String,
      accountHint: json['account_hint'] as String?,
      balance: _dec(json['balance']),
      currency: json['currency'] as String? ?? 'ETB',
      lastMessageAt: DateTime.parse(json['last_message_at'] as String),
      lastTransactionReference: json['last_transaction_reference'] as String?,
      lastDirection: json['last_direction'] as String?,
      lastAmount: _decNull(json['last_amount']),
    );
  }
}

class SmsProviderBalanceSummaryModel {
  const SmsProviderBalanceSummaryModel({
    required this.currency,
    required this.totalBalance,
    required this.recentInflowTotal,
    required this.recentOutflowTotal,
    required this.selectedProviders,
    required this.accounts,
  });

  final String currency;
  final Decimal totalBalance;
  final Decimal recentInflowTotal;
  final Decimal recentOutflowTotal;
  final List<String> selectedProviders;
  final List<SmsAccountBalanceModel> accounts;

  factory SmsProviderBalanceSummaryModel.fromJson(Map<String, dynamic> json) {
    final rawProv = json['selected_providers'] as List<dynamic>? ?? const [];
    final rawAccts = json['accounts'] as List<dynamic>? ?? const [];
    return SmsProviderBalanceSummaryModel(
      currency: json['currency'] as String? ?? 'ETB',
      totalBalance: _dec(json['total_balance']),
      recentInflowTotal: _dec(json['recent_inflow_total']),
      recentOutflowTotal: _dec(json['recent_outflow_total']),
      selectedProviders: rawProv.map((e) => e.toString()).toList(),
      accounts: rawAccts
          .map(
            (e) => SmsAccountBalanceModel.fromJson(e as Map<String, dynamic>),
          )
          .toList(),
    );
  }
}

class SmsBatchSyncResultModel {
  const SmsBatchSyncResultModel({
    required this.ingestedCount,
    required this.skippedDuplicates,
    required this.otpFilteredCount,
    required this.ignoredUnselectedProviderCount,
    required this.balanceSummary,
  });

  final int ingestedCount;
  final int skippedDuplicates;
  final int otpFilteredCount;
  final int ignoredUnselectedProviderCount;
  final SmsProviderBalanceSummaryModel balanceSummary;

  factory SmsBatchSyncResultModel.fromJson(Map<String, dynamic> json) {
    return SmsBatchSyncResultModel(
      ingestedCount: (json['ingested_count'] as num?)?.toInt() ?? 0,
      skippedDuplicates: (json['skipped_duplicates'] as num?)?.toInt() ?? 0,
      otpFilteredCount: (json['otp_filtered_count'] as num?)?.toInt() ?? 0,
      ignoredUnselectedProviderCount:
          (json['ignored_unselected_provider_count'] as num?)?.toInt() ?? 0,
      balanceSummary: SmsProviderBalanceSummaryModel.fromJson(
        json['balance_summary'] as Map<String, dynamic>,
      ),
    );
  }
}
