import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bizledger/core/errors/error_translator.dart';
import 'package:bizledger/core/l10n/locale_controller.dart';
import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';

/// Allows authenticated users to view and accept pending business invitations.
class PendingInvitationsScreen extends ConsumerStatefulWidget {
  const PendingInvitationsScreen({super.key});

  @override
  ConsumerState<PendingInvitationsScreen> createState() =>
      _PendingInvitationsScreenState();
}

class _PendingInvitationsScreenState
    extends ConsumerState<PendingInvitationsScreen> {
  String? _acceptingInvitationId;

  Future<void> _openTokenDialog() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (_) => const _AcceptTokenDialog(),
    );
    if (accepted == true && mounted) {
      showAppSnackBar(context, 'Invitation accepted');
      context.go('/businesses/select');
    }
  }

  Future<void> _acceptById(String invitationId, String businessName) async {
    if (_acceptingInvitationId != null) return;
    setState(() => _acceptingInvitationId = invitationId);
    try {
      await ref.read(teamActionsProvider).acceptInvitationById(invitationId);
      if (mounted) {
        final s = ref.read(appStringsProvider);
        showAppSnackBar(
          context,
          s.isAmharic ? '$businessName ተቀላቅለዋል' : 'Joined $businessName',
        );
        context.go('/businesses/select');
      }
    } catch (exc) {
      if (mounted) {
        showAppSnackBar(context, exc.toString(), isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _acceptingInvitationId = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pendingAsync = ref.watch(pendingInvitationsProvider);
    final s = ref.watch(appStringsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.tr('Pending Invitations')),
        actions: [
          IconButton(
            tooltip: s.tr('Enter Invite Token'),
            onPressed: _openTokenDialog,
            icon: const Icon(Icons.key_outlined),
          ),
        ],
      ),
      body: pendingAsync.when(
        loading: () => LoadingView(message: s.tr('Checking invitations...')),
        error: (err, _) => ErrorStateView(
          message: err.toString(),
          onRetry: () => ref.invalidate(pendingInvitationsProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return RefreshIndicator(
              onRefresh: () => ref.refresh(pendingInvitationsProvider.future),
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: EmptyStateView(
                      icon: Icons.mail_outline_rounded,
                      title: 'No pending invitations',
                      subtitle:
                          'Invitations sent to your verified email will appear here, or you can enter an invite token.',
                      actionLabel: 'Enter Invite Token',
                      onAction: _openTokenDialog,
                    ),
                  ),
                ),
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () => ref.refresh(pendingInvitationsProvider.future),
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final inv = items[index];
                final isAcceptingThis = _acceptingInvitationId == inv.id;
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          inv.businessName,
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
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
                          onPressed: _acceptingInvitationId != null
                              ? null
                              : () => _acceptById(inv.id, inv.businessName),
                          child: isAcceptingThis
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(s.tr('Accept Invitation')),
                        ),
                      ],
                    ),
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

class _AcceptTokenDialog extends ConsumerStatefulWidget {
  const _AcceptTokenDialog();

  @override
  ConsumerState<_AcceptTokenDialog> createState() => _AcceptTokenDialogState();
}

class _AcceptTokenDialogState extends ConsumerState<_AcceptTokenDialog> {
  final _formKey = GlobalKey<FormState>();
  final _ctrl = TextEditingController();
  bool _submitting = false;
  String? _errorText;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() => _errorText = null);
    if (!_formKey.currentState!.validate()) return;

    setState(() => _submitting = true);
    try {
      await ref
          .read(teamActionsProvider)
          .acceptInvitationByToken(_ctrl.text.trim());
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (exc) {
      if (mounted) {
        final s = ref.read(appStringsProvider);
        setState(() {
          _errorText = ErrorTranslator.toUserMessage(exc, s);
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final theme = Theme.of(context);

    return AlertDialog(
      title: Text(s.tr('Accept via Invite Token')),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _ctrl,
              enabled: !_submitting,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: s.tr('Invite Token'),
                hintText: s.tr('Paste the token shared by the business owner'),
              ),
              validator: (val) {
                final trimmed = (val ?? '').trim();
                if (trimmed.isEmpty) {
                  return s.tr('Please enter an invite token.');
                }
                if (trimmed.length < 8) {
                  return s.tr('Invite token must be at least 8 characters.');
                }
                return null;
              },
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 18,
                      color: theme.colorScheme.onErrorContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorText!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
          child: Text(s.tr('Cancel')),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(s.tr('Accept')),
        ),
      ],
    );
  }
}
