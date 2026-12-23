import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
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
import '../../../core/widgets/motion_widgets.dart';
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
          'ล้างแคชเรียบร้อย (${DateFormatter.formatFileSize(reclaimed)}) ไฟล์ต้นฉบับปลอดภัย',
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
              'สร้างไฟล์สำรองแล้ว (${DateFormatter.formatFileSize(zipBytes.length)})',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('ไม่สามารถสำรองข้อมูลได้: $e')),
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
        throw StateError('ไม่สามารถอ่านไฟล์ ZIP ได้');
      }

      if (!mounted) return;
      final merge = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('กู้คืนข้อมูล'),
          content: const Text(
            'หากพบเอกสารที่ซ้ำกัน ต้องการข้ามหรือรวมเป็นสำเนาใหม่?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('ข้ามที่ซ้ำ'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('รวมทั้งหมด'),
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
            'กู้คืนแล้ว ${result.restoredDocuments} เอกสาร, ${result.restoredFolders} โฟลเดอร์ (ข้าม ${result.skippedDocuments})',
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('ไม่สามารถกู้คืนได้: $e')),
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
        reason: 'ยืนยันตัวตนเพื่อเปิดล็อก SmartScan',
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
      appBar: AppBar(title: const Text('การตั้งค่า')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          const _SectionLabel('ธีมและความปลอดภัย'),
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
                      Text('ธีม', style: textTheme.titleMedium),
                      const SizedBox(height: 12),
                      SegmentedButton<ThemeMode>(
                        segments: const [
                          ButtonSegment(
                            value: ThemeMode.system,
                            label: Text('ตามระบบ'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.light,
                            label: Text('โหมดสว่าง'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.dark,
                            label: Text('โหมดมืด'),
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
                  secondary: PastelIconBadge(
                    icon: PhosphorIconsDuotone.lockKey,
                    backgroundColor: colors.primaryContainer,
                    iconColor: colors.primary,
                  ),
                  title: const Text('ล็อกแอปด้วย Face ID / รหัสผ่าน'),
                  subtitle: const Text(
                    kIsWeb
                        ? 'ใช้งานได้บน iPhone / Android'
                        : 'ล็อกอัตโนมัติเมื่อสลับไปแอปอื่น',
                  ),
                  value: settings.appLockEnabled,
                  onChanged: kIsWeb ? null : _toggleAppLock,
                ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.lg),
          const _SectionLabel('ค่าเริ่มต้นการสแกนและ PDF'),
          const SizedBox(height: 8),
          _CardBox(
            child: Column(
              children: [
                ListTile(
                  leading: PastelIconBadge(
                    icon: PhosphorIconsDuotone.sparkle,
                    backgroundColor: colors.cutePinkContainer,
                    iconColor: colors.cutePink,
                  ),
                  title: const Text('ฟิลเตอร์เริ่มต้น'),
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
                  leading: PastelIconBadge(
                    icon: PhosphorIconsDuotone.filePdf,
                    backgroundColor: colors.primaryContainer,
                    iconColor: colors.primary,
                  ),
                  title: const Text('ขนาดกระดาษเริ่มต้น'),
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
                  leading: PastelIconBadge(
                    icon: PhosphorIconsDuotone.slidersHorizontal,
                    backgroundColor: colors.surfaceSubtle,
                    iconColor: colors.textSecondary,
                  ),
                  title: const Text('คุณภาพ PDF เริ่มต้น'),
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
                  leading: PastelIconBadge(
                    icon: PhosphorIconsDuotone.textAa,
                    backgroundColor: colors.surfaceSubtle,
                    iconColor: colors.textSecondary,
                  ),
                  title: const Text('รูปแบบชื่อเอกสารใหม่'),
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
                              p == TitlePatternPreset.thaiDateTime
                                  ? 'ภาษาไทย'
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
          const _SectionLabel('ข้อมูล ถังขยะ และสำรองข้อมูล'),
          const SizedBox(height: 8),
          _CardBox(
            child: Column(
              children: [
                ListTile(
                  leading: PastelIconBadge(
                    icon: PhosphorIconsDuotone.trash,
                    backgroundColor: colors.dangerContainer,
                    iconColor: colors.danger,
                  ),
                  title: const Text('ถังขยะ (เก็บไว้ 30 วัน)'),
                  subtitle: const Text('กู้คืนหรือลบเอกสารอย่างถาวร'),
                  trailing: const PhosphorIcon(
                    PhosphorIconsRegular.caretRight,
                    size: 18,
                  ),
                  onTap: () => context.push('/trash'),
                ),
                const Divider(indent: 16, endIndent: 16),
                ListTile(
                  leading: PastelIconBadge(
                    icon: PhosphorIconsDuotone.archiveBox,
                    backgroundColor: colors.primaryContainer,
                    iconColor: colors.primary,
                  ),
                  title: const Text('สำรองข้อมูลทั้งหมด (.zip)'),
                  subtitle: const Text(
                    'เก็บไว้ใน Files / iCloud Drive เผื่อติดตั้งแอปใหม่ผ่าน ESign',
                  ),
                  trailing: _busyBackup
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const PhosphorIcon(PhosphorIconsRegular.export),
                  onTap: _busyBackup ? null : _exportBackup,
                ),
                const Divider(indent: 16, endIndent: 16),
                ListTile(
                  leading: PastelIconBadge(
                    icon: PhosphorIconsDuotone.folderOpen,
                    backgroundColor: colors.cutePinkContainer,
                    iconColor: colors.cutePink,
                  ),
                  title: const Text('กู้คืนจากไฟล์ .zip'),
                  subtitle: const Text('นำเข้าเอกสาร โฟลเดอร์ และรูปต้นฉบับ'),
                  trailing: const PhosphorIcon(PhosphorIconsRegular.uploadSimple),
                  onTap: _busyBackup ? null : _importBackup,
                ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.lg),
          const _SectionLabel('จัดการพื้นที่จัดเก็บ'),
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
                          'รูปต้นฉบับ (ปลอดภัย)',
                          _breakdown?.originalsBytes ?? 0,
                        ),
                        _StorageRow(
                          'ภาพตัวอย่าง (Thumbnail)',
                          _breakdown?.thumbnailsBytes ?? 0,
                        ),
                        _StorageRow(
                          'แคชฟิลเตอร์',
                          _breakdown?.processedBytes ?? 0,
                        ),
                        _StorageRow(
                          'ไฟล์ PDF ที่ส่งออก',
                          _breakdown?.exportsBytes ?? 0,
                        ),
                        _StorageRow(
                          'ไฟล์ชั่วคราวปลั๊กอิน',
                          _breakdown?.tempPluginBytes ?? 0,
                        ),
                        const Divider(height: 20),
                        _StorageRow(
                          'รวมทั้งหมด',
                          _breakdown?.totalBytes ?? 0,
                          bold: true,
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: _clearCache,
                          icon: const PhosphorIcon(
                            PhosphorIconsRegular.broom,
                            size: 18,
                          ),
                          label: Text(
                            'ล้างแคช (${DateFormatter.formatFileSize(_breakdown?.reclaimableCacheBytes ?? 0)})',
                          ),
                        ),
                      ],
                    ),
            ),
          ),

          const SizedBox(height: AppSpacing.lg),
          const _SectionLabel('เกี่ยวกับแอป'),
          const SizedBox(height: 8),
          _CardBox(
            child: Column(
              children: [
                ListTile(
                  leading: PastelIconBadge(
                    icon: PhosphorIconsDuotone.shieldCheck,
                    backgroundColor: colors.primaryContainer,
                    iconColor: colors.accentText,
                  ),
                  title: const Text('ความเป็นส่วนตัวสูงสุด'),
                  subtitle: const Text(
                    'เอกสารทั้งหมดถูกบันทึกและประมวลผลภายในเครื่องของคุณเท่านั้น',
                  ),
                ),
                const Divider(indent: 16, endIndent: 16),
                const ListTile(
                  leading: PhosphorIcon(PhosphorIconsDuotone.info),
                  title: Text('เวอร์ชัน'),
                  trailing: Text('2.0.0'),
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
        boxShadow: colors.softShadow,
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
      padding: const EdgeInsets.only(left: 6),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: context.colors.textTertiary,
            ),
      ),
    );
  }
}
