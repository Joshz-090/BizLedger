import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:bizledger/core/utils/validators.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';

/// Screen 6: Register a new business (defaults to ETB / Ethiopia).
class CreateBusinessScreen extends ConsumerStatefulWidget {
  const CreateBusinessScreen({super.key});

  @override
  ConsumerState<CreateBusinessScreen> createState() =>
      _CreateBusinessScreenState();
}

class _CreateBusinessScreenState extends ConsumerState<CreateBusinessScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _cityController = TextEditingController(text: 'Addis Ababa');
  final _addressController = TextEditingController();

  String _businessType = 'Retail';
  String _currency = 'ETB';
  String _timezone = 'Africa/Addis_Ababa';
  bool _isSubmitting = false;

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
    _nameController.dispose();
    _descController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _cityController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSubmitting = true);
    try {
      await ref.read(businessControllerProvider.notifier).createBusiness(
            name: _nameController.text,
            businessType: _businessType,
            description: _descController.text,
            phone: _phoneController.text,
            email: _emailController.text,
            city: _cityController.text,
            address: _addressController.text,
            defaultCurrency: _currency,
            timezone: _timezone,
          );
      if (mounted) {
        showAppSnackBar(context, 'Business created and selected');
        context.go('/dashboard');
      }
    } catch (exc) {
      if (mounted) {
        showAppSnackBar(context, exc.toString(), isError: true);
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Create Business')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Register your business',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'You can manage multiple businesses and switch between them anytime.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 22),
                    TextFormField(
                      controller: _nameController,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Business Name *',
                        hintText: 'e.g. Bole Mini Market',
                        prefixIcon: Icon(Icons.storefront_outlined),
                      ),
                      validator: (v) => Validators.requiredText(
                        v,
                        label: 'Business name',
                        minLength: 2,
                      ),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: _businessType,
                      decoration: const InputDecoration(
                        labelText: 'Business Type *',
                        prefixIcon: Icon(Icons.category_outlined),
                      ),
                      items: _businessTypes
                          .map(
                            (t) => DropdownMenuItem(value: t, child: Text(t)),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _businessType = v);
                      },
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: _currency,
                      decoration: const InputDecoration(
                        labelText: 'Default Currency *',
                        prefixIcon: Icon(Icons.payments_outlined),
                      ),
                      items: _currencies
                          .map(
                            (c) => DropdownMenuItem(value: c, child: Text(c)),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _currency = v);
                      },
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: _timezone,
                      decoration: const InputDecoration(
                        labelText: 'Timezone *',
                        prefixIcon: Icon(Icons.schedule_outlined),
                      ),
                      items: _timezones
                          .map(
                            (tz) => DropdownMenuItem(value: tz, child: Text(tz)),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _timezone = v);
                      },
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _descController,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Business Description (optional)',
                        prefixIcon: Icon(Icons.notes_outlined),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Business Phone',
                        hintText: '+251 9...',
                        prefixIcon: Icon(Icons.phone_outlined),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Business Email (optional)',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                      validator: (v) => Validators.email(v, required: false),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _cityController,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'City / Town',
                        prefixIcon: Icon(Icons.location_city_outlined),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _addressController,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Location / Sub-city / Street',
                        hintText: 'e.g. Bole Sub-city, Woreda 03',
                        prefixIcon: Icon(Icons.place_outlined),
                      ),
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _isSubmitting ? null : _submit,
                      child: _isSubmitting
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Create Business'),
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
}
