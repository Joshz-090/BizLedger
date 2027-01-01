import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import 'package:bizledger/core/errors/app_exception.dart';
import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/products/data/product_repository.dart';
import 'package:bizledger/features/products/domain/product_model.dart';
import 'package:bizledger/features/purchases/domain/purchase_model.dart';
import 'package:bizledger/features/purchases/presentation/purchase_controller.dart';
import 'package:bizledger/features/sales/domain/sale_model.dart';
import 'package:bizledger/features/suppliers/data/supplier_repository.dart';
import 'package:bizledger/features/suppliers/domain/supplier_model.dart';

class _PurchaseCartLine {
  _PurchaseCartLine({
    required this.product,
    required this.quantity,
    required this.unitCost,
    required this.discount,
  });

  final ProductModel product;
  Decimal quantity;
  Decimal unitCost;
  Decimal discount;

  Decimal get lineSubtotal => quantity * unitCost;
  Decimal get lineTotal => (lineSubtotal - discount) < Decimal.zero
      ? Decimal.zero
      : lineSubtotal - discount;
}

class CreatePurchaseScreen extends ConsumerStatefulWidget {
  const CreatePurchaseScreen({super.key});

  @override
  ConsumerState<CreatePurchaseScreen> createState() =>
      _CreatePurchaseScreenState();
}

class _CreatePurchaseScreenState extends ConsumerState<CreatePurchaseScreen> {
  final _discountCtrl = TextEditingController(text: '0');
  final _taxRateCtrl = TextEditingController(text: '0');
  final _paidAmountCtrl = TextEditingController();
  final _payRefCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  final String _purchaseIdempotencyKey = const Uuid().v4();
  final String _payIdempotencyKey = const Uuid().v4();

  SupplierModel? _selectedSupplier;
  final List<_PurchaseCartLine> _lines = [];
  String _purchaseStatus = 'received'; // received, ordered, draft
  String _paymentMode = 'unpaid'; // full_paid, partial, unpaid
  String _paymentMethod = 'cash';
  bool _isSubmitting = false;

  @override
  void dispose() {
    _discountCtrl.dispose();
    _taxRateCtrl.dispose();
    _paidAmountCtrl.dispose();
    _payRefCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Decimal get _subtotal {
    var sum = Decimal.zero;
    for (final line in _lines) {
      sum += line.lineSubtotal;
    }
    return sum;
  }

  Decimal get _lineDiscounts {
    var sum = Decimal.zero;
    for (final line in _lines) {
      sum += line.discount;
    }
    return sum;
  }

  Decimal get _orderDiscount =>
      Decimal.tryParse(_discountCtrl.text.trim()) ?? Decimal.zero;

  Decimal get _taxRate =>
      Decimal.tryParse(_taxRateCtrl.text.trim()) ?? Decimal.zero;

  Decimal get _taxableBase {
    final base = _subtotal - _lineDiscounts - _orderDiscount;
    return base < Decimal.zero ? Decimal.zero : base;
  }

  Decimal get _taxAmount {
    if (_taxRate <= Decimal.zero) return Decimal.zero;
    final ratio = (_taxRate / Decimal.fromInt(100)).toDecimal(
      scaleOnInfinitePrecision: 6,
    );
    return _taxableBase * ratio;
  }

  Decimal get _grandTotal => _taxableBase + _taxAmount;

  Future<void> _pickSupplier() async {
    final biz = ref.read(activeBusinessProvider);
    if (biz == null) return;
    final selected = await showModalBottomSheet<_PickedSupplier>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _SupplierPickerSheet(businessId: biz.id),
    );
    if (selected != null) {
      setState(() => _selectedSupplier = selected.supplier);
    }
  }

  Future<void> _pickProduct() async {
    final biz = ref.read(activeBusinessProvider);
    if (biz == null) return;
    final product = await showModalBottomSheet<ProductModel>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PurchaseProductPickerSheet(businessId: biz.id),
    );
    if (product == null) return;

    setState(() {
      final idx = _lines.indexWhere((e) => e.product.id == product.id);
      if (idx >= 0) {
        _lines[idx].quantity += Decimal.one;
      } else {
        _lines.add(
          _PurchaseCartLine(
            product: product,
            quantity: Decimal.one,
            unitCost: product.purchaseCost,
            discount: Decimal.zero,
          ),
        );
      }
    });
  }

  Future<void> _editCartLine(_PurchaseCartLine line) async {
    final qtyCtrl = TextEditingController(
      text: Formatters.decimalPlain(line.quantity),
    );
    final costCtrl = TextEditingController(
      text: line.unitCost.toStringAsFixed(2),
    );
    final discCtrl = TextEditingController(
      text: line.discount.toStringAsFixed(2),
    );

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(line.product.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: qtyCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText:
                    'Quantity (${Formatters.unitLabel(line.product.unit)})',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: costCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Unit Purchase Cost'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: discCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Line Discount'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Apply'),
          ),
        ],
      ),
    );

    if (ok == true) {
      final q = Decimal.tryParse(qtyCtrl.text.trim()) ?? Decimal.zero;
      final c = Decimal.tryParse(costCtrl.text.trim()) ?? line.unitCost;
      final d = Decimal.tryParse(discCtrl.text.trim()) ?? Decimal.zero;
      if (q > Decimal.zero && c >= Decimal.zero && d >= Decimal.zero) {
        setState(() {
          line.quantity = q;
          line.unitCost = c;
          line.discount = d;
        });
      }
    }
    qtyCtrl.dispose();
    costCtrl.dispose();
    discCtrl.dispose();
  }

  Future<void> _submit() async {
    if (_lines.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add at least one product to purchase')),
      );
      return;
    }

    SalePaymentInput? initialPayment;
    if (_purchaseStatus != 'draft') {
      if (_paymentMode == 'full_paid' && _grandTotal > Decimal.zero) {
        initialPayment = SalePaymentInput(
          amount: _grandTotal,
          paymentMethod: _paymentMethod,
          referenceNumber: _payRefCtrl.text,
          idempotencyKey: _payIdempotencyKey,
        );
      } else if (_paymentMode == 'partial') {
        final paid = Decimal.tryParse(_paidAmountCtrl.text.trim()) ?? Decimal.zero;
        if (paid <= Decimal.zero || paid > _grandTotal) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Partial payment must be > 0 and <= grand total',
              ),
            ),
          );
          return;
        }
        initialPayment = SalePaymentInput(
          amount: paid,
          paymentMethod: _paymentMethod,
          referenceNumber: _payRefCtrl.text,
          idempotencyKey: _payIdempotencyKey,
        );
      }
    }

    setState(() => _isSubmitting = true);
    try {
      final created = await ref.read(purchasesProvider.notifier).createPurchase(
            PurchaseCreateInput(
              supplierId: _selectedSupplier?.id,
              status: _purchaseStatus,
              discountAmount: _orderDiscount,
              taxRate: _taxRate,
              notes: _notesCtrl.text,
              idempotencyKey: _purchaseIdempotencyKey,
              items: _lines
                  .map(
                    (l) => PurchaseItemInput(
                      productId: l.product.id,
                      quantity: l.quantity,
                      unitCost: l.unitCost,
                      discountAmount: l.discount,
                    ),
                  )
                  .toList(growable: false),
              initialPayment: initialPayment,
            ),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Purchase ${created.referenceNumber} saved'),
        ),
      );
      context.pushReplacement('/purchases/${created.id}');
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
    final activeBiz = ref.watch(activeBusinessProvider);
    final currency = activeBiz?.defaultCurrency ?? 'ETB';
    final canPay = activeBiz?.hasPermission('purchase:payment') ?? false;
    final canCreateProduct = activeBiz?.hasPermission('product:write') ?? false;

    return Scaffold(
      appBar: AppBar(
        title: const Text('New Purchase'),
        actions: [
          if (canCreateProduct)
            IconButton(
              tooltip: 'Create New Product',
              icon: const Icon(Icons.add_box_outlined),
              onPressed: () => context.push('/products/new'),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.local_shipping_outlined),
              title: Text(
                _selectedSupplier?.name ?? 'Guest (One-time Supplier)',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                _selectedSupplier?.phone ??
                    'Default one-time guest • Tap to select a registered supplier',
              ),
              trailing: _selectedSupplier != null
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded),
                      tooltip: 'Switch back to Guest',
                      onPressed: () => setState(() => _selectedSupplier = null),
                    )
                  : const Icon(Icons.chevron_right_rounded),
              onTap: _pickSupplier,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Items (${_lines.length})',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 40),
                ),
                onPressed: _pickProduct,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add Product'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_lines.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Center(
                  child: Text('Add products to record supplier purchase'),
                ),
              ),
            )
          else
            ..._lines.asMap().entries.map((entry) {
              final idx = entry.key;
              final line = entry.value;
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              line.product.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            onPressed: () => _editCartLine(line),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline_rounded,
                                size: 18),
                            onPressed: () =>
                                setState(() => _lines.removeAt(idx)),
                          ),
                        ],
                      ),
                      Text(
                        'Unit cost: ${Formatters.money(line.unitCost, currency: currency)} • Current stock: ${Formatters.quantity(line.product.currentStock, line.product.unit)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          IconButton.outlined(
                            onPressed: line.quantity > Decimal.one
                                ? () => setState(
                                    () => line.quantity -= Decimal.one)
                                : null,
                            icon: const Icon(Icons.remove_rounded, size: 18),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Text(
                              Formatters.quantity(
                                line.quantity,
                                line.product.unit,
                              ),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                          IconButton.outlined(
                            onPressed: () =>
                                setState(() => line.quantity += Decimal.one),
                            icon: const Icon(Icons.add_rounded, size: 18),
                          ),
                          const Spacer(),
                          Text(
                            Formatters.money(line.lineTotal, currency: currency),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Purchase Totals',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _discountCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Discount ($currency)',
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _taxRateCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Tax Rate (%)',
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _LineRow('Subtotal', Formatters.money(_subtotal, currency: currency)),
                  _LineRow(
                    'Total Discount',
                    Formatters.money(
                      _lineDiscounts + _orderDiscount,
                      currency: currency,
                    ),
                  ),
                  _LineRow('Tax', Formatters.money(_taxAmount, currency: currency)),
                  const Divider(),
                  _LineRow(
                    'Grand Total',
                    Formatters.money(_grandTotal, currency: currency),
                    bold: true,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Receipt Status & Payment',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Received (+Stock)'),
                        selected: _purchaseStatus == 'received',
                        onSelected: (_) =>
                            setState(() => _purchaseStatus = 'received'),
                      ),
                      ChoiceChip(
                        label: const Text('Ordered'),
                        selected: _purchaseStatus == 'ordered',
                        onSelected: (_) =>
                            setState(() => _purchaseStatus = 'ordered'),
                      ),
                      ChoiceChip(
                        label: const Text('Draft'),
                        selected: _purchaseStatus == 'draft',
                        onSelected: (_) =>
                            setState(() => _purchaseStatus = 'draft'),
                      ),
                    ],
                  ),
                  if (_purchaseStatus != 'draft') ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Unpaid / Credit'),
                          selected: _paymentMode == 'unpaid',
                          onSelected: (_) =>
                              setState(() => _paymentMode = 'unpaid'),
                        ),
                        if (canPay)
                          ChoiceChip(
                            label: const Text('Paid in Full'),
                            selected: _paymentMode == 'full_paid',
                            onSelected: (_) =>
                                setState(() => _paymentMode = 'full_paid'),
                          ),
                        if (canPay)
                          ChoiceChip(
                            label: const Text('Partial'),
                            selected: _paymentMode == 'partial',
                            onSelected: (_) =>
                                setState(() => _paymentMode = 'partial'),
                          ),
                      ],
                    ),
                  ],
                  if (_purchaseStatus != 'draft' &&
                      (_paymentMode == 'full_paid' ||
                          _paymentMode == 'partial')) ...[
                    const SizedBox(height: 12),
                    if (_paymentMode == 'partial') ...[
                      TextField(
                        controller: _paidAmountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Amount Paid ($currency) *',
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    DropdownButtonFormField<String>(
                      initialValue: _paymentMethod,
                      decoration: const InputDecoration(
                        labelText: 'Payment Method',
                      ),
                      items: const [
                        DropdownMenuItem(value: 'cash', child: Text('Cash')),
                        DropdownMenuItem(
                          value: 'bank_transfer',
                          child: Text('Bank Transfer'),
                        ),
                        DropdownMenuItem(
                          value: 'mobile_money',
                          child: Text('Mobile Money'),
                        ),
                        DropdownMenuItem(value: 'other', child: Text('Other')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _paymentMethod = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _payRefCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Reference Number (Optional)',
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: _notesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Notes (Optional)',
                    ),
                    maxLines: 2,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _isSubmitting ? null : _submit,
            icon: _isSubmitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check_rounded),
            label: const Text('Save Purchase'),
          ),
        ],
      ),
    );
  }
}

class _LineRow extends StatelessWidget {
  const _LineRow(this.label, this.value, {this.bold = false});

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = bold
        ? const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)
        : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
          Text(value, style: style),
        ],
      ),
    );
  }
}

class _PickedSupplier {
  const _PickedSupplier(this.supplier);

  final SupplierModel? supplier;
}

class _SupplierPickerSheet extends ConsumerStatefulWidget {
  const _SupplierPickerSheet({required this.businessId});

  final String businessId;

  @override
  ConsumerState<_SupplierPickerSheet> createState() =>
      _SupplierPickerSheetState();
}

class _SupplierPickerSheetState extends ConsumerState<_SupplierPickerSheet> {
  String _search = '';
  List<SupplierModel> _suppliers = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await ref.read(supplierRepositoryProvider).listSuppliers(
            widget.businessId,
            search: _search,
            limit: 50,
          );
      if (mounted) {
        setState(() {
          _suppliers = page.items;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
        ),
        child: SizedBox(
          height: 440,
          child: Column(
            children: [
              TextField(
                decoration: const InputDecoration(
                  hintText: 'Search supplier...',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
                onChanged: (v) {
                  _search = v;
                  _load();
                },
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.person_outline_rounded),
                title: const Text(
                  'Guest (One-time Supplier)',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text('Use default unregistered supplier'),
                onTap: () => Navigator.pop(context, const _PickedSupplier(null)),
              ),
              const Divider(height: 1),
              const SizedBox(height: 8),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? Center(child: Text(_error!))
                        : _suppliers.isEmpty
                            ? const Center(child: Text('No suppliers found'))
                            : ListView.builder(
                                itemCount: _suppliers.length,
                                itemBuilder: (_, i) {
                                  final s = _suppliers[i];
                                  return ListTile(
                                    title: Text(s.name),
                                    subtitle:
                                        Text(s.phone ?? s.contactPerson ?? ''),
                                    onTap: () => Navigator.pop(
                                      context,
                                      _PickedSupplier(s),
                                    ),
                                  );
                                },
                              ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PurchaseProductPickerSheet extends ConsumerStatefulWidget {
  const _PurchaseProductPickerSheet({required this.businessId});

  final String businessId;

  @override
  ConsumerState<_PurchaseProductPickerSheet> createState() =>
      _PurchaseProductPickerSheetState();
}

class _PurchaseProductPickerSheetState
    extends ConsumerState<_PurchaseProductPickerSheet> {
  String _search = '';
  List<ProductModel> _products = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await ref.read(productRepositoryProvider).listProducts(
            widget.businessId,
            search: _search,
            limit: 50,
          );
      if (mounted) {
        setState(() {
          _products = page.items;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
        ),
        child: SizedBox(
          height: 440,
          child: Column(
            children: [
              TextField(
                decoration: const InputDecoration(
                  hintText: 'Search product name or SKU...',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
                onChanged: (v) {
                  _search = v;
                  _load();
                },
              ),
              const SizedBox(height: 12),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? Center(child: Text(_error!))
                        : _products.isEmpty
                            ? const Center(child: Text('No products found'))
                            : ListView.builder(
                                itemCount: _products.length,
                                itemBuilder: (_, i) {
                                  final p = _products[i];
                                  return ListTile(
                                    title: Text(p.name),
                                    subtitle: Text(
                                      'SKU: ${p.sku} • Stock: ${Formatters.quantity(p.currentStock, p.unit)}',
                                    ),
                                    trailing: Text(
                                      Formatters.money(p.purchaseCost),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    onTap: () => Navigator.pop(context, p),
                                  );
                                },
                              ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
