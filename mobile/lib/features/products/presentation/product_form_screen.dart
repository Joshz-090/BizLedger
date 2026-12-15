import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/utils/validators.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/categories/presentation/category_controller.dart';
import 'package:bizledger/features/products/domain/product_model.dart';
import 'package:bizledger/features/products/presentation/product_controller.dart';

/// Screen 10: Add or edit a product (supports opening stock on creation).
class ProductFormScreen extends ConsumerStatefulWidget {
  const ProductFormScreen({super.key, this.productId});

  final String? productId;

  bool get isEditing => productId != null;

  @override
  ConsumerState<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends ConsumerState<ProductFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _skuCtrl = TextEditingController();
  final _barcodeCtrl = TextEditingController();
  final _descriptionCtrl = TextEditingController();
  final _purchaseCostCtrl = TextEditingController(text: '0.00');
  final _sellingPriceCtrl = TextEditingController(text: '0.00');
  final _minStockCtrl = TextEditingController(text: '0');
  final _openingStockCtrl = TextEditingController(text: '0');
  final _openingReasonCtrl = TextEditingController();
  final _imageUrlCtrl = TextEditingController();

  String _unit = 'piece';
  String? _categoryId;
  bool _populated = false;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _skuCtrl.dispose();
    _barcodeCtrl.dispose();
    _descriptionCtrl.dispose();
    _purchaseCostCtrl.dispose();
    _sellingPriceCtrl.dispose();
    _minStockCtrl.dispose();
    _openingStockCtrl.dispose();
    _openingReasonCtrl.dispose();
    _imageUrlCtrl.dispose();
    super.dispose();
  }

  void _populateFrom(ProductModel product) {
    if (_populated) return;
    _nameCtrl.text = product.name;
    _skuCtrl.text = product.sku;
    _barcodeCtrl.text = product.barcode ?? '';
    _descriptionCtrl.text = product.description ?? '';
    _imageUrlCtrl.text = product.imageUrl ?? '';
    _purchaseCostCtrl.text = product.purchaseCost.toStringAsFixed(2);
    _sellingPriceCtrl.text = product.sellingPrice.toStringAsFixed(2);
    _minStockCtrl.text = Formatters.decimalPlain(product.minStockThreshold);
    _unit = product.unit;
    _categoryId = product.categoryId;
    _populated = true;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSubmitting = true);

    try {
      final actions = ref.read(productActionsProvider);
      if (widget.isEditing) {
        await actions.update(
          widget.productId!,
          ProductUpdateInput(
            name: _nameCtrl.text,
            sku: _skuCtrl.text,
            barcode: _barcodeCtrl.text,
            description: _descriptionCtrl.text,
            categoryId: _categoryId,
            includeCategory: true,
            unit: _unit,
            purchaseCost: Decimal.parse(_purchaseCostCtrl.text.trim()),
            sellingPrice: Decimal.parse(_sellingPriceCtrl.text.trim()),
            minStockThreshold: Decimal.parse(_minStockCtrl.text.trim()),
            imageUrl: _imageUrlCtrl.text,
          ),
        );
        if (mounted) {
          showAppSnackBar(context, 'Product updated');
          context.pop();
        }
      } else {
        final created = await actions.create(
          ProductCreateInput(
            name: _nameCtrl.text,
            sku: _skuCtrl.text,
            barcode: _barcodeCtrl.text,
            description: _descriptionCtrl.text,
            categoryId: _categoryId,
            unit: _unit,
            purchaseCost: Decimal.parse(_purchaseCostCtrl.text.trim()),
            sellingPrice: Decimal.parse(_sellingPriceCtrl.text.trim()),
            minStockThreshold: Decimal.parse(_minStockCtrl.text.trim()),
            openingStock: Decimal.parse(_openingStockCtrl.text.trim()),
            openingStockReason: _openingReasonCtrl.text,
            imageUrl: _imageUrlCtrl.text,
            idempotencyKey: const Uuid().v4(),
          ),
        );
        if (mounted) {
          showAppSnackBar(context, 'Product created');
          context.go('/products/${created.id}');
        }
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
    final currency =
        ref.watch(activeBusinessProvider)?.defaultCurrency ?? 'ETB';
    final categoriesAsync = ref.watch(categoriesProvider(false));

    if (widget.isEditing) {
      final productAsync = ref.watch(productDetailProvider(widget.productId!));
      return productAsync.when(
        loading: () => Scaffold(
          appBar: AppBar(title: const Text('Edit Product')),
          body: const LoadingView(message: 'Loading product...'),
        ),
        error: (err, _) => Scaffold(
          appBar: AppBar(title: const Text('Edit Product')),
          body: ErrorStateView(
            message: err.toString(),
            onRetry: () =>
                ref.invalidate(productDetailProvider(widget.productId!)),
          ),
        ),
        data: (product) {
          _populateFrom(product);
          return _buildScaffold(context, currency, categoriesAsync);
        },
      );
    }

    return _buildScaffold(context, currency, categoriesAsync);
  }

  Widget _buildScaffold(
    BuildContext context,
    String currency,
    AsyncValue<List<dynamic>> categoriesAsync,
  ) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Edit Product' : 'Add Product'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Product Name *',
                      ),
                      validator: (v) =>
                          Validators.requiredText(v, label: 'Product name'),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _skuCtrl,
                            decoration: const InputDecoration(
                              labelText: 'SKU *',
                              hintText: 'e.g. TEFF-001',
                            ),
                            validator: (v) =>
                                Validators.requiredText(v, label: 'SKU'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _barcodeCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Barcode (optional)',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    categoriesAsync.when(
                      loading: () => const LinearProgressIndicator(),
                      error: (_, _) => const SizedBox.shrink(),
                      data: (categories) {
                        return DropdownButtonFormField<String?>(
                          initialValue: categories.any((c) => c.id == _categoryId)
                              ? _categoryId
                              : null,
                          decoration: const InputDecoration(
                            labelText: 'Category (optional)',
                          ),
                          items: [
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('Uncategorized'),
                            ),
                            for (final cat in categories)
                              DropdownMenuItem<String?>(
                                value: cat.id as String,
                                child: Text(cat.name as String),
                              ),
                          ],
                          onChanged: (val) => setState(() => _categoryId = val),
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: _unit,
                      decoration: const InputDecoration(
                        labelText: 'Unit of Measurement *',
                      ),
                      items: kProductUnits
                          .map(
                            (u) => DropdownMenuItem(
                              value: u,
                              child: Text(Formatters.unitDisplayName(u)),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _unit = v);
                      },
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _purchaseCostCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              labelText: 'Purchase Cost ($currency) *',
                            ),
                            validator: (v) => Validators.nonNegativeDecimal(
                              v,
                              label: 'Purchase cost',
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _sellingPriceCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              labelText: 'Selling Price ($currency) *',
                            ),
                            validator: (v) => Validators.nonNegativeDecimal(
                              v,
                              label: 'Selling price',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _minStockCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText:
                            'Minimum Stock Threshold (${Formatters.unitLabel(_unit)}) *',
                      ),
                      validator: (v) => Validators.nonNegativeDecimal(
                        v,
                        label: 'Minimum stock threshold',
                      ),
                    ),
                    if (!widget.isEditing) ...[
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _openingStockCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText:
                              'Opening Stock (${Formatters.unitLabel(_unit)})',
                          helperText:
                              'Recorded as an opening_stock inventory ledger entry',
                        ),
                        validator: (v) => Validators.nonNegativeDecimal(
                          v,
                          label: 'Opening stock',
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _openingReasonCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Opening Stock Note (optional)',
                          hintText: 'e.g. Initial shelf count',
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _imageUrlCtrl,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                        labelText: 'Product Image URL (optional)',
                        hintText: 'https://...',
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _descriptionCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Description (optional)',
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
                          : Text(
                              widget.isEditing
                                  ? 'Save Product Changes'
                                  : 'Create Product',
                            ),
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
