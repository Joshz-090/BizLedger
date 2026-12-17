import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bizledger/core/l10n/locale_controller.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/authentication/presentation/auth_controller.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';

/// Screen 7: Choose active business or create a new one.
class BusinessSelectionScreen extends ConsumerWidget {
  const BusinessSelectionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(businessControllerProvider);
    final theme = Theme.of(context);
    final s = ref.watch(appStringsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.tr('Select Business')),
        actions: [
          IconButton(
            tooltip: s.tr('Invitations'),
            onPressed: () => context.push('/invitations'),
            icon: const Icon(Icons.mail_outline_rounded),
          ),
          IconButton(
            tooltip: s.tr('Create Business'),
            onPressed: () => context.push('/businesses/create'),
            icon: const Icon(Icons.add_business_outlined),
          ),
          IconButton(
            tooltip: s.tr('Sign Out'),
            onPressed: () =>
                ref.read(authControllerProvider.notifier).signOut(),
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: Builder(
        builder: (context) {
          if (state.isLoading && !state.hasLoaded) {
            return const LoadingView(message: 'Loading your businesses...');
          }
          if (state.errorMessage != null && state.businesses.isEmpty) {
            return ErrorStateView(
              message: state.errorMessage!,
              onRetry: () => ref
                  .read(businessControllerProvider.notifier)
                  .loadBusinesses(),
            );
          }
          if (state.businesses.isEmpty) {
            return EmptyStateView(
              icon: Icons.storefront_outlined,
              title: 'No business registered yet',
              subtitle:
                  'Create your first business to manage categories, products, and inventory.',
              actionLabel: 'Create Business',
              onAction: () => context.push('/businesses/create'),
            );
          }

          return RefreshIndicator(
            onRefresh: () =>
                ref.read(businessControllerProvider.notifier).loadBusinesses(),
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: state.businesses.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                if (index == state.businesses.length) {
                  return OutlinedButton.icon(
                    onPressed: () => context.push('/businesses/create'),
                    icon: const Icon(Icons.add_business_outlined),
                    label: Text(s.tr('Add Another Business')),
                  );
                }

                final business = state.businesses[index];
                final isSelected = state.activeBusiness?.id == business.id;
                return Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: isSelected
                          ? theme.colorScheme.primary
                          : theme.dividerColor,
                      width: isSelected ? 2 : 1,
                    ),
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    leading: CircleAvatar(
                      backgroundColor: isSelected
                          ? theme.colorScheme.primary
                          : theme.colorScheme.surfaceContainerHighest,
                      child: Icon(
                        Icons.store_rounded,
                        color: isSelected
                            ? Colors.white
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    title: Text(
                      business.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      [
                        business.businessType,
                        if (business.city != null) business.city!,
                        '${business.defaultCurrency} • ${business.roleCode}',
                      ].join(' • '),
                    ),
                    trailing: isSelected
                        ? Icon(
                            Icons.check_circle_rounded,
                            color: theme.colorScheme.primary,
                          )
                        : const Icon(Icons.chevron_right),
                    onTap: () async {
                      await ref
                          .read(businessControllerProvider.notifier)
                          .selectBusiness(business);
                      if (context.mounted) {
                        context.go('/dashboard');
                      }
                    },
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
