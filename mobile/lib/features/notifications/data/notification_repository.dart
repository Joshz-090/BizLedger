import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/core/api/api_client.dart';
import 'package:bizledger/features/authentication/data/auth_repository.dart';
import 'package:bizledger/features/notifications/domain/notification_model.dart';

abstract class NotificationRepository {
  Future<List<AppNotificationModel>> listNotifications(
    String businessId, {
    bool unreadOnly = false,
    int limit = 50,
  });

  Future<({int createdCount, int totalUnread})> scanAlerts(String businessId);

  Future<AppNotificationModel> markRead(
    String businessId,
    String notificationId,
  );

  Future<int> markAllRead(String businessId);

  Future<List<NotificationPreferenceModel>> getPreferences(String businessId);

  Future<NotificationPreferenceModel> updatePreference(
    String businessId,
    String category, {
    bool? inAppEnabled,
    bool? emailEnabled,
    bool? pushEnabled,
  });

  Future<void> reportSyncFailure(
    String businessId, {
    required String operationSummary,
    required String errorReason,
  });
}

class RemoteNotificationRepository implements NotificationRepository {
  RemoteNotificationRepository(this._api);

  final ApiClient _api;

  @override
  Future<List<AppNotificationModel>> listNotifications(
    String businessId, {
    bool unreadOnly = false,
    int limit = 50,
  }) async {
    final json = await _api.get(
      '/businesses/$businessId/notifications',
      queryParameters: {
        'unread_only': unreadOnly,
        'limit': limit,
      },
    ) as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    return list
        .map((e) => AppNotificationModel.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  @override
  Future<({int createdCount, int totalUnread})> scanAlerts(
    String businessId,
  ) async {
    final json = await _api.post(
      '/businesses/$businessId/notifications/scan',
    ) as Map<String, dynamic>;
    final data = json['data'] as Map<String, dynamic>;
    return (
      createdCount: (data['created_count'] as num).toInt(),
      totalUnread: (data['total_unread'] as num).toInt(),
    );
  }

  @override
  Future<AppNotificationModel> markRead(
    String businessId,
    String notificationId,
  ) async {
    final json = await _api.patch(
      '/businesses/$businessId/notifications/$notificationId/read',
    ) as Map<String, dynamic>;
    return AppNotificationModel.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<int> markAllRead(String businessId) async {
    final json = await _api.post(
      '/businesses/$businessId/notifications/read-all',
    ) as Map<String, dynamic>;
    final data = json['data'] as Map<String, dynamic>;
    return (data['marked_read'] as num).toInt();
  }

  @override
  Future<List<NotificationPreferenceModel>> getPreferences(
    String businessId,
  ) async {
    final json = await _api.get(
      '/businesses/$businessId/notifications/preferences',
    ) as Map<String, dynamic>;
    final list = json['data'] as List<dynamic>;
    return list
        .map(
          (e) =>
              NotificationPreferenceModel.fromJson(e as Map<String, dynamic>),
        )
        .toList(growable: false);
  }

  @override
  Future<NotificationPreferenceModel> updatePreference(
    String businessId,
    String category, {
    bool? inAppEnabled,
    bool? emailEnabled,
    bool? pushEnabled,
  }) async {
    final json = await _api.patch(
      '/businesses/$businessId/notifications/preferences/$category',
      data: {
        'in_app_enabled': ?inAppEnabled,
        'email_enabled': ?emailEnabled,
        'push_enabled': ?pushEnabled,
      },
    ) as Map<String, dynamic>;
    return NotificationPreferenceModel.fromJson(
      json['data'] as Map<String, dynamic>,
    );
  }

  @override
  Future<void> reportSyncFailure(
    String businessId, {
    required String operationSummary,
    required String errorReason,
  }) async {
    await _api.post(
      '/businesses/$businessId/notifications/sync-failure',
      data: {
        'operation_summary': operationSummary,
        'error_reason': errorReason,
      },
    );
  }
}

final notificationRepositoryProvider = Provider<NotificationRepository>((ref) {
  return RemoteNotificationRepository(ref.watch(apiClientProvider));
});
