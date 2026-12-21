import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/services/image_filter_service.dart';
import '../../pdf_export/domain/pdf_export_options.dart';
import '../application/settings_controller.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final textTheme = Theme.of(context).textTheme;
    final settings = ref.watch(settingsControllerProvider);
    final controller = ref.read(settingsControllerProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cài đặt'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          const _SectionLabel('Giao diện'),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
              border: Border.all(color: colors.border),
            ),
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

          const SizedBox(height: AppSpacing.lg),
          const _SectionLabel('Mặc định khi quét & xuất PDF'),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
              border: Border.all(color: colors.border),
            ),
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
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.lg),
          const _SectionLabel('Thông tin ứng dụng'),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
              border: Border.all(color: colors.border),
            ),
            child: const Column(
              children: [
                ListTile(
                  leading: Icon(Icons.verified_user_outlined),
                  title: Text('Quyền riêng tư tuyệt đối'),
                  subtitle: Text(
                    'Mọi tài liệu được lưu và xử lý cục bộ trên thiết bị của bạn.',
                  ),
                ),
                Divider(indent: 16, endIndent: 16),
                ListTile(
                  leading: Icon(Icons.info_outline_rounded),
                  title: Text('Phiên bản'),
                  trailing: Text('1.0.0'),
                ),
              ],
            ),
          ),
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
