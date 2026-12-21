import 'package:flutter_test/flutter_test.dart';
import 'package:smart_scan/core/utils/filename_sanitizer.dart';

void main() {
  group('FilenameSanitizer', () {
    test('removes invalid filesystem characters and collapses whitespace', () {
      expect(
        FilenameSanitizer.sanitize('Hợp đồng:  2026/12*01?.pdf'),
        'Hợp đồng 2026 12 01',
      );
    });

    test('falls back when input is empty or only punctuation', () {
      expect(FilenameSanitizer.sanitize('   '), 'tai_lieu');
      expect(FilenameSanitizer.sanitize('/:*?"<>|'), 'tai_lieu');
    });

    test('ensures exactly one .pdf extension', () {
      expect(FilenameSanitizer.ensurePdfExtension('BaoCao.PDF'), 'BaoCao.pdf');
      expect(FilenameSanitizer.ensurePdfExtension('BaoCao'), 'BaoCao.pdf');
    });

    test('truncates overly long names cleanly', () {
      final longName = 'a' * 120;
      expect(FilenameSanitizer.sanitize(longName).length, lessThanOrEqualTo(80));
    });
  });
}
