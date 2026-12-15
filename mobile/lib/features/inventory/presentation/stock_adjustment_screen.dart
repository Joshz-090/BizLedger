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

/// Screen 14: Stock-in, stock-out, and adjustment form with review & confirmation.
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
  final _notesCtrl = TextEditingController();

  String? _selectedProductId;
  String _movementType = 'adjustment_in';
  bool _isSubmitting = false;

  bool get _isIncoming =>
      _movementType == 'adjustment_in' || _movementType == 'stock_in';

  @override
  void initState() {
    super.initState();
    _selectedProductId = widget.initialProductId;
  }

  @override
  void dispose() {
    _quantityCtrl.dispose();
    _reasonCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _reviewAndSubmit(ProductModel selectedProduct) async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    final qty = Decimal.parse(_quantityCtrl.text.trim());
    final projected = _isIncoming
        ? selectedProduct.currentStock + qty
        : selectedProduct.currentStock - qty;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('Review Stock Movement'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Product: ${selectedProduct.name}'),
            const SizedBox(height: 6),
            Text(
              'Current Stock: ${Formatters.quantity(selectedProduct.currentStock, selectedProduct.unit)}',
            ),
            Text(
              'Change: ${_isIncoming ? '+' : '-'}${Formatters.quantity(qty, selectedProduct.unit)} ($_movementType)',
            ),
            Text(
              'Projected Stock: ${Formatters.quantity(projected, selectedProduct.unit)}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text('Reason: ${_reasonCtrl.text.trim()}'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('Edit'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dCtx, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isSubmitting = true);
    try {
      await ref.read(inventoryActionsProvider).adjustStock(
            StockAdjustmentInput(
              productId: selectedProduct.id,
              direction: _isIncoming ? 'in' : 'out',
              movementType: _movementType,
              quantity: qty,
              reason: _reasonCtrl.text,
              notes: _notesCtrl.text,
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
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        initialValue: _movementType,
                        decoration: const InputDecoration(
                          labelText: 'Movement Type *',
                          prefixIcon: Icon(Icons.swap_vert_rounded),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'adjustment_in',
                            child: Text('Adjustment In (+)'),
                          ),
                          DropdownMenuItem(
                            value: 'stock_in',
                            child: Text('Stock In (+)'),
                          ),
                          DropdownMenuItem(
                            value: 'adjustment_out',
                            child: Text('Adjustment Out (-)'),
                          ),
                          DropdownMenuItem(
                            value: 'stock_out',
                            child: Text('Stock Out (-)'),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _movementType = v);
                        },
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
                        maxLines: 2,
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
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _notesCtrl,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Additional Notes (optional)',
                        ),
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: _isSubmitting
                            ? null
                            : () {
                                if (selectedProduct == null) {
                                  _formKey.currentState!.validate();
                                  return;
                                }
                                _reviewAndSubmit(selectedProduct);
                              },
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
