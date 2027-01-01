import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Secure local storage for sensitive session tokens and user preferences.
class SecureStorageService {
  SecureStorageService([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _keyAccessToken = 'bizledger_access_token';
  static const _keyActiveBusinessId = 'bizledger_active_business_id';
  static const _keyThemeMode = 'bizledger_theme_mode';
  static const _keyLanguageCode = 'bizledger_language_code';
  static const _keyEthiopianCalendar = 'bizledger_ethiopian_calendar';

  Future<void> saveAccessToken(String? token) async {
    if (token == null || token.isEmpty) {
      await _storage.delete(key: _keyAccessToken);
    } else {
      await _storage.write(key: _keyAccessToken, value: token);
    }
  }

  Future<String?> readAccessToken() => _storage.read(key: _keyAccessToken);

  Future<void> saveActiveBusinessId(String? businessId) async {
    if (businessId == null || businessId.isEmpty) {
      await _storage.delete(key: _keyActiveBusinessId);
    } else {
      await _storage.write(key: _keyActiveBusinessId, value: businessId);
    }
  }

  Future<String?> readActiveBusinessId() =>
      _storage.read(key: _keyActiveBusinessId);

  Future<void> saveThemeMode(ThemeMode mode) async {
    await _storage.write(key: _keyThemeMode, value: mode.name);
  }

  Future<ThemeMode> readThemeMode() async {
    final raw = await _storage.read(key: _keyThemeMode);
    return switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> saveLanguageCode(String code) async {
    await _storage.write(key: _keyLanguageCode, value: code);
  }

  Future<String?> readLanguageCode() => _storage.read(key: _keyLanguageCode);

  Future<void> saveEthiopianCalendar(bool enabled) async {
    await _storage.write(
      key: _keyEthiopianCalendar,
      value: enabled ? 'true' : 'false',
    );
  }

  Future<bool> readEthiopianCalendar() async {
    final raw = await _storage.read(key: _keyEthiopianCalendar);
    return raw == 'true';
  }

  Future<void> clearAuthSession() async {
    await _storage.delete(key: _keyAccessToken);
    await _storage.delete(key: _keyActiveBusinessId);
  }
}

final secureStorageProvider = Provider<SecureStorageService>(
  (ref) => SecureStorageService(),
);
