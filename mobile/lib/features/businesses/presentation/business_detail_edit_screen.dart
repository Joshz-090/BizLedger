import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bizledger/core/utils/validators.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';

/// View and edit active business details, timezone, currency, and archive business.
class BusinessDetailEditScreen extends ConsumerStatefulWidget {
  const BusinessDetailEditScreen({super.key});

  @override
  ConsumerState<BusinessDetailEditScreen> createState() =>
      _BusinessDetailEditScreenState();
}

class _BusinessDetailEditScreenState
    extends ConsumerState<BusinessDetailEditScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();

  String _businessType = 'Retail';
  String _currency = 'ETB';
  String _timezone = 'Africa/Addis_Ababa';
  bool _allowNegativeStock = false;
  bool _initialized = false;
  bool _saving = false;

  static const _businessTypes = [
    'Retail',
    'Wholesale',
    'Mini Market',
    'Pharmacy',
    'Electronics',
    'Hardware & Building',
    'Food & Beverage',
    'Manufacturing',
    'Services',
    'Other',
  ];
  static const _currencies = ['ETB', 'USD', 'EUR'];
  static const _timezones = ['Africa/Addis_Ababa', 'Africa/Nairobi', 'UTC'];

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _cityCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(businessControllerProvider.notifier)
          .updateActiveBusiness(
            name: _nameCtrl.text,
            businessType: _businessType,
            description: _descCtrl.text,
            phone: _phoneCtrl.text,
            email: _emailCtrl.text,
            city: _cityCtrl.text,
            address: _addressCtrl.text,
            defaultCurrency: _currency,
            timezone: _timezone,
            allowNegativeStock: _allowNegativeStock,
          );
      if (mounted) {
        showAppSnackBar(context, 'Business updated');
        context.pop();
      }
    } catch (exc) {
      if (mounted) showAppSnackBar(context, exc.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmArchive(String businessName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Archive Business?'),
        content: Text(
          'Archive "$businessName"? Historical records remain preserved, and the business will be hidden from active workspaces.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Archive'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(businessControllerProvider.notifier)
          .archiveActiveBusiness();
      if (mounted) {
        showAppSnackBar(context, 'Business archived');
        context.go('/businesses/select');
      }
    } catch (exc) {
      if (mounted) showAppSnackBar(context, exc.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final biz = ref.watch(activeBusinessProvider);
    if (biz == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Business Details')),
        body: const EmptyStateView(
          icon: Icons.storefront_outlined,
          title: 'No active business selected',
          subtitle: 'Select a business first.',
        ),
      );
    }

    if (!_initialized) {
      _nameCtrl.text = biz.name;
      _descCtrl.text = biz.description ?? '';
      _phoneCtrl.text = biz.phone ?? '';
      _emailCtrl.text = biz.email ?? '';
      _cityCtrl.text = biz.city ?? '';
      _addressCtrl.text = biz.address ?? '';
      _businessType =
          _businessTypes.contains(biz.businessType) ? biz.businessType : 'Other';
      _currency =
          _currencies.contains(biz.defaultCurrency) ? biz.defaultCurrency : 'ETB';
      _timezone =
          _timezones.contains(biz.timezone) ? biz.timezone : 'Africa/Addis_Ababa';
      _allowNegativeStock = biz.allowNegativeStock;
      _initialized = true;
    }

    final canEdit = biz.hasPermission('business:update');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Business Details'),
        actions: [
          if (biz.isOwner)
            IconButton(
              tooltip: 'Archive Business',
              onPressed: _saving ? null : () => _confirmArchive(biz.name),
              icon: const Icon(Icons.archive_outlined),
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _nameCtrl,
                    enabled: canEdit,
                    decoration: const InputDecoration(labelText: 'Business Name *'),
                    validator: (v) => Validators.requiredText(
                      v,
                      label: 'Business name',
                      minLength: 2,
                    ),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    initialValue: _businessType,
                    decoration: const InputDecoration(labelText: 'Business Type'),
                    items: _businessTypes
                        .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                        .toList(),
                    onChanged: canEdit
                        ? (v) {
                            if (v != null) setState(() => _businessType = v);
                          }
                        : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _descCtrl,
                    enabled: canEdit,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Description (optional)',
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _currency,
                          decoration: const InputDecoration(
                            labelText: 'Currency',
                          ),
                          items: _currencies
                              .map(
                                (c) => DropdownMenuItem(value: c, child: Text(c)),
                              )
                              .toList(),
                          onChanged: canEdit
                              ? (v) {
                                  if (v != null) setState(() => _currency = v);
                                }
                              : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _timezone,
                          decoration: const InputDecoration(
                            labelText: 'Timezone',
                          ),
                          items: _timezones
                              .map(
                                (tz) =>
                                    DropdownMenuItem(value: tz, child: Text(tz)),
                              )
                              .toList(),
                          onChanged: canEdit
                              ? (v) {
                                  if (v != null) setState(() => _timezone = v);
                                }
                              : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _phoneCtrl,
                    enabled: canEdit,
                    decoration: const InputDecoration(labelText: 'Phone Number'),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _emailCtrl,
                    enabled: canEdit,
                    decoration: const InputDecoration(labelText: 'Business Email'),
                    validator: (v) => Validators.email(v, required: false),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _cityCtrl,
                    enabled: canEdit,
                    decoration: const InputDecoration(labelText: 'City'),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _addressCtrl,
                    enabled: canEdit,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Address'),
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Allow Negative Stock'),
                    subtitle: const Text(
                      'Permit stock-out adjustments below zero',
                    ),
                    value: _allowNegativeStock,
                    onChanged: canEdit
                        ? (v) => setState(() => _allowNegativeStock = v)
                        : null,
                  ),
                  if (canEdit) ...[
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _saving ? null : _save,
                      child: Text(_saving ? 'Saving...' : 'Save Business Changes'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
