class AppNotificationModel {
  const AppNotificationModel({
    required this.id,
    required this.category,
    required this.severity,
    required this.title,
    required this.message,
    this.targetType,
    this.targetId,
    required this.isRead,
    required this.createdAt,
  });

  final String id;
  final String category;
  final String severity;
  final String title;
  final String message;
  final String? targetType;
  final String? targetId;
  final bool isRead;
  final DateTime createdAt;

  factory AppNotificationModel.fromJson(Map<String, dynamic> json) {
    return AppNotificationModel(
      id: json['id'].toString(),
      category: json['category'] as String,
      severity: json['severity'] as String? ?? 'info',
      title: json['title'] as String,
      message: json['message'] as String,
      targetType: json['target_type'] as String?,
      targetId: json['target_id'] as String?,
      isRead: json['is_read'] as bool? ?? false,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

class NotificationPreferenceModel {
  const NotificationPreferenceModel({
    required this.category,
    required this.inAppEnabled,
    required this.emailEnabled,
    required this.pushEnabled,
  });

  final String category;
  final bool inAppEnabled;
  final bool emailEnabled;
  final bool pushEnabled;

  factory NotificationPreferenceModel.fromJson(Map<String, dynamic> json) {
    return NotificationPreferenceModel(
      category: json['category'] as String,
      inAppEnabled: json['in_app_enabled'] as bool? ?? true,
      emailEnabled: json['email_enabled'] as bool? ?? false,
      pushEnabled: json['push_enabled'] as bool? ?? true,
    );
  }
}
