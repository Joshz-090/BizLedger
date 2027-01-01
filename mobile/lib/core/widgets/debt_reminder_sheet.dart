import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:bizledger/core/utils/formatters.dart';
import 'package:bizledger/core/widgets/biz_widgets.dart';

/// Opens a one-tap payment reminder sheet (WhatsApp, SMS, or Copy) in English or Amharic.
Future<void> showDebtReminderSheet(
  BuildContext context, {
  required String customerName,
  required Decimal amountOwed,
  required String currency,
  required String businessName,
  String? customerPhone,
  String? businessPhone,
  String? invoiceNumber,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _DebtReminderSheet(
      customerName: customerName,
      amountOwed: amountOwed,
      currency: currency,
      businessName: businessName,
      customerPhone: customerPhone,
      businessPhone: businessPhone,
      invoiceNumber: invoiceNumber,
    ),
  );
}

class _DebtReminderSheet extends StatefulWidget {
  const _DebtReminderSheet({
    required this.customerName,
    required this.amountOwed,
    required this.currency,
    required this.businessName,
    this.customerPhone,
    this.businessPhone,
    this.invoiceNumber,
  });

  final String customerName;
  final Decimal amountOwed;
  final String currency;
  final String businessName;
  final String? customerPhone;
  final String? businessPhone;
  final String? invoiceNumber;

  @override
  State<_DebtReminderSheet> createState() => _DebtReminderSheetState();
}

class _DebtReminderSheetState extends State<_DebtReminderSheet> {
  bool _amharic = false;
  late final TextEditingController _msgCtrl;

  @override
  void initState() {
    super.initState();
    _msgCtrl = TextEditingController(text: _buildMessage(false));
  }

  @override
  void dispose() {
    _msgCtrl.dispose();
    super.dispose();
  }

  String _buildMessage(bool amharic) {
    final amtStr = Formatters.money(
      widget.amountOwed,
      currency: widget.currency,
    );
    final inv = widget.invoiceNumber;
    final contact = widget.businessPhone?.trim();
    if (amharic) {
      final refPart = inv != null ? ' (ደረሰኝ $inv)' : '';
      final contactPart =
          contact != null && contact.isNotEmpty ? '\nስልክ/ቴሌብር፡ $contact' : '';
      return 'ሰላም ${widget.customerName}፣\n'
          'ከ ${widget.businessName} ያለብዎት ቀሪ ክፍያ $amtStr$refPart ነው።\n'
          'እባክዎ ሲመችዎት ክፍያውን እንዲፈጽሙልን በአክብሮት እናሳስባለን።$contactPart\n'
          'እናመሰግናለን!';
    }
    final refPart = inv != null ? ' for invoice $inv' : '';
    final contactPart = contact != null && contact.isNotEmpty
        ? '\nContact / Telebirr: $contact'
        : '';
    return 'Hello ${widget.customerName},\n'
        'This is a friendly reminder from ${widget.businessName} regarding your outstanding balance of $amtStr$refPart.\n'
        'Please settle at your earliest convenience.$contactPart\n'
        'Thank you!';
  }

  String _normalizeWhatsAppPhone(String raw) {
    var digits = raw.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.startsWith('+')) digits = digits.substring(1);
    if (digits.startsWith('09') && digits.length == 10) {
      digits = '251${digits.substring(1)}';
    } else if (digits.startsWith('07') && digits.length == 10) {
      digits = '251${digits.substring(1)}';
    }
    return digits;
  }

  Future<void> _sendWhatsApp() async {
    final message = Uri.encodeComponent(_msgCtrl.text.trim());
    final rawPhone = widget.customerPhone?.trim() ?? '';
    final digits = rawPhone.isNotEmpty ? _normalizeWhatsAppPhone(rawPhone) : '';
    final uri = digits.isNotEmpty
        ? Uri.parse('https://wa.me/$digits?text=$message')
        : Uri.parse('https://wa.me/?text=$message');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        showAppSnackBar(
          context,
          'Could not open WhatsApp. You can copy the message below.',
          isError: true,
        );
      }
    }
  }

  Future<void> _sendSms() async {
    final phone = widget.customerPhone?.trim() ?? '';
    final body = Uri.encodeComponent(_msgCtrl.text.trim());
    final uri = Uri.parse('sms:$phone?body=$body');
    if (!await launchUrl(uri)) {
      if (mounted) {
        showAppSnackBar(
          context,
          'Could not open SMS app. You can copy the message below.',
          isError: true,
        );
      }
    }
  }

  Future<void> _copyMessage() async {
    await Clipboard.setData(ClipboardData(text: _msgCtrl.text.trim()));
    if (mounted) {
      showAppSnackBar(context, 'Reminder message copied');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 18,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Send Payment Reminder',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('EN')),
                  ButtonSegment(value: true, label: Text('አማ')),
                ],
                selected: {_amharic},
                onSelectionChanged: (sel) {
                  setState(() {
                    _amharic = sel.first;
                    _msgCtrl.text = _buildMessage(_amharic);
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${widget.customerName} • ${Formatters.money(widget.amountOwed, currency: widget.currency)}',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _msgCtrl,
            maxLines: 5,
            decoration: const InputDecoration(
              labelText: 'Reminder Message',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _sendWhatsApp,
                  icon: const Icon(Icons.chat_rounded),
                  label: const Text('WhatsApp'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _sendSms,
                  icon: const Icon(Icons.sms_outlined),
                  label: const Text('SMS'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: _copyMessage,
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Copy Message'),
          ),
        ],
      ),
    );
  }
}
