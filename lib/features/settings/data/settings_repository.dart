import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/services/image_filter_service.dart';
import '../../pdf_export/domain/pdf_export_options.dart';
import '../domain/app_settings.dart';

class SettingsRepository {
  SettingsRepository(this._prefs);

  final SharedPreferences _prefs;

  static const _kPaperSize = 'settings.default_paper_size';
  static const _kCompression = 'settings.default_compression';
  static const _kFilter = 'settings.default_filter';
  static const _kThemeMode = 'settings.theme_mode';

  AppSettings load() {
    final paperName = _prefs.getString(_kPaperSize);
    final compressionName = _prefs.getString(_kCompression);
    final filterName = _prefs.getString(_kFilter);
    final themeName = _prefs.getString(_kThemeMode);

    return AppSettings(
      defaultPaperSize: PdfPaperSize.fromName(paperName),
      defaultCompression: PdfCompressionPreset.fromName(compressionName),
      defaultFilter: DocumentFilterType.fromName(filterName),
      themeMode: _parseThemeMode(themeName),
    );
  }

  Future<void> save(AppSettings settings) async {
    await _prefs.setString(_kPaperSize, settings.defaultPaperSize.name);
    await _prefs.setString(_kCompression, settings.defaultCompression.name);
    await _prefs.setString(_kFilter, settings.defaultFilter.name);
    await _prefs.setString(_kThemeMode, settings.themeMode.name);
  }

  ThemeMode _parseThemeMode(String? name) {
    for (final mode in ThemeMode.values) {
      if (mode.name == name) return mode;
    }
    return ThemeMode.system;
  }
}
