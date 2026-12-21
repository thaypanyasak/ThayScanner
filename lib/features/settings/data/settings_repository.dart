import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/services/image_filter_service.dart';
import '../../documents/domain/document_models.dart';
import '../../pdf_export/domain/pdf_export_options.dart';
import '../domain/app_settings.dart';

class SettingsRepository {
  SettingsRepository(this._prefs);

  final SharedPreferences _prefs;

  static const _kPaperSize = 'settings.default_paper_size';
  static const _kCompression = 'settings.default_compression';
  static const _kFilter = 'settings.default_filter';
  static const _kThemeMode = 'settings.theme_mode';
  static const _kSortOrder = 'settings.sort_order';
  static const _kAppLock = 'settings.app_lock_enabled';
  static const _kTitlePattern = 'settings.title_pattern';

  AppSettings load() {
    return AppSettings(
      defaultPaperSize: PdfPaperSize.fromName(_prefs.getString(_kPaperSize)),
      defaultCompression:
          PdfCompressionPreset.fromName(_prefs.getString(_kCompression)),
      defaultFilter: DocumentFilterType.fromName(_prefs.getString(_kFilter)),
      themeMode: _parseThemeMode(_prefs.getString(_kThemeMode)),
      sortOrder: DocumentSortOrder.fromName(_prefs.getString(_kSortOrder)),
      appLockEnabled: _prefs.getBool(_kAppLock) ?? false,
      titlePattern:
          TitlePatternPreset.fromName(_prefs.getString(_kTitlePattern)),
    );
  }

  Future<void> save(AppSettings settings) async {
    await _prefs.setString(_kPaperSize, settings.defaultPaperSize.name);
    await _prefs.setString(_kCompression, settings.defaultCompression.name);
    await _prefs.setString(_kFilter, settings.defaultFilter.name);
    await _prefs.setString(_kThemeMode, settings.themeMode.name);
    await _prefs.setString(_kSortOrder, settings.sortOrder.name);
    await _prefs.setBool(_kAppLock, settings.appLockEnabled);
    await _prefs.setString(_kTitlePattern, settings.titlePattern.name);
  }

  ThemeMode _parseThemeMode(String? name) {
    for (final mode in ThemeMode.values) {
      if (mode.name == name) return mode;
    }
    return ThemeMode.system;
  }
}
