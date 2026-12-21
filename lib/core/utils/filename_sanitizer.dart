/// Sanitizes user-provided names for safe cross-platform PDF file export.
final class FilenameSanitizer {
  FilenameSanitizer._();

  static final RegExp _invalidChars = RegExp(r'[\\/:*?"<>|\x00-\x1F]');
  static final RegExp _multiSpaces = RegExp(r'\s+');
  static final RegExp _pdfSuffix = RegExp(r'\.pdf$', caseSensitive: false);

  static const int maxLength = 80;
  static const String fallbackName = 'tai_lieu';

  /// Cleans invalid path characters, collapses whitespace, limits length.
  static String sanitize(String input) {
    var cleaned = input.replaceAll(_pdfSuffix, '').trim();
    cleaned = cleaned.replaceAll(_invalidChars, ' ');
    cleaned = cleaned.replaceAll(_multiSpaces, ' ').trim();
    cleaned = cleaned.replaceAll(RegExp(r'[.\s]+$'), '');

    if (cleaned.isEmpty) {
      return fallbackName;
    }

    if (cleaned.length > maxLength) {
      cleaned = cleaned.substring(0, maxLength).trim();
    }

    return cleaned.isEmpty ? fallbackName : cleaned;
  }

  /// Ensures the returned filename ends with exactly one `.pdf` extension.
  static String ensurePdfExtension(String rawName) {
    return '${sanitize(rawName)}.pdf';
  }
}
