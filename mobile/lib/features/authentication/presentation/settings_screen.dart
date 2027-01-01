import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bizledger/core/l10n/app_strings.dart';
import 'package:bizledger/core/l10n/locale_controller.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/features/authentication/presentation/auth_controller.dart';
import 'package:bizledger/features/authentication/presentation/theme_controller.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';

/// Screen 16: Application & business settings screen.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _updatingPolicy = false;

  Future<void> _toggleNegativeStock(bool value) async {
    setState(() => _updatingPolicy = true);
    try {
      await ref
          .read(businessControllerProvider.notifier)
          .updateActiveBusiness(allowNegativeStock: value);
      if (mounted) {
        showAppSnackBar(
          context,
          value
              ? 'Negative stock policy enabled'
              : 'Negative stock policy disabled',
        );
      }
    } catch (exc) {
      if (mounted) showAppSnackBar(context, exc.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _updatingPolicy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final themeMode = ref.watch(themeControllerProvider);
    final currentLang = ref.watch(localeControllerProvider);
    final useEthiopianCalendar = ref.watch(ethiopianCalendarProvider);
    final s = ref.watch(appStringsProvider);
    final user = ref.watch(authControllerProvider).user;
    final activeBiz = ref.watch(activeBusinessProvider);

    return Scaffold(
      appBar: AppBar(title: Text(s.settings)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (user != null)
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: theme.colorScheme.primaryContainer,
                  child: Text(
                    user.fullName.isNotEmpty
                        ? user.fullName[0].toUpperCase()
                        : 'U',
                  ),
                ),
                title: Text(
                  user.fullName,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(user.email),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/profile'),
              ),
            ),
          const SizedBox(height: 16),
          Text(
            s.tr('Active Business'),
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                if (activeBiz != null) ...[
                  ListTile(
                    leading: const Icon(Icons.storefront_outlined),
                    title: Text(
                      activeBiz.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${activeBiz.businessType} • ${activeBiz.defaultCurrency} • ${s.roleSubtitle(activeBiz.roleCode)}',
                    ),
                    trailing: TextButton(
                      onPressed: () => context.push('/businesses/select'),
                      child: Text(s.tr('Switch')),
                    ),
                  ),
                  if (activeBiz.hasPermission('business:update')) ...[
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.edit_note_rounded),
                      title: Text(s.tr('Edit Business Details')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/businesses/active/edit'),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.rule_folder_outlined),
                      title: Text(s.tr('Allow Negative Stock')),
                      subtitle: Text(
                        s.tr('Permit stock adjustments below zero when explicitly required'),
                      ),
                      value: activeBiz.allowNegativeStock,
                      onChanged: _updatingPolicy ? null : _toggleNegativeStock,
                    ),
                  ],
                  if (activeBiz.hasPermission('membership:read')) ...[
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.group_outlined),
                      title: Text(s.tr('Team & Roles')),
                      subtitle: Text(s.tr('Manage members, invitations, and audit logs')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/team'),
                    ),
                  ],
                  if (activeBiz.hasPermission('customer:read')) ...[
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.people_outline_rounded),
                      title: Text(s.tr('Customers')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/customers'),
                    ),
                  ],
                  if (activeBiz.hasPermission('supplier:read')) ...[
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.local_shipping_outlined),
                      title: Text(s.tr('Suppliers')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/suppliers'),
                    ),
                  ],
                  if (activeBiz.hasPermission('inventory:read')) ...[
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.fact_check_outlined),
                      title: Text(s.tr('Inventory Ledger')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/inventory'),
                    ),
                  ],
                  if (activeBiz.hasPermission('finance:read')) ...[
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.account_balance_outlined),
                      title: Text(s.tr('Financial Management')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/finance'),
                    ),
                  ],
                  if (activeBiz.hasPermission('analytics:read')) ...[
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.analytics_outlined),
                      title: Text(s.tr('Reports & Analytics')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/analytics'),
                    ),
                  ],
                  if (activeBiz.hasPermission('ai:read')) ...[
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.auto_awesome_outlined),
                      title: Text(s.tr('AI Business Assistant')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/ai'),
                    ),
                  ],
                  if (activeBiz.hasPermission('sms:read')) ...[
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.sms_outlined),
                      title: Text(s.tr('SMS Transaction Intelligence')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/sms'),
                    ),
                  ],
                  if (activeBiz.hasPermission('integrations:read')) ...[
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.hub_outlined),
                      title: Text(s.tr('Smart Integrations & CSV')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/integrations'),
                    ),
                  ],
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.notifications_outlined),
                    title: Text(s.tr('Notifications & Alert Rules')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/notifications'),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.cloud_sync_outlined),
                    title: Text(s.tr('Offline & Sync Center')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/offline'),
                  ),
                ] else
                  ListTile(
                    leading: const Icon(Icons.storefront_outlined),
                    title: Text(s.tr('Select or Create Business')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/businesses/select'),
                  ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.mail_outline_rounded),
                  title: Text(s.tr('My Business Invitations')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/invitations'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '${s.languageSection} / ${s.tr('Appearance')}',
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.languageSubtitle,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<AppLanguage>(
                    segments: [
                      ButtonSegment(
                        value: AppLanguage.en,
                        label: Text(s.englishName),
                        icon: const Icon(Icons.language_outlined),
                      ),
                      ButtonSegment(
                        value: AppLanguage.am,
                        label: Text(s.amharicName),
                        icon: const Icon(Icons.translate_rounded),
                      ),
                    ],
                    selected: {currentLang},
                    onSelectionChanged: (langs) {
                      ref
                          .read(localeControllerProvider.notifier)
                          .setLanguage(langs.first);
                    },
                  ),
                  const SizedBox(height: 18),
                  Text(
                    s.tr('Theme Mode'),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<ThemeMode>(
                    segments: [
                      ButtonSegment(
                        value: ThemeMode.system,
                        label: Text(s.tr('System')),
                        icon: const Icon(Icons.brightness_auto_outlined),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        label: Text(s.tr('Light')),
                        icon: const Icon(Icons.light_mode_outlined),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        label: Text(s.tr('Dark')),
                        icon: const Icon(Icons.dark_mode_outlined),
                      ),
                    ],
                    selected: {themeMode},
                    onSelectionChanged: (modes) {
                      ref
                          .read(themeControllerProvider.notifier)
                          .setThemeMode(modes.first);
                    },
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.calendar_month_outlined),
                    title: const Text('Ethiopian Calendar (E.C.)'),
                    subtitle: const Text(
                      'Display dates in Ethiopian Calendar (e.g. Tahsas / ታኅሣሥ)',
                    ),
                    value: useEthiopianCalendar,
                    onChanged: (v) => ref
                        .read(ethiopianCalendarProvider.notifier)
                        .setEnabled(v),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
              side: BorderSide(color: theme.colorScheme.error.withValues(alpha: 0.4)),
            ),
            onPressed: () async {
              await ref.read(authControllerProvider.notifier).signOut();
            },
            icon: const Icon(Icons.logout_rounded),
            label: Text(s.tr('Sign Out')),
          ),
        ],
      ),
    );
  }
}
