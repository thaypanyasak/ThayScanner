import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/theme.dart';
import '../../../core/services/app_lock_service.dart';
import '../../../core/services/backup_service.dart';
import '../../../core/services/core_providers.dart';
import '../../../core/services/file_storage_service.dart';
import '../../../core/services/image_filter_service.dart';
import '../../../core/services/storage_models.dart';
import '../../../core/utils/date_formatter.dart';
import '../../pdf_export/domain/pdf_export_options.dart';
import '../application/settings_controller.dart';
import '../domain/app_settings.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  StorageBreakdown? _breakdown;
  bool _loadingStorage = true;
  bool _busyBackup = false;

  @override
  void initState() {
    super.initState();
    _loadStorage();
  }

  Future<void> _loadStorage() async {
    setState(() => _loadingStorage = true);
    final info = await ref.read(fileStorageServiceProvider).getStorageBreakdown();
    if (!mounted) return;
    setState(() {
      _breakdown = info;
      _loadingStorage = false;
    });
  }

  Future<void> _clearCache() async {
    await HapticFeedback.mediumImpact();
    final reclaimed = await ref.read(fileStorageServiceProvider).clearCache();
    await _loadStorage();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Đã dọn bộ nhớ cache (${DateFormatter.formatFileSize(reclaimed)}). Ảnh gốc vẫn an toàn.',
        ),
      ),
    );
  }

  Future<void> _exportBackup() async {
    setState(() => _busyBackup = true);
    try {
      final service = BackupService(
        repo: ref.read(documentRepositoryProvider),
        storage: ref.read(fileStorageServiceProvider),
      );
      final zipBytes = await service.createBackupZip();
      final name =
          'SmartScan_Backup_${DateFormatter.defaultDocumentTitle(DateTime.now(), true)}.zip';

      if (kIsWeb) {
        await Printing.sharePdf(bytes: zipBytes, filename: name);
      } else {
        final tempDir = await getTemporaryDirectory();
        final path = FileStorageService.joinPath(tempDir.path, name);
        await FileStorageService.writeBytes(path, zipBytes);
        if (!mounted) return;
        final box = context.findRenderObject() as RenderBox?;
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(path, mimeType: 'application/zip')],
            subject: name,
            sharePositionOrigin:
                box != null ? box.localToGlobal(Offset.zero) & box.size : null,
          ),
        );
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Đã tạo bản sao lưu (${DateFormatter.formatFileSize(zipBytes.length)}).',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Không thể sao lưu: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busyBackup = false);
    }
  }

  Future<void> _importBackup() async {
    setState(() => _busyBackup = true);
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['zip'],
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) return;

      final file = picked.files.first;
      Uint8List? bytes = file.bytes;
      if (bytes == null && file.path != null) {
        bytes = await FileStorageService.readBytes(file.path!);
      }
      if (bytes == null) {
        throw StateError('Không thể đọc dữ liệu file ZIP.');
      }

      if (!mounted) return;
      final merge = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Khôi phục dữ liệu'),
          content: const Text(
            'Nếu gặp tài liệu trùng ID, bạn muốn bỏ qua hay tạo bản sao mới?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Bỏ qua trùng'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Gộp tất cả'),
            ),
          ],
        ),
      );
      if (merge == null) return;

      final service = BackupService(
        repo: ref.read(documentRepositoryProvider),
        storage: ref.read(fileStorageServiceProvider),
      );
      final result = await service.restoreFromZip(
        bytes,
        mergeDuplicates: merge,
      );
      await _loadStorage();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Đã khôi phục ${result.restoredDocuments} tài liệu, ${result.restoredFolders} thư mục (bỏ qua ${result.skippedDocuments}).',
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Không thể khôi phục: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busyBackup = false);
    }
  }

  Future<void> _toggleAppLock(bool enable) async {
    final controller = ref.read(settingsControllerProvider.notifier);
    if (enable && !kIsWeb) {
      final ok = await AppLockService().authenticate(
        reason: 'Xác thực để bật khóa SmartScan',
      );
      if (!ok) return;
    }
    await controller.setAppLockEnabled(enable);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = Theme.of(context).textTheme;
    final settings = ref.watch(settingsControllerProvider);
    final controller = ref.read(settingsControllerProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          const _SectionLabel('Giao diện & bảo mật'),
          const SizedBox(height: 8),
          _CardBox(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Chế độ màu sắc', style: textTheme.titleMedium),
                      const SizedBox(height: 12),
                      SegmentedButton<ThemeMode>(
                        segments: const [
                          ButtonSegment(
                            value: ThemeMode.system,
                            label: Text('Hệ thống'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.light,
                            label: Text('Sáng'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.dark,
                            label: Text('Tối'),
                          ),
                        ],
                        selected: {settings.themeMode},
                        onSelectionChanged: (selected) {
                          HapticFeedback.selectionClick();
                          controller.setThemeMode(selected.first);
                        },
                      ),
                    ],
                  ),
                ),
                const Divider(indent: 16, endIndent: 16),
                SwitchListTile.adaptive(
                  secondary: const Icon(Icons.lock_outline_rounded),
                  title: const Text('Khóa bằng Face ID / Passcode'),
                  subtitle: const Text(
                    kIsWeb
                        ? 'Khả dụng trên iPhone / Android'
                        : 'Tự khóa khi ứng dụng chạy nền',
                  ),
                  value: settings.appLockEnabled,
                  onChanged: kIsWeb ? null : _toggleAppLock,
                ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.lg),
          const _SectionLabel('Mặc định khi quét & xuất PDF'),
          const SizedBox(height: 8),
          _CardBox(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.auto_awesome_outlined),
                  title: const Text('Bộ lọc mặc định'),
                  subtitle: Text(settings.defaultFilter.displayName),
                  trailing: DropdownButton<DocumentFilterType>(
                    value: settings.defaultFilter,
                    underline: const SizedBox.shrink(),
                    onChanged: (value) {
                      if (value != null) {
                        HapticFeedback.selectionClick();
                        controller.setDefaultFilter(value);
                      }
                    },
                    items: DocumentFilterType.values
                        .map(
                          (f) => DropdownMenuItem(
                            value: f,
                            child: Text(f.displayName),
                          ),
                        )
                        .toList(),
                  ),
                ),
                const Divider(indent: 16, endIndent: 16),
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: const Text('Khổ giấy PDF mặc định'),
                  subtitle: Text(settings.defaultPaperSize.displayName),
                  trailing: DropdownButton<PdfPaperSize>(
                    value: settings.defaultPaperSize,
                    underline: const SizedBox.shrink(),
                    onChanged: (value) {
                      if (value != null) {
                        HapticFeedback.selectionClick();
                        controller.setPaperSize(value);
                      }
                    },
                    items: PdfPaperSize.values
                        .map(
                          (s) => DropdownMenuItem(
                            value: s,
                            child: Text(s.displayName),
                          ),
                        )
                        .toList(),
                  ),
                ),
                const Divider(indent: 16, endIndent: 16),
                ListTile(
                  leading: const Icon(Icons.compress_rounded),
                  title: const Text('Chất lượng nén mặc định'),
                  subtitle: Text(settings.defaultCompression.subtitle),
                  trailing: DropdownButton<PdfCompressionPreset>(
                    value: settings.defaultCompression,
                    underline: const SizedBox.shrink(),
                    onChanged: (value) {
                      if (value != null) {
                        HapticFeedback.selectionClick();
                        controller.setCompression(value);
                      }
                    },
                    items: PdfCompressionPreset.values
                        .map(
                          (p) => DropdownMenuItem(
                            value: p,
                            child: Text(p.label),
                          ),
                        )
                        .toList(),
                  ),
                ),
                const Divider(indent: 16, endIndent: 16),
                ListTile(
                  leading: const Icon(Icons.text_fields_rounded),
                  title: const Text('Mẫu tên tài liệu mới'),
                  subtitle: Text(settings.titlePattern.patternLabel),
                  trailing: DropdownButton<TitlePatternPreset>(
                    value: settings.titlePattern,
                    underline: const SizedBox.shrink(),
                    onChanged: (value) {
                      if (value != null) {
                        HapticFeedback.selectionClick();
                        controller.setTitlePattern(value);
                      }
                    },
                    items: TitlePatternPreset.values
                        .map(
                          (p) => DropdownMenuItem(
                            value: p,
                            child: Text(
                              p == TitlePatternPreset.vietnameseDateTime
                                  ? 'Tiếng Việt'
                                  : 'Scan_YYYY',
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.lg),
          const _SectionLabel('Dữ liệu, Thùng rác & Sao lưu'),
          const SizedBox(height: 8),
          _CardBox(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.delete_outline_rounded),
                  title: const Text('Thùng rác (lưu 30 ngày)'),
                  subtitle: const Text('Khôi phục hoặc xóa vĩnh viễn tài liệu'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/trash'),
                ),
                const Divider(indent: 16, endIndent: 16),
                ListTile(
                  leading: const Icon(Icons.archive_outlined),
                  title: const Text('Sao lưu toàn bộ (.zip)'),
                  subtitle: const Text(
                    'Lưu vào Files / iCloud Drive phòng khi cài lại ESign',
                  ),
                  trailing: _busyBackup
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.ios_share_rounded),
                  onTap: _busyBackup ? null : _exportBackup,
                ),
                const Divider(indent: 16, endIndent: 16),
                ListTile(
                  leading: const Icon(Icons.unarchive_outlined),
                  title: const Text('Khôi phục từ file .zip'),
                  subtitle: const Text('Nhập lại tài liệu, thư mục & ảnh gốc'),
                  trailing: const Icon(Icons.file_open_outlined),
                  onTap: _busyBackup ? null : _importBackup,
                ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.lg),
          const _SectionLabel('Quản lý dung lượng'),
          const SizedBox(height: 8),
          _CardBox(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: _loadingStorage
                  ? const Center(child: CircularProgressIndicator())
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _StorageRow(
                          'Ảnh gốc (an toàn)',
                          _breakdown?.originalsBytes ?? 0,
                        ),
                        _StorageRow(
                          'Ảnh thumbnail',
                          _breakdown?.thumbnailsBytes ?? 0,
                        ),
                        _StorageRow(
                          'Cache bộ lọc',
                          _breakdown?.processedBytes ?? 0,
                        ),
                        _StorageRow(
                          'PDF đã xuất',
                          _breakdown?.exportsBytes ?? 0,
                        ),
                        _StorageRow(
                          'File tạm plugin',
                          _breakdown?.tempPluginBytes ?? 0,
                        ),
                        const Divider(height: 20),
                        _StorageRow(
                          'Tổng dung lượng',
                          _breakdown?.totalBytes ?? 0,
                          bold: true,
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: _clearCache,
                          icon: const Icon(Icons.cleaning_services_outlined, size: 18),
                          label: Text(
                            'Dọn bộ nhớ cache (${DateFormatter.formatFileSize(_breakdown?.reclaimableCacheBytes ?? 0)})',
                          ),
                        ),
                      ],
                    ),
            ),
          ),

          const SizedBox(height: AppSpacing.lg),
          const _SectionLabel('Thông tin ứng dụng'),
          const SizedBox(height: 8),
          _CardBox(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(Icons.verified_user_outlined, color: colors.accentText),
                  title: const Text('Quyền riêng tư tuyệt đối'),
                  subtitle: const Text(
                    'Mọi tài liệu được lưu và xử lý cục bộ trên thiết bị của bạn.',
                  ),
                ),
                const Divider(indent: 16, endIndent: 16),
                const ListTile(
                  leading: Icon(Icons.info_outline_rounded),
                  title: Text('Phiên bản'),
                  trailing: Text('1.1.0'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CardBox extends StatelessWidget {
  const _CardBox({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
        border: Border.all(color: colors.border),
      ),
      child: child,
    );
  }
}

class _StorageRow extends StatelessWidget {
  const _StorageRow(this.label, this.bytes, {this.bold = false});
  final String label;
  final int bytes;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = bold
        ? Theme.of(context).textTheme.titleMedium
        : Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
          Text(DateFormatter.formatFileSize(bytes), style: style),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        text.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              letterSpacing: 0.6,
              color: context.colors.textTertiary,
            ),
      ),
    );
  }
}
