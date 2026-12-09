import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/core/storage/secure_storage_service.dart';

class ThemeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    _restore();
    return ThemeMode.system;
  }

  Future<void> _restore() async {
    final saved = await ref.read(secureStorageProvider).readThemeMode();
    state = saved;
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    await ref.read(secureStorageProvider).saveThemeMode(mode);
  }
}

final themeControllerProvider = NotifierProvider<ThemeController, ThemeMode>(
  ThemeController.new,
);
