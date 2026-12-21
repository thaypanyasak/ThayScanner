import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/services/image_filter_service.dart';
import '../../documents/domain/document_models.dart';
import '../../pdf_export/domain/pdf_export_options.dart';
import '../data/settings_repository.dart';
import '../domain/app_settings.dart';

/// Overridden in `main.dart` with the initialized SharedPreferences instance.
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPreferencesProvider must be overridden.');
});

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return SettingsRepository(ref.watch(sharedPreferencesProvider));
});

final settingsControllerProvider =
    NotifierProvider<SettingsController, AppSettings>(SettingsController.new);

class SettingsController extends Notifier<AppSettings> {
  @override
  AppSettings build() => ref.watch(settingsRepositoryProvider).load();

  Future<void> setPaperSize(PdfPaperSize value) async {
    state = state.copyWith(defaultPaperSize: value);
    await ref.read(settingsRepositoryProvider).save(state);
  }

  Future<void> setCompression(PdfCompressionPreset value) async {
    state = state.copyWith(defaultCompression: value);
    await ref.read(settingsRepositoryProvider).save(state);
  }

  Future<void> setDefaultFilter(DocumentFilterType value) async {
    state = state.copyWith(defaultFilter: value);
    await ref.read(settingsRepositoryProvider).save(state);
  }

  Future<void> setThemeMode(ThemeMode value) async {
    state = state.copyWith(themeMode: value);
    await ref.read(settingsRepositoryProvider).save(state);
  }

  Future<void> setSortOrder(DocumentSortOrder value) async {
    state = state.copyWith(sortOrder: value);
    await ref.read(settingsRepositoryProvider).save(state);
  }

  Future<void> setAppLockEnabled(bool value) async {
    state = state.copyWith(appLockEnabled: value);
    await ref.read(settingsRepositoryProvider).save(state);
  }

  Future<void> setTitlePattern(TitlePatternPreset value) async {
    state = state.copyWith(titlePattern: value);
    await ref.read(settingsRepositoryProvider).save(state);
  }
}
