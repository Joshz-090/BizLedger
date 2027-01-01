import 'package:decimal/decimal.dart';
import 'package:intl/intl.dart';

import 'package:bizledger/core/utils/ethiopian_calendar.dart';

/// Deterministic formatting for monetary amounts, quantities, and timestamps.
class Formatters {
  static bool useEthiopianCalendar = false;
  static bool useAmharicCalendar = false;

  static final DateFormat _dateTimeFmt = DateFormat('MMM d, y • HH:mm');
  static final DateFormat _dateFmt = DateFormat('MMM d, y');
  static final DateFormat _timeOnlyFmt = DateFormat('HH:mm');
  static final NumberFormat _decimalTwoFmt = NumberFormat('#,##0.00');

  /// Format an exact Decimal monetary value without floating-point arithmetic.
  static String money(Decimal amount, {String currency = 'ETB'}) {
    final scaled = amount.toStringAsFixed(2);
    final parts = scaled.split('.');
    final intVal = int.tryParse(parts[0]);
    if (intVal == null) {
      return '$currency $scaled';
    }
    final formattedInt = NumberFormat('#,##0').format(intVal);
    return '$currency $formattedInt.${parts[1]}';
  }

  static String moneyDoubleSafe(String raw, {String currency = 'ETB'}) {
    final parsed = Decimal.tryParse(raw) ?? Decimal.zero;
    return money(parsed, currency: currency);
  }

  static String decimalPlain(Decimal value, {int maxDecimals = 3}) {
    final fixed = value.toStringAsFixed(maxDecimals);
    if (!fixed.contains('.')) return fixed;
    return fixed.replaceFirst(RegExp(r'\.?0+$'), '');
  }

  static String quantity(Decimal value, String unit) {
    final label = unitLabel(unit);
    return label.isEmpty
        ? decimalPlain(value)
        : '${decimalPlain(value)} $label';
  }

  static String unitLabel(String unit) {
    return switch (unit) {
      'piece' => 'pcs',
      'kg' => 'kg',
      'g' => 'g',
      'l' => 'L',
      'ml' => 'mL',
      'box' => 'box',
      'packet' => 'pkt',
      'carton' => 'ctn',
      'number' => 'no.',
      'unitless' => '',
      _ => unit,
    };
  }

  static String unitDisplayName(String unit) {
    return switch (unit) {
      'piece' => 'Piece',
      'kg' => 'Kilogram (kg)',
      'g' => 'Gram (g)',
      'l' => 'Liter (L)',
      'ml' => 'Milliliter (mL)',
      'box' => 'Box',
      'packet' => 'Packet',
      'carton' => 'Carton',
      'number' => 'Number only',
      'unitless' => 'Unitless',
      _ => unit,
    };
  }

  static String dateTime(DateTime dt) {
    if (useEthiopianCalendar) {
      final ec = EthiopianDate.fromGregorian(dt);
      return '${ec.format(amharic: useAmharicCalendar)} • ${_timeOnlyFmt.format(dt.toLocal())}';
    }
    return _dateTimeFmt.format(dt.toLocal());
  }

  static String dateOnly(DateTime dt) {
    if (useEthiopianCalendar) {
      return EthiopianDate.fromGregorian(dt).format(amharic: useAmharicCalendar);
    }
    return _dateFmt.format(dt.toLocal());
  }

  static String dateDual(DateTime dt, {bool amharic = false}) {
    final g = _dateFmt.format(dt.toLocal());
    final ec = EthiopianDate.fromGregorian(dt).format(amharic: amharic);
    return '$g ($ec)';
  }

  static String formatTwoDecimals(Decimal value) {
    final parsed = double.tryParse(value.toStringAsFixed(2));
    if (parsed == null) return value.toStringAsFixed(2);
    return _decimalTwoFmt.format(parsed);
  }
}
