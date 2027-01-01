import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/core/l10n/app_strings.dart';
import 'package:bizledger/core/storage/secure_storage_service.dart';
import 'package:bizledger/core/utils/formatters.dart';

/// Persists the user's preferred app language (`en` or `am`).
class LocaleController extends Notifier<AppLanguage> {
  bool _loaded = false;

  @override
  AppLanguage build() {
    if (!_loaded) {
      _loaded = true;
      Future.microtask(_load);
    }
    return AppLanguage.en;
  }

  Future<void> _load() async {
    final code = await ref.read(secureStorageProvider).readLanguageCode();
    if (code == 'am') {
      Formatters.useAmharicCalendar = true;
      state = AppLanguage.am;
    } else if (code == 'en') {
      Formatters.useAmharicCalendar = false;
      state = AppLanguage.en;
    }
  }

  Future<void> setLanguage(AppLanguage lang) async {
    Formatters.useAmharicCalendar = lang == AppLanguage.am;
    state = lang;
    await ref.read(secureStorageProvider).saveLanguageCode(lang.name);
  }

  Future<void> toggleLanguage() async {
    final next = state == AppLanguage.en ? AppLanguage.am : AppLanguage.en;
    await setLanguage(next);
  }
}

final localeControllerProvider =
    NotifierProvider<LocaleController, AppLanguage>(LocaleController.new);

class EthiopianCalendarController extends Notifier<bool> {
  bool _loaded = false;

  @override
  bool build() {
    if (!_loaded) {
      _loaded = true;
      Future.microtask(_load);
    }
    return false;
  }

  Future<void> _load() async {
    final enabled =
        await ref.read(secureStorageProvider).readEthiopianCalendar();
    Formatters.useEthiopianCalendar = enabled;
    state = enabled;
  }

  Future<void> setEnabled(bool enabled) async {
    Formatters.useEthiopianCalendar = enabled;
    state = enabled;
    await ref.read(secureStorageProvider).saveEthiopianCalendar(enabled);
  }

  Future<void> toggle() async => setEnabled(!state);
}

final ethiopianCalendarProvider =
    NotifierProvider<EthiopianCalendarController, bool>(
  EthiopianCalendarController.new,
);

final appStringsProvider = Provider<AppStrings>(
  (ref) => AppStrings(ref.watch(localeControllerProvider)),
);

/// Compact pill button for switching between English and አማርኛ on auth screens.
class LanguageToggleChip extends ConsumerWidget {
  const LanguageToggleChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(localeControllerProvider);
    final theme = Theme.of(context);
    return ActionChip(
      avatar: Icon(
        Icons.translate_rounded,
        size: 16,
        color: theme.colorScheme.primary,
      ),
      label: Text(
        lang == AppLanguage.en ? 'አማርኛ' : 'English',
        style: theme.textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      onPressed: () =>
          ref.read(localeControllerProvider.notifier).toggleLanguage(),
    );
  }
}
