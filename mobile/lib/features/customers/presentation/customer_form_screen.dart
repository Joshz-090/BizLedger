import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/customers/domain/customer_model.dart';
import 'package:bizledger/features/customers/presentation/customer_controller.dart';

class CustomerFormScreen extends ConsumerStatefulWidget {
  const CustomerFormScreen({super.key, this.customerId});

  final String? customerId;

  bool get isEditing => customerId != null;

  @override
  ConsumerState<CustomerFormScreen> createState() => _CustomerFormScreenState();
}

class _CustomerFormScreenState extends ConsumerState<CustomerFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _creditLimitCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  String _customerType = 'individual';
  bool _isActive = true;
  bool _initialized = false;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _addressCtrl.dispose();
    _creditLimitCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _populate(CustomerModel c) {
    if (_initialized) return;
    _nameCtrl.text = c.name;
    _phoneCtrl.text = c.phone ?? '';
    _emailCtrl.text = c.email ?? '';
    _addressCtrl.text = c.address ?? '';
    _creditLimitCtrl.text =
        c.creditLimit != null ? c.creditLimit!.toStringAsFixed(2) : '';
    _notesCtrl.text = c.notes ?? '';
    _customerType = c.customerType;
    _isActive = c.isActive;
    _initialized = true;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final rawLimit = _creditLimitCtrl.text.trim();
    final parsedLimit =
        rawLimit.isEmpty ? null : Decimal.tryParse(rawLimit);
    setState(() => _isSubmitting = true);
    try {
      if (widget.isEditing) {
        await ref.read(customersProvider.notifier).updateCustomer(
              widget.customerId!,
              CustomerUpdateInput(
                name: _nameCtrl.text,
                phone: _phoneCtrl.text,
                email: _emailCtrl.text,
                address: _addressCtrl.text,
                customerType: _customerType,
                creditLimit: parsedLimit,
                clearCreditLimit: rawLimit.isEmpty,
                notes: _notesCtrl.text,
                isActive: _isActive,
              ),
            );
      } else {
        await ref.read(customersProvider.notifier).createCustomer(
              CustomerCreateInput(
                name: _nameCtrl.text,
                phone: _phoneCtrl.text,
                email: _emailCtrl.text,
                address: _addressCtrl.text,
                customerType: _customerType,
                creditLimit: parsedLimit,
                notes: _notesCtrl.text,
              ),
            );
      }
      if (!mounted) return;
      showAppSnackBar(
        context,
        widget.isEditing
            ? 'Customer updated successfully'
            : 'Customer created successfully',
      );
      context.pop();
    } catch (exc) {
      if (!mounted) return;
      showAppSnackBar(context, exc.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isEditing) {
      final detailAsync = ref.watch(customerDetailProvider(widget.customerId!));
      return detailAsync.when(
        loading: () => const Scaffold(body: LoadingView()),
        error: (err, _) => Scaffold(
          appBar: AppBar(title: const Text('Edit Customer')),
          body: ErrorStateView(message: err.toString()),
        ),
        data: (customer) {
          if (customer == null) {
            return Scaffold(
              appBar: AppBar(title: const Text('Edit Customer')),
              body: const ErrorStateView(message: 'Customer not found'),
            );
          }
          _populate(customer);
          return _buildForm(context);
        },
      );
    }
    return _buildForm(context);
  }

  Widget _buildForm(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Edit Customer' : 'New Customer'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Customer Name *',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
              textInputAction: TextInputAction.next,
              validator: (v) =>
                  v == null || v.trim().isEmpty ? 'Enter customer name' : null,
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _customerType,
              decoration: const InputDecoration(
                labelText: 'Customer Type',
                prefixIcon: Icon(Icons.badge_outlined),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'individual',
                  child: Text('Individual'),
                ),
                DropdownMenuItem(
                  value: 'organization',
                  child: Text('Organization / Business'),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _customerType = v);
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _phoneCtrl,
              decoration: const InputDecoration(
                labelText: 'Phone Number',
                hintText: '+251 9...',
                prefixIcon: Icon(Icons.phone_outlined),
              ),
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _emailCtrl,
              decoration: const InputDecoration(
                labelText: 'Email (Optional)',
                prefixIcon: Icon(Icons.email_outlined),
              ),
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _addressCtrl,
              decoration: const InputDecoration(
                labelText: 'Address (Optional)',
                prefixIcon: Icon(Icons.location_on_outlined),
              ),
              maxLines: 2,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _creditLimitCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Credit Limit (Optional)',
                hintText: 'Leave blank for no credit limit',
                prefixIcon: Icon(Icons.credit_score_outlined),
              ),
              validator: (v) {
                final t = v?.trim() ?? '';
                if (t.isEmpty) return null;
                final parsed = Decimal.tryParse(t);
                if (parsed == null || parsed < Decimal.zero) {
                  return 'Enter a valid non-negative amount';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _notesCtrl,
              decoration: const InputDecoration(
                labelText: 'Notes (Optional)',
                prefixIcon: Icon(Icons.notes_rounded),
              ),
              maxLines: 3,
            ),
            if (widget.isEditing) ...[
              const SizedBox(height: 12),
              SwitchListTile(
                title: const Text('Active Customer'),
                subtitle: const Text('Inactive customers are hidden by default'),
                value: _isActive,
                onChanged: (v) => setState(() => _isActive = v),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _isSubmitting ? null : _submit,
              icon: _isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_rounded),
              label: Text(
                widget.isEditing ? 'Save Changes' : 'Create Customer',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
