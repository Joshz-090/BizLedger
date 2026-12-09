import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
    final user = ref.watch(authControllerProvider).user;
    final activeBiz = ref.watch(activeBusinessProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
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
            'Active Business',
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
                      '${activeBiz.businessType} • ${activeBiz.defaultCurrency} • Role: ${activeBiz.roleCode}',
                    ),
                    trailing: TextButton(
                      onPressed: () => context.push('/businesses/select'),
                      child: const Text('Switch'),
                    ),
                  ),
                  if (activeBiz.hasPermission('business:update')) ...[
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.rule_folder_outlined),
                      title: const Text('Allow Negative Stock'),
                      subtitle: const Text(
                        'Permit stock adjustments below zero when explicitly required',
                      ),
                      value: activeBiz.allowNegativeStock,
                      onChanged: _updatingPolicy ? null : _toggleNegativeStock,
                    ),
                  ],
                ] else
                  ListTile(
                    leading: const Icon(Icons.storefront_outlined),
                    title: const Text('Select or Create Business'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/businesses/select'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Appearance',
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
                  const Text(
                    'Theme Mode',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.system,
                        label: Text('System'),
                        icon: Icon(Icons.brightness_auto_outlined),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        label: Text('Light'),
                        icon: Icon(Icons.light_mode_outlined),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        label: Text('Dark'),
                        icon: Icon(Icons.dark_mode_outlined),
                      ),
                    ],
                    selected: {themeMode},
                    onSelectionChanged: (modes) {
                      ref
                          .read(themeControllerProvider.notifier)
                          .setThemeMode(modes.first);
                    },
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
            label: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }
}
