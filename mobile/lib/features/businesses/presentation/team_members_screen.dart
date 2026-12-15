import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/domain/business_model.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';

/// Manage business team members, roles, pending invitations, and role audit logs.
class TeamMembersScreen extends ConsumerWidget {
  const TeamMembersScreen({super.key});

  Future<void> _showMemberActions(
    BuildContext context,
    WidgetRef ref,
    BusinessModel business,
    MembershipModel member,
  ) async {
    if (member.roleCode == 'owner') return;
    final actions = ref.read(teamActionsProvider);

    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetCtx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(
                  member.userFullName.isEmpty
                      ? member.userEmail
                      : member.userFullName,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text('${member.roleName} • ${member.status}'),
              ),
              const Divider(height: 1),
              for (final role in const [
                ('manager', 'Manager'),
                ('inventory_manager', 'Inventory Manager'),
                ('cashier', 'Cashier'),
              ])
                if (role.$1 != member.roleCode)
                  ListTile(
                    leading: const Icon(Icons.badge_outlined),
                    title: Text('Change role to ${role.$2}'),
                    onTap: () async {
                      Navigator.pop(sheetCtx);
                      try {
                        await actions.updateMembership(
                          member.id,
                          roleCode: role.$1,
                        );
                        if (context.mounted) {
                          showAppSnackBar(
                            context,
                            'Role updated to ${role.$2}',
                          );
                        }
                      } catch (exc) {
                        if (context.mounted) {
                          showAppSnackBar(context, exc.toString(), isError: true);
                        }
                      }
                    },
                  ),
              ListTile(
                leading: Icon(
                  member.status == 'active'
                      ? Icons.pause_circle_outline
                      : Icons.play_circle_outline,
                ),
                title: Text(
                  member.status == 'active'
                      ? 'Suspend Member'
                      : 'Reactivate Member',
                ),
                onTap: () async {
                  Navigator.pop(sheetCtx);
                  try {
                    await actions.updateMembership(
                      member.id,
                      status:
                          member.status == 'active' ? 'suspended' : 'active',
                    );
                    if (context.mounted) {
                      showAppSnackBar(context, 'Membership status updated');
                    }
                  } catch (exc) {
                    if (context.mounted) {
                      showAppSnackBar(context, exc.toString(), isError: true);
                    }
                  }
                },
              ),
              if (business.isOwner && member.status == 'active')
                ListTile(
                  leading: const Icon(Icons.swap_horiz_rounded),
                  title: const Text('Transfer Ownership'),
                  onTap: () async {
                    Navigator.pop(sheetCtx);
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (dCtx) => AlertDialog(
                        title: const Text('Transfer Ownership?'),
                        content: Text(
                          'Transfer ownership of ${business.name} to ${member.userEmail}? Your role will become Manager.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(dCtx, false),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(dCtx, true),
                            child: const Text('Transfer'),
                          ),
                        ],
                      ),
                    );
                    if (confirmed == true) {
                      try {
                        await actions.transferOwnership(member.id);
                        if (context.mounted) {
                          showAppSnackBar(context, 'Ownership transferred');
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
                    }
                  },
                ),
              ListTile(
                leading: Icon(
                  Icons.person_remove_outlined,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: Text(
                  'Remove from Business',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                onTap: () async {
                  Navigator.pop(sheetCtx);
                  try {
                    await actions.removeMembership(member.id);
                    if (context.mounted) {
                      showAppSnackBar(context, 'Member removed');
                    }
                  } catch (exc) {
                    if (context.mounted) {
                      showAppSnackBar(context, exc.toString(), isError: true);
                    }
                  }
                },
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final biz = ref.watch(activeBusinessProvider);
    if (biz == null || !biz.hasPermission('membership:read')) {
      return Scaffold(
        appBar: AppBar(title: const Text('Team & Roles')),
        body: const EmptyStateView(
          icon: Icons.lock_outline,
          title: 'Permission Required',
          subtitle: 'You do not have permission to view team memberships.',
        ),
      );
    }

    final canManage = biz.hasPermission('membership:manage');
    final membersAsync = ref.watch(membershipsProvider);
    final invitesAsync = ref.watch(businessInvitationsProvider);
    final auditAsync = ref.watch(businessAuditLogsProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Team & Roles')),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: () => context.push('/team/invite'),
              icon: const Icon(Icons.person_add_alt_1_outlined),
              label: const Text('Invite Member'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(membershipsProvider);
          ref.invalidate(businessInvitationsProvider);
          ref.invalidate(businessAuditLogsProvider);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            Text(
              'Team Members',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            membersAsync.when(
              loading: () => const LoadingView(message: 'Loading members...'),
              error: (e, _) => ErrorStateView(
                message: e.toString(),
                onRetry: () => ref.invalidate(membershipsProvider),
              ),
              data: (members) {
                return Card(
                  child: ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: members.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final m = members[index];
                      return ListTile(
                        leading: CircleAvatar(
                          child: Text(
                            (m.userFullName.isNotEmpty
                                    ? m.userFullName[0]
                                    : m.userEmail[0])
                                .toUpperCase(),
                          ),
                        ),
                        title: Text(
                          m.userFullName.isEmpty ? m.userEmail : m.userFullName,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${m.userEmail}\nRole: ${m.roleName} • ${m.status}',
                        ),
                        isThreeLine: true,
                        trailing: canManage && m.roleCode != 'owner'
                            ? IconButton(
                                icon: const Icon(Icons.more_vert),
                                onPressed: () =>
                                    _showMemberActions(context, ref, biz, m),
                              )
                            : Chip(label: Text(m.roleName)),
                      );
                    },
                  ),
                );
              },
            ),
            const SizedBox(height: 22),
            Text(
              'Invitations',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            invitesAsync.when(
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text(e.toString()),
              data: (invites) {
                if (invites.isEmpty) {
                  return const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('No invitations sent yet.'),
                    ),
                  );
                }
                return Card(
                  child: ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: invites.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final inv = invites[index];
                      return ListTile(
                        title: Text(inv.email),
                        subtitle: Text(
                          '${inv.roleName} • ${inv.status} • Expires ${Formatters.dateOnly(inv.expiresAt)}',
                        ),
                        trailing: canManage && inv.status == 'pending'
                            ? TextButton(
                                onPressed: () async {
                                  try {
                                    await ref
                                        .read(teamActionsProvider)
                                        .revokeInvitation(inv.id);
                                    if (context.mounted) {
                                      showAppSnackBar(
                                        context,
                                        'Invitation revoked',
                                      );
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
                                child: const Text('Revoke'),
                              )
                            : Chip(label: Text(inv.status)),
                      );
                    },
                  ),
                );
              },
            ),
            const SizedBox(height: 22),
            Text(
              'Role & Membership Audit Trail',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            auditAsync.when(
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text(e.toString()),
              data: (logs) {
                if (logs.isEmpty) {
                  return const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('No audit events recorded yet.'),
                    ),
                  );
                }
                return Card(
                  child: ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: logs.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final log = logs[index];
                      return ListTile(
                        dense: true,
                        title: Text(
                          log.action,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          'By ${log.actorName} • ${Formatters.dateTime(log.createdAt)}',
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
