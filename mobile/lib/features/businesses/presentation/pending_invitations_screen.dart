import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';

/// Allows authenticated users to view and accept pending business invitations.
class PendingInvitationsScreen extends ConsumerWidget {
  const PendingInvitationsScreen({super.key});

  Future<void> _acceptWithTokenDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final ctrl = TextEditingController();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('Accept via Invite Token'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: 'Invite Token',
            hintText: 'Paste the token shared by the business owner',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              if (ctrl.text.trim().isEmpty) return;
              try {
                await ref
                    .read(teamActionsProvider)
                    .acceptInvitationByToken(ctrl.text);
                if (dCtx.mounted) Navigator.pop(dCtx, true);
              } catch (exc) {
                if (context.mounted) {
                  showAppSnackBar(context, exc.toString(), isError: true);
                }
              }
            },
            child: const Text('Accept'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (accepted == true && context.mounted) {
      showAppSnackBar(context, 'Invitation accepted');
      context.go('/businesses/select');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pendingAsync = ref.watch(pendingInvitationsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pending Invitations'),
        actions: [
          IconButton(
            tooltip: 'Enter Invite Token',
            onPressed: () => _acceptWithTokenDialog(context, ref),
            icon: const Icon(Icons.key_outlined),
          ),
        ],
      ),
      body: pendingAsync.when(
        loading: () => const LoadingView(message: 'Checking invitations...'),
        error: (err, _) => ErrorStateView(
          message: err.toString(),
          onRetry: () => ref.invalidate(pendingInvitationsProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return EmptyStateView(
              icon: Icons.mail_outline_rounded,
              title: 'No pending invitations',
              subtitle:
                  'Invitations sent to your verified email will appear here, or you can enter an invite token.',
              actionLabel: 'Enter Invite Token',
              onAction: () => _acceptWithTokenDialog(context, ref),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final inv = items[index];
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        inv.businessName,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Role: ${inv.roleName} • Invited by ${inv.invitedByName}',
                      ),
                      Text(
                        'Expires: ${Formatters.dateOnly(inv.expiresAt)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () async {
                          try {
                            await ref
                                .read(teamActionsProvider)
                                .acceptInvitationById(inv.id);
                            if (context.mounted) {
                              showAppSnackBar(
                                context,
                                'Joined ${inv.businessName}',
                              );
                              context.go('/businesses/select');
                            }
                          } catch (exc) {
                            if (context.mounted) {
                              showAppSnackBar(
                                context,
                                exc.toString(),
                                isError: true,
                              );
                            }
                          }
                        },
                        child: const Text('Accept Invitation'),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
