import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bizledger/core/utils/validators.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/features/businesses/domain/business_model.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';

/// Invite an employee to the active business with an assigned role.
class InviteMemberScreen extends ConsumerStatefulWidget {
  const InviteMemberScreen({super.key});

  @override
  ConsumerState<InviteMemberScreen> createState() => _InviteMemberScreenState();
}

class _InviteMemberScreenState extends ConsumerState<InviteMemberScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  String _roleCode = 'cashier';
  int _expiresDays = 7;
  bool _submitting = false;
  InvitationCreateResult? _created;

  static const _roles = [
    (
      'manager',
      'Manager',
      'Manage products, categories, inventory, and view team/reports.',
    ),
    (
      'inventory_manager',
      'Inventory Manager',
      'Manage products, categories, and record stock movements.',
    ),
    (
      'cashier',
      'Cashier',
      'View products, categories, and stock availability.',
    ),
  ];

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);
    try {
      final result = await ref.read(teamActionsProvider).invite(
            email: _emailCtrl.text,
            roleCode: _roleCode,
            expiresInDays: _expiresDays,
          );
      if (mounted) {
        setState(() => _created = result);
        showAppSnackBar(context, 'Invitation created');
      }
    } catch (exc) {
      if (mounted) showAppSnackBar(context, exc.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_created != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Invitation Created')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(
                        Icons.mark_email_unread_outlined,
                        size: 48,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Invite Ready for ${_created!.invitation.email}',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'They can sign in with ${_created!.invitation.email} and accept from My Invitations, or enter this one-time invite token:',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 14),
                      SelectableText(
                        _created!.inviteToken,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontFamily: 'monospace',
                        ),
                      ),
                      const SizedBox(height: 14),
                      OutlinedButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: _created!.inviteToken),
                          );
                          if (context.mounted) {
                            showAppSnackBar(context, 'Invite token copied');
                          }
                        },
                        icon: const Icon(Icons.copy_rounded),
                        label: const Text('Copy Invite Token'),
                      ),
                      const SizedBox(height: 10),
                      FilledButton(
                        onPressed: () => context.pop(),
                        child: const Text('Done'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Invite Team Member')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Employee Email *',
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                    validator: (v) => Validators.email(v),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Select Role',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  RadioGroup<String>(
                    groupValue: _roleCode,
                    onChanged: (v) {
                      if (v != null) setState(() => _roleCode = v);
                    },
                    child: Column(
                      children: [
                        for (final r in _roles)
                          Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: RadioListTile<String>(
                              value: r.$1,
                              title: Text(
                                r.$2,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(r.$3),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    initialValue: _expiresDays,
                    decoration: const InputDecoration(
                      labelText: 'Invitation Expiration',
                    ),
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('1 day')),
                      DropdownMenuItem(value: 7, child: Text('7 days')),
                      DropdownMenuItem(value: 14, child: Text('14 days')),
                      DropdownMenuItem(value: 30, child: Text('30 days')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _expiresDays = v);
                    },
                  ),
                  const SizedBox(height: 22),
                  FilledButton(
                    onPressed: _submitting ? null : _submit,
                    child: Text(_submitting ? 'Sending...' : 'Send Invitation'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
