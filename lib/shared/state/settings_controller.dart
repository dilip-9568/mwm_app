import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/scanner/barcode_parser.dart';
import '../models/app_settings.dart';
import '../repositories/providers.dart';

class SettingsController extends Notifier<AppSettings> {
  @override
  AppSettings build() => ref.watch(settingsRepositoryProvider).load();

  Future<void> update(AppSettings next) async {
    state = next;
    await ref.read(settingsRepositoryProvider).save(next);
  }

  Future<void> setThemeMode(ThemeMode mode) => update(state.copyWith(themeMode: mode));

  Future<void> setLanguage(String code) => update(state.copyWith(languageCode: code));
}

final settingsProvider = NotifierProvider<SettingsController, AppSettings>(SettingsController.new);

/// Barcode parser configured with the user's prefix/suffix/FNC1 settings.
final barcodeParserProvider = Provider<BarcodeParser>((ref) {
  final s = ref.watch(settingsProvider);
  return BarcodeParser(
    prefix: s.barcodePrefix,
    suffix: s.barcodeSuffix,
    fnc1Replacement: s.fnc1Replacement,
    noContainerPrefixes: ref.watch(noContainerPrefixesProvider),
  );
});
