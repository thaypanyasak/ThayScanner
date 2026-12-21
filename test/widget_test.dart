import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_scan/features/settings/data/settings_repository.dart';
import 'package:smart_scan/features/pdf_export/domain/pdf_export_options.dart';
import 'package:smart_scan/core/services/image_filter_service.dart';
import 'package:flutter/material.dart';

void main() {
  test('SettingsRepository persists and restores defaults', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final repo = SettingsRepository(prefs);

    final initial = repo.load();
    expect(initial.defaultPaperSize, PdfPaperSize.a4);
    expect(initial.defaultCompression, PdfCompressionPreset.balanced);
    expect(initial.defaultFilter, DocumentFilterType.original);
    expect(initial.themeMode, ThemeMode.system);

    await repo.save(
      initial.copyWith(
        defaultPaperSize: PdfPaperSize.letter,
        defaultCompression: PdfCompressionPreset.high,
        defaultFilter: DocumentFilterType.magicColor,
        themeMode: ThemeMode.dark,
      ),
    );

    final reloaded = repo.load();
    expect(reloaded.defaultPaperSize, PdfPaperSize.letter);
    expect(reloaded.defaultCompression, PdfCompressionPreset.high);
    expect(reloaded.defaultFilter, DocumentFilterType.magicColor);
    expect(reloaded.themeMode, ThemeMode.dark);
  });
}
