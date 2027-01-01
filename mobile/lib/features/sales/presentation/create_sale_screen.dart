import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/barcode_scanner_sheet.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';
import 'package:bizledger/features/businesses/presentation/business_controller.dart';
import 'package:bizledger/features/customers/data/customer_repository.dart';
import 'package:bizledger/features/customers/domain/customer_model.dart';
import 'package:bizledger/features/products/data/product_repository.dart';
import 'package:bizledger/features/products/domain/product_model.dart';
import 'package:bizledger/features/sales/domain/sale_model.dart';
import 'package:bizledger/features/sales/presentation/sale_controller.dart';

class _CartLine {
  _CartLine({
    required this.product,
    required this.quantity,
    required this.unitPrice,
    required this.discount,
  });

  final ProductModel product;
  Decimal quantity;
  Decimal unitPrice;
  Decimal discount;

  Decimal get lineSubtotal => quantity * unitPrice;
  Decimal get lineTotal =>
      (lineSubtotal - discount) < Decimal.zero ? Decimal.zero : lineSubtotal - discount;
}

class CreateSaleScreen extends ConsumerStatefulWidget {
  const CreateSaleScreen({super.key});

  @override
  ConsumerState<CreateSaleScreen> createState() => _CreateSaleScreenState();
}

class _CreateSaleScreenState extends ConsumerState<CreateSaleScreen> {
  final _discountCtrl = TextEditingController(text: '0');
  final _taxRateCtrl = TextEditingController(text: '0');
  final _paidAmountCtrl = TextEditingController();
  final _payRefCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  final String _saleIdempotencyKey = const Uuid().v4();
  final String _payIdempotencyKey = const Uuid().v4();

  CustomerModel? _selectedCustomer;
  final List<_CartLine> _lines = [];
  String _saleMode = 'full_paid'; // full_paid, partial, credit, draft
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

  Future<void> _pickCustomer() async {
    final biz = ref.read(activeBusinessProvider);
    if (biz == null) return;
    final selected = await showModalBottomSheet<_PickedCustomer>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CustomerPickerSheet(businessId: biz.id),
    );
    if (selected != null) {
      setState(() => _selectedCustomer = selected.customer);
    }
  }

  Future<void> _pickProduct() async {
    final biz = ref.read(activeBusinessProvider);
    if (biz == null) return;
    final product = await showModalBottomSheet<ProductModel>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ProductPickerSheet(businessId: biz.id),
    );
    if (product == null) return;

    _addProductToCart(product);
  }

  void _addProductToCart(ProductModel product) {
    setState(() {
      final idx = _lines.indexWhere((e) => e.product.id == product.id);
      if (idx >= 0) {
        _lines[idx].quantity += Decimal.one;
      } else {
        _lines.add(
          _CartLine(
            product: product,
            quantity: Decimal.one,
            unitPrice: product.sellingPrice,
            discount: Decimal.zero,
          ),
        );
      }
    });
  }

  Future<void> _scanProductBarcode() async {
    final biz = ref.read(activeBusinessProvider);
    if (biz == null) return;
    final code = await showBarcodeScannerSheet(
      context,
      title: 'Scan Product to Add',
    );
    if (code == null || !mounted) return;
    try {
      final page = await ref.read(productRepositoryProvider).listProducts(
            biz.id,
            search: code,
            limit: 20,
          );
      final normalized = code.trim().toLowerCase();
      ProductModel? match;
      for (final p in page.items) {
        if ((p.barcode?.trim().toLowerCase() == normalized) ||
            p.sku.trim().toLowerCase() == normalized) {
          match = p;
          break;
        }
      }
      match ??= page.items.length == 1 ? page.items.first : null;
      if (match != null) {
        _addProductToCart(match);
        if (mounted) {
          showAppSnackBar(context, 'Added ${match.name} to cart');
        }
      } else if (mounted) {
        showAppSnackBar(
          context,
          'No product matched barcode "$code"',
          isError: true,
        );
      }
    } catch (e) {
      if (mounted) showAppSnackBar(context, e.toString(), isError: true);
    }
  }

  Future<void> _editCartLine(_CartLine line) async {
    final qtyCtrl = TextEditingController(
      text: Formatters.decimalPlain(line.quantity),
    );
    final priceCtrl = TextEditingController(
      text: line.unitPrice.toStringAsFixed(2),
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
              controller: priceCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Unit Price'),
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
      final p = Decimal.tryParse(priceCtrl.text.trim()) ?? line.unitPrice;
      final d = Decimal.tryParse(discCtrl.text.trim()) ?? Decimal.zero;
      if (q > Decimal.zero && p >= Decimal.zero && d >= Decimal.zero) {
        setState(() {
          line.quantity = q;
          line.unitPrice = p;
          line.discount = d;
        });
      }
    }
    qtyCtrl.dispose();
    priceCtrl.dispose();
    discCtrl.dispose();
  }

  Future<void> _submit() async {
    if (_lines.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add at least one product to the sale')),
      );
      return;
    }

    SalePaymentInput? initialPayment;
    final status = _saleMode == 'draft' ? 'draft' : 'completed';

    if (_saleMode == 'full_paid' && _grandTotal > Decimal.zero) {
      initialPayment = SalePaymentInput(
        amount: _grandTotal,
        paymentMethod: _paymentMethod,
        referenceNumber: _payRefCtrl.text,
        idempotencyKey: _payIdempotencyKey,
      );
    } else if (_saleMode == 'partial') {
      final paid = Decimal.tryParse(_paidAmountCtrl.text.trim()) ?? Decimal.zero;
      if (paid <= Decimal.zero || paid > _grandTotal) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Partial payment must be greater than 0 and not exceed grand total',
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

    final creditLimit = _selectedCustomer?.creditLimit;
    if (status == 'completed' && creditLimit != null) {
      final paidNow = initialPayment?.amount ?? Decimal.zero;
      final newUnpaid = _grandTotal - paidNow;
      if (newUnpaid > Decimal.zero) {
        final projected = _selectedCustomer!.outstandingBalance + newUnpaid;
        if (projected > creditLimit) {
          final proceed = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Credit Limit Exceeded'),
              content: Text(
                '${_selectedCustomer!.name} has a credit limit of '
                '${Formatters.money(creditLimit, currency: ref.read(activeBusinessProvider)?.defaultCurrency ?? 'ETB')}. '
                'This sale brings their balance to '
                '${Formatters.money(projected, currency: ref.read(activeBusinessProvider)?.defaultCurrency ?? 'ETB')}.\n\n'
                'Do you want to proceed anyway?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Proceed Anyway'),
                ),
              ],
            ),
          );
          if (proceed != true) return;
        }
      }
    }

    setState(() => _isSubmitting = true);
    try {
      final created = await ref.read(salesProvider.notifier).createSale(
            SaleCreateInput(
              customerId: _selectedCustomer?.id,
              status: status,
              discountAmount: _orderDiscount,
              taxRate: _taxRate,
              notes: _notesCtrl.text,
              idempotencyKey: _saleIdempotencyKey,
              items: _lines
                  .map(
                    (l) => SaleItemInput(
                      productId: l.product.id,
                      quantity: l.quantity,
                      unitPrice: l.unitPrice,
                      discountAmount: l.discount,
                    ),
                  )
                  .toList(growable: false),
              initialPayment: initialPayment,
            ),
          );
      if (!mounted) return;
      showAppSnackBar(context, 'Sale ${created.invoiceNumber} saved');
      context.pushReplacement('/sales/${created.id}');
    } catch (exc) {
      if (!mounted) return;
      showAppSnackBar(context, exc.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeBiz = ref.watch(activeBusinessProvider);
    final currency = activeBiz?.defaultCurrency ?? 'ETB';
    final canPay = activeBiz?.hasPermission('sale:payment') ?? false;

    return Scaffold(
      appBar: AppBar(title: const Text('New Sale')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.person_outline_rounded),
              title: Text(
                _selectedCustomer?.name ?? 'Guest (Walk-in Customer)',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                _selectedCustomer?.phone ??
                    'Default one-time guest • Tap to select a registered customer',
              ),
              trailing: _selectedCustomer != null
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded),
                      tooltip: 'Switch back to Guest',
                      onPressed: () => setState(() => _selectedCustomer = null),
                    )
                  : const Icon(Icons.chevron_right_rounded),
              onTap: _pickCustomer,
            ),
          ),
          if (_selectedCustomer?.creditLimit != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Card(
                color: (_selectedCustomer!.outstandingBalance + _grandTotal >
                        _selectedCustomer!.creditLimit!)
                    ? AppTheme.warningAmber.withValues(alpha: 0.14)
                    : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.credit_score_outlined, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Credit Limit: ${Formatters.money(_selectedCustomer!.creditLimit!, currency: currency)} • Current Balance: ${Formatters.money(_selectedCustomer!.outstandingBalance, currency: currency)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Items (${_lines.length})',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton.filledTonal(
                tooltip: 'Scan Barcode',
                onPressed: _scanProductBarcode,
                icon: const Icon(Icons.qr_code_scanner_rounded),
              ),
              const SizedBox(width: 8),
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
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Icon(
                      Icons.shopping_cart_outlined,
                      size: 32,
                      color: Theme.of(context).colorScheme.outline,
                    ),
                    const SizedBox(height: 8),
                    const Text('Cart is empty. Add products to build this sale.'),
                  ],
                ),
              ),
            )
          else
            ..._lines.asMap().entries.map((entry) {
              final idx = entry.key;
              final line = entry.value;
              final overStock = line.quantity > line.product.currentStock &&
                  !(activeBiz?.allowNegativeStock ?? false);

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
                            tooltip: 'Edit price / discount',
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            onPressed: () => _editCartLine(line),
                          ),
                          IconButton(
                            tooltip: 'Remove item',
                            icon: const Icon(Icons.delete_outline_rounded,
                                size: 18),
                            onPressed: () =>
                                setState(() => _lines.removeAt(idx)),
                          ),
                        ],
                      ),
                      Text(
                        'Stock: ${Formatters.quantity(line.product.currentStock, line.product.unit)} • Unit price: ${Formatters.money(line.unitPrice, currency: currency)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (overStock)
                        const Padding(
                          padding: EdgeInsets.only(top: 4),
                          child: Text(
                            'Requested quantity exceeds available stock',
                            style: TextStyle(
                              color: AppTheme.errorRed,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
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
                    'Totals & Tax',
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
                  _SummaryLine(
                    label: 'Subtotal',
                    value: Formatters.money(_subtotal, currency: currency),
                  ),
                  _SummaryLine(
                    label: 'Total Discount',
                    value: Formatters.money(
                      _lineDiscounts + _orderDiscount,
                      currency: currency,
                    ),
                  ),
                  _SummaryLine(
                    label: 'Tax',
                    value: Formatters.money(_taxAmount, currency: currency),
                  ),
                  const Divider(),
                  _SummaryLine(
                    label: 'Grand Total',
                    value: Formatters.money(_grandTotal, currency: currency),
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
                    'Payment & Status',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (canPay)
                        ChoiceChip(
                          label: const Text('Paid in Full'),
                          selected: _saleMode == 'full_paid',
                          onSelected: (_) =>
                              setState(() => _saleMode = 'full_paid'),
                        ),
                      if (canPay)
                        ChoiceChip(
                          label: const Text('Partial Payment'),
                          selected: _saleMode == 'partial',
                          onSelected: (_) =>
                              setState(() => _saleMode = 'partial'),
                        ),
                      ChoiceChip(
                        label: const Text('Credit (Unpaid)'),
                        selected: _saleMode == 'credit',
                        onSelected: (_) =>
                            setState(() => _saleMode = 'credit'),
                      ),
                      ChoiceChip(
                        label: const Text('Save Draft'),
                        selected: _saleMode == 'draft',
                        onSelected: (_) => setState(() => _saleMode = 'draft'),
                      ),
                    ],
                  ),
                  if (_saleMode == 'full_paid' || _saleMode == 'partial') ...[
                    const SizedBox(height: 12),
                    if (_saleMode == 'partial') ...[
                      TextField(
                        controller: _paidAmountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Amount Paid Now ($currency) *',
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
                          value: 'mobile_money',
                          child: Text('Mobile Money (Telebirr / CBE Birr)'),
                        ),
                        DropdownMenuItem(
                          value: 'bank_transfer',
                          child: Text('Bank Transfer'),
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
                        labelText: 'Receipt / Reference Number (Optional)',
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: _notesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Sale Notes (Optional)',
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
                : const Icon(Icons.check_circle_outline_rounded),
            label: Text(
              _saleMode == 'draft' ? 'Save Draft Sale' : 'Complete Sale',
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine({
    required this.label,
    required this.value,
    this.bold = false,
  });

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = bold
        ? Theme.of(context)
            .textTheme
            .titleMedium
            ?.copyWith(fontWeight: FontWeight.w800)
        : Theme.of(context).textTheme.bodyMedium;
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

class _ProductPickerSheet extends ConsumerStatefulWidget {
  const _ProductPickerSheet({required this.businessId});

  final String businessId;

  @override
  ConsumerState<_ProductPickerSheet> createState() =>
      _ProductPickerSheetState();
}

class _ProductPickerSheetState extends ConsumerState<_ProductPickerSheet> {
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
          height: 460,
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
                                      Formatters.money(p.sellingPrice),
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

class _PickedCustomer {
  const _PickedCustomer(this.customer);

  final CustomerModel? customer;
}

class _CustomerPickerSheet extends ConsumerStatefulWidget {
  const _CustomerPickerSheet({required this.businessId});

  final String businessId;

  @override
  ConsumerState<_CustomerPickerSheet> createState() =>
      _CustomerPickerSheetState();
}

class _CustomerPickerSheetState extends ConsumerState<_CustomerPickerSheet> {
  String _search = '';
  List<CustomerModel> _customers = const [];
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
      final page = await ref.read(customerRepositoryProvider).listCustomers(
            widget.businessId,
            search: _search,
            limit: 50,
          );
      if (mounted) {
        setState(() {
          _customers = page.items;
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
                  hintText: 'Search customer by name or phone...',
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
                  'Guest (Walk-in Customer)',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text('Use default one-time guest customer'),
                onTap: () => Navigator.pop(context, const _PickedCustomer(null)),
              ),
              const Divider(height: 1),
              const SizedBox(height: 8),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? Center(child: Text(_error!))
                        : _customers.isEmpty
                            ? const Center(child: Text('No customers found'))
                            : ListView.builder(
                                itemCount: _customers.length,
                                itemBuilder: (_, i) {
                                  final c = _customers[i];
                                  return ListTile(
                                    title: Text(c.name),
                                    subtitle: Text(c.phone ?? c.customerType),
                                    onTap: () => Navigator.pop(
                                      context,
                                      _PickedCustomer(c),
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
