import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/l10n/locale_controller.dart';
import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/notifications/domain/notification_model.dart';
import 'package:bizledger/features/notifications/presentation/notification_controller.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final biz = ref.watch(activeBusinessProvider);
    if (biz == null) {
      return const Scaffold(
        body: EmptyStateView(
          icon: Icons.storefront_outlined,
          title: 'No business selected',
          subtitle: 'Select a business to view alerts and notification preferences.',
        ),
      );
    }

    final s = ref.watch(appStringsProvider);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.tr('Notifications & Alerts')),
          actions: [
            IconButton(
              tooltip: 'Scan Business Alerts',
              icon: const Icon(Icons.radar_outlined),
              onPressed: () async {
                try {
                  final res =
                      await ref.read(notificationActionsProvider).scanAlerts();
                  if (!context.mounted) return;
                  showAppSnackBar(
                    context,
                    'Scan complete: ${res.createdCount} new alerts (${res.totalUnread} unread).',
                  );
                } catch (exc) {
                  if (!context.mounted) return;
                  showAppSnackBar(context, exc.toString(), isError: true);
                }
              },
            ),
            IconButton(
              tooltip: 'Mark All Read',
              icon: const Icon(Icons.done_all_rounded),
              onPressed: () async {
                try {
                  final count =
                      await ref.read(notificationActionsProvider).markAllRead();
                  if (!context.mounted) return;
                  showAppSnackBar(
                    context,
                    'Marked $count notifications as read.',
                  );
                } catch (exc) {
                  if (!context.mounted) return;
                  showAppSnackBar(context, exc.toString(), isError: true);
                }
              },
            ),
          ],
          bottom: TabBar(
            tabs: [
              Tab(text: s.tr('Alerts')),
              Tab(text: s.tr('Preferences')),
            ],
          ),
        ),
        body: const TabBarView(
          children: [_AlertsTab(), _PreferencesTab()],
        ),
      ),
    );
  }
}

class _AlertsTab extends ConsumerWidget {
  const _AlertsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unreadOnly = ref.watch(notificationsUnreadOnlyProvider);
    final listAsync = ref.watch(notificationsListProvider);
    final theme = Theme.of(context);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              FilterChip(
                label: const Text('All'),
                selected: !unreadOnly,
                onSelected: (_) => ref
                    .read(notificationsUnreadOnlyProvider.notifier)
                    .state = false,
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: const Text('Unread Only'),
                selected: unreadOnly,
                onSelected: (_) => ref
                    .read(notificationsUnreadOnlyProvider.notifier)
                    .state = true,
              ),
              const Spacer(),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                onPressed: () async {
                  try {
                    await ref.read(notificationActionsProvider).scanAlerts();
                  } catch (exc) {
                    if (!context.mounted) return;
                    showAppSnackBar(context, exc.toString(), isError: true);
                  }
                },
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Scan Now'),
              ),
            ],
          ),
        ),
        Expanded(
          child: listAsync.when(
            loading: () => const LoadingView(message: 'Loading alerts...'),
            error: (err, _) => ErrorStateView(
              message: err.toString(),
              onRetry: () => ref.invalidate(notificationsListProvider),
            ),
            data: (items) {
              if (items.isEmpty) {
                return EmptyStateView(
                  icon: Icons.notifications_none_rounded,
                  title: unreadOnly
                      ? 'No unread notifications'
                      : 'No notifications yet',
                  subtitle:
                      'Low stock, overdue customer receivables, overdue payables, and sync errors appear here.',
                  actionLabel: 'Scan Business Alerts',
                  onAction: () async {
                    try {
                      await ref.read(notificationActionsProvider).scanAlerts();
                    } catch (exc) {
                      if (!context.mounted) return;
                      showAppSnackBar(context, exc.toString(), isError: true);
                    }
                  },
                );
              }
              return RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(notificationsListProvider);
                },
                child: ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, idx) {
                    final item = items[idx];
                    final color = _severityColor(item.severity);
                    return Card(
                      color: item.isRead
                          ? null
                          : color.withValues(alpha: 0.05),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: color.withValues(alpha: 0.14),
                          child: Icon(
                            _categoryIcon(item.category),
                            color: color,
                            size: 20,
                          ),
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.title,
                                style: TextStyle(
                                  fontWeight: item.isRead
                                      ? FontWeight.w500
                                      : FontWeight.w700,
                                ),
                              ),
                            ),
                            if (!item.isRead)
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: color,
                                  shape: BoxShape.circle,
                                ),
                              ),
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 4),
                            Text(item.message),
                            const SizedBox(height: 6),
                            Text(
                              '${_categoryLabel(item.category)} • ${Formatters.dateTime(item.createdAt)}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        isThreeLine: true,
                        onTap: item.isRead
                            ? null
                            : () => ref
                                .read(notificationActionsProvider)
                                .markRead(item.id),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Color _severityColor(String severity) {
    return switch (severity) {
      'critical' => AppTheme.errorRed,
      'warning' => AppTheme.warningAmber,
      _ => AppTheme.primaryEmerald,
    };
  }

  IconData _categoryIcon(String category) {
    return switch (category) {
      'low_stock' => Icons.inventory_2_outlined,
      'customer_debt' => Icons.account_balance_wallet_outlined,
      'supplier_payable' => Icons.receipt_long_outlined,
      'sync_failure' => Icons.sync_problem_outlined,
      'payment_received' => Icons.payments_outlined,
      _ => Icons.notifications_active_outlined,
    };
  }

  String _categoryLabel(String category) {
    return category.replaceAll('_', ' ').toUpperCase();
  }
}

class _PreferencesTab extends ConsumerWidget {
  const _PreferencesTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefsAsync = ref.watch(notificationPreferencesProvider);
    final theme = Theme.of(context);

    return prefsAsync.when(
      loading: () => const LoadingView(message: 'Loading preferences...'),
      error: (err, _) => ErrorStateView(
        message: err.toString(),
        onRetry: () => ref.invalidate(notificationPreferencesProvider),
      ),
      data: (prefs) {
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'In-app alerts are active immediately. Email & push toggles store your business preferences for future SMTP/FCM delivery channels.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            ...prefs.map((pref) => _PreferenceTile(pref: pref)),
          ],
        );
      },
    );
  }
}

class _PreferenceTile extends ConsumerWidget {
  const _PreferenceTile({required this.pref});

  final NotificationPreferenceModel pref;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final label = pref.category
        .split('_')
        .map((w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            SwitchListTile.adaptive(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: const Text('In-App Alerts'),
              value: pref.inAppEnabled,
              onChanged: (v) => ref
                  .read(notificationActionsProvider)
                  .updatePreference(pref.category, inAppEnabled: v),
            ),
            SwitchListTile.adaptive(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: const Text('Push Alerts (Requires FCM Setup)'),
              value: pref.pushEnabled,
              onChanged: (v) => ref
                  .read(notificationActionsProvider)
                  .updatePreference(pref.category, pushEnabled: v),
            ),
            SwitchListTile.adaptive(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: const Text('Email Digests (Requires SMTP Setup)'),
              value: pref.emailEnabled,
              onChanged: (v) => ref
                  .read(notificationActionsProvider)
                  .updatePreference(pref.category, emailEnabled: v),
            ),
          ],
        ),
      ),
    );
  }
}
