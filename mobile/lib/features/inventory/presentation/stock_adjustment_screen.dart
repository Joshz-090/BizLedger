import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/utils/validators.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/core/widgets/state_views.dart';
import 'package:bizledger/features/inventory/domain/inventory_models.dart';
import 'package:bizledger/features/inventory/presentation/inventory_controller.dart';
import 'package:bizledger/features/products/domain/product_model.dart';
import 'package:bizledger/features/products/presentation/product_controller.dart';

/// Screen 14: Manual stock adjustment screen with direction, quantity, and audit reason.
class StockAdjustmentScreen extends ConsumerStatefulWidget {
  const StockAdjustmentScreen({super.key, this.initialProductId});

  final String? initialProductId;

  @override
  ConsumerState<StockAdjustmentScreen> createState() =>
      _StockAdjustmentScreenState();
}

class _StockAdjustmentScreenState extends ConsumerState<StockAdjustmentScreen> {
  final _formKey = GlobalKey<FormState>();
  final _quantityCtrl = TextEditingController();
  final _reasonCtrl = TextEditingController();

  String? _selectedProductId;
  String _direction = 'in';
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _selectedProductId = widget.initialProductId;
  }

  @override
  void dispose() {
    _quantityCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedProductId == null) {
      showAppSnackBar(context, 'Please select a product', isError: true);
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await ref.read(inventoryActionsProvider).adjustStock(
            StockAdjustmentInput(
              productId: _selectedProductId!,
              direction: _direction,
              quantity: Decimal.parse(_quantityCtrl.text.trim()),
              reason: _reasonCtrl.text,
              idempotencyKey: const Uuid().v4(),
            ),
          );
      if (mounted) {
        showAppSnackBar(context, 'Stock adjustment recorded');
        context.pop();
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
    final productsAsync = ref.watch(productsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Stock Adjustment')),
      body: productsAsync.when(
        loading: () => const LoadingView(message: 'Loading products...'),
        error: (err, _) => ErrorStateView(
          message: err.toString(),
          onRetry: () => ref.invalidate(productsProvider),
        ),
        data: (page) {
          final activeProducts =
              page.items.where((p) => !p.isArchived).toList(growable: false);
          if (activeProducts.isEmpty) {
            return EmptyStateView(
              icon: Icons.inventory_2_outlined,
              title: 'No active products to adjust',
              subtitle: 'Create an active product before adjusting stock.',
              actionLabel: 'Add Product',
              onAction: () => context.go('/products/new'),
            );
          }

          ProductModel? selectedProduct;
          if (_selectedProductId != null) {
            for (final p in activeProducts) {
              if (p.id == _selectedProductId) {
                selectedProduct = p;
                break;
              }
            }
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: selectedProduct?.id,
                        decoration: const InputDecoration(
                          labelText: 'Product *',
                          prefixIcon: Icon(Icons.inventory_2_outlined),
                        ),
                        items: activeProducts
                            .map(
                              (p) => DropdownMenuItem(
                                value: p.id,
                                child: Text(
                                  '${p.name} (${Formatters.quantity(p.currentStock, p.unit)})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) =>
                            setState(() => _selectedProductId = v),
                        validator: (v) =>
                            v == null ? 'Select a product' : null,
                      ),
                      if (selectedProduct != null) ...[
                        const SizedBox(height: 12),
                        Card(
                          child: ListTile(
                            title: const Text('Current Available Stock'),
                            trailing: Text(
                              Formatters.quantity(
                                selectedProduct.currentStock,
                                selectedProduct.unit,
                              ),
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      const Text(
                        'Adjustment Type',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(
                            value: 'in',
                            label: Text('Add Stock (+)'),
                            icon: Icon(Icons.add_circle_outline),
                          ),
                          ButtonSegment(
                            value: 'out',
                            label: Text('Remove Stock (-)'),
                            icon: Icon(Icons.remove_circle_outline),
                          ),
                        ],
                        selected: {_direction},
                        onSelectionChanged: (sel) =>
                            setState(() => _direction = sel.first),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _quantityCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: selectedProduct != null
                              ? 'Quantity (${Formatters.unitLabel(selectedProduct.unit)}) *'
                              : 'Quantity *',
                        ),
                        validator: (v) => Validators.positiveDecimal(v),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _reasonCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Reason for Adjustment *',
                          hintText:
                              'e.g. Stock recount correction, damaged goods, new supplier delivery',
                        ),
                        validator: (v) => Validators.requiredText(
                          v,
                          label: 'Reason',
                          minLength: 3,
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
                            : const Text('Record Stock Adjustment'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
