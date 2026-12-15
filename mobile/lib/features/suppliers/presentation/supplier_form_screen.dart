import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bizledger/core/errors/app_exception.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/suppliers/domain/supplier_model.dart';
import 'package:bizledger/features/suppliers/presentation/supplier_controller.dart';

class SupplierFormScreen extends ConsumerStatefulWidget {
  const SupplierFormScreen({super.key, this.supplierId});

  final String? supplierId;

  bool get isEditing => supplierId != null;

  @override
  ConsumerState<SupplierFormScreen> createState() => _SupplierFormScreenState();
}

class _SupplierFormScreenState extends ConsumerState<SupplierFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _contactCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _taxIdCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  bool _isActive = true;
  bool _initialized = false;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _contactCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _addressCtrl.dispose();
    _taxIdCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _populate(SupplierModel s) {
    if (_initialized) return;
    _nameCtrl.text = s.name;
    _contactCtrl.text = s.contactPerson ?? '';
    _phoneCtrl.text = s.phone ?? '';
    _emailCtrl.text = s.email ?? '';
    _addressCtrl.text = s.address ?? '';
    _taxIdCtrl.text = s.taxId ?? '';
    _notesCtrl.text = s.notes ?? '';
    _isActive = s.isActive;
    _initialized = true;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSubmitting = true);
    try {
      if (widget.isEditing) {
        await ref.read(suppliersProvider.notifier).updateSupplier(
              widget.supplierId!,
              SupplierUpdateInput(
                name: _nameCtrl.text,
                contactPerson: _contactCtrl.text,
                phone: _phoneCtrl.text,
                email: _emailCtrl.text,
                address: _addressCtrl.text,
                taxId: _taxIdCtrl.text,
                notes: _notesCtrl.text,
                isActive: _isActive,
              ),
            );
      } else {
        await ref.read(suppliersProvider.notifier).createSupplier(
              SupplierCreateInput(
                name: _nameCtrl.text,
                contactPerson: _contactCtrl.text,
                phone: _phoneCtrl.text,
                email: _emailCtrl.text,
                address: _addressCtrl.text,
                taxId: _taxIdCtrl.text,
                notes: _notesCtrl.text,
              ),
            );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.isEditing
                ? 'Supplier updated successfully'
                : 'Supplier created successfully',
          ),
        ),
      );
      context.pop();
    } on AppException catch (exc) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(exc.message)),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isEditing) {
      final detailAsync = ref.watch(supplierDetailProvider(widget.supplierId!));
      return detailAsync.when(
        loading: () => const Scaffold(body: LoadingView()),
        error: (err, _) => Scaffold(
          appBar: AppBar(title: const Text('Edit Supplier')),
          body: ErrorStateView(message: err.toString()),
        ),
        data: (supplier) {
          if (supplier == null) {
            return Scaffold(
              appBar: AppBar(title: const Text('Edit Supplier')),
              body: const ErrorStateView(message: 'Supplier not found'),
            );
          }
          _populate(supplier);
          return _buildForm(context);
        },
      );
    }
    return _buildForm(context);
  }

  Widget _buildForm(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Edit Supplier' : 'New Supplier'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Supplier Name *',
                prefixIcon: Icon(Icons.local_shipping_outlined),
              ),
              textInputAction: TextInputAction.next,
              validator: (v) =>
                  v == null || v.trim().isEmpty ? 'Enter supplier name' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _contactCtrl,
              decoration: const InputDecoration(
                labelText: 'Contact Person (Optional)',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
              textInputAction: TextInputAction.next,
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
              controller: _taxIdCtrl,
              decoration: const InputDecoration(
                labelText: 'TIN / Tax ID (Optional)',
                prefixIcon: Icon(Icons.assignment_ind_outlined),
              ),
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
                title: const Text('Active Supplier'),
                subtitle: const Text('Inactive suppliers are hidden by default'),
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
                widget.isEditing ? 'Save Changes' : 'Create Supplier',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
