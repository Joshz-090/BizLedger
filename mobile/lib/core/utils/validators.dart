import 'package:decimal/decimal.dart';

import 'package:bizledger/core/l10n/app_strings.dart';

/// Reusable form field validators across BizLedger screens.
class Validators {
  static String? requiredText(
    String? value, {
    String label = 'This field',
    int minLength = 1,
    AppStrings? strings,
  }) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return strings?.fieldRequired(label) ?? '$label is required';
    }
    if (trimmed.length < minLength) {
      return strings?.fieldMinLength(label, minLength) ??
          '$label must be at least $minLength characters';
    }
    return null;
  }

  static String? email(String? value, {bool required = true, AppStrings? strings}) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return required ? (strings?.emailRequired ?? 'Email is required') : null;
    }
    final regex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    if (!regex.hasMatch(trimmed)) {
      return strings?.emailInvalid ?? 'Enter a valid email address';
    }
    return null;
  }

  static String? password(String? value, {AppStrings? strings}) {
    final raw = value ?? '';
    if (raw.isEmpty) {
      return strings?.passwordRequired ?? 'Password is required';
    }
    if (raw.length < 8) {
      return strings?.passwordMin8 ?? 'Password must be at least 8 characters';
    }
    return null;
  }

  static String? confirmPassword(
    String? value,
    String original, {
    AppStrings? strings,
  }) {
    if (value != original) {
      return strings?.passwordsDoNotMatch ?? 'Passwords do not match';
    }
    return null;
  }

  static String? nonNegativeDecimal(
    String? value, {
    String label = 'Value',
    bool required = true,
  }) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return required ? '$label is required' : null;
    }
    final parsed = Decimal.tryParse(trimmed);
    if (parsed == null) {
      return '$label must be a valid number';
    }
    if (parsed < Decimal.zero) {
      return '$label cannot be negative';
    }
    return null;
  }

  static String? positiveDecimal(String? value, {String label = 'Quantity'}) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return '$label is required';
    }
    final parsed = Decimal.tryParse(trimmed);
    if (parsed == null) {
      return '$label must be a valid number';
    }
    if (parsed <= Decimal.zero) {
      return '$label must be greater than zero';
    }
    return null;
  }
}
