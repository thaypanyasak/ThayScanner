import 'package:intl/intl.dart';

/// Consistent Thai (`th`) date/time formatting helpers.
final class DateFormatter {
  DateFormatter._();

  static final DateFormat _defaultDocTitle = DateFormat('dd-MM-yyyy HH:mm', 'th');
  static final DateFormat _compactScanTitle = DateFormat('yyyyMMdd_HHmm', 'th');
  static final DateFormat _displayDateTime = DateFormat('dd/MM/yyyy · HH:mm', 'th');

  static String defaultDocumentTitle([
    DateTime? now,
    bool compactPattern = false,
  ]) {
    final ts = now ?? DateTime.now();
    if (compactPattern) {
      return 'Scan_${_compactScanTitle.format(ts)}';
    }
    return 'เอกสาร ${_defaultDocTitle.format(ts)}';
  }

  static String formatUpdatedAt(DateTime dateTime) {
    return _displayDateTime.format(dateTime.toLocal());
  }

  static String formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }
}
