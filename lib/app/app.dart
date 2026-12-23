import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../core/constants/app_constants.dart';
import '../core/services/app_lock_service.dart';
import '../core/services/core_providers.dart';
import '../core/widgets/motion_widgets.dart';
import '../features/settings/application/settings_controller.dart';
import 'router.dart';
import 'theme.dart';

class SmartScanApp extends ConsumerStatefulWidget {
  const SmartScanApp({super.key});

  @override
  ConsumerState<SmartScanApp> createState() => _SmartScanAppState();
}

class _SmartScanAppState extends ConsumerState<SmartScanApp>
    with WidgetsBindingObserver {
  final AppLockService _lockService = AppLockService();
  bool _locked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _runStartupMaintenance();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _runStartupMaintenance() async {
    try {
      await ref.read(documentRepositoryProvider).purgeExpiredTrash();
    } catch (_) {
      // Ignore startup cleanup error.
    }

    final lockEnabled = ref.read(settingsControllerProvider).appLockEnabled;
    if (lockEnabled) {
      setState(() => _locked = true);
      await _unlock();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final lockEnabled = ref.read(settingsControllerProvider).appLockEnabled;
    if (!lockEnabled) return;
    if (state == AppLifecycleState.paused) {
      setState(() => _locked = true);
    } else if (state == AppLifecycleState.resumed && _locked) {
      _unlock();
    }
  }

  Future<void> _unlock() async {
    final ok = await _lockService.authenticate(
      reason: 'ยืนยันตัวตนเพื่อปลดล็อก SmartScan',
    );
    if (!mounted) return;
    if (ok) {
      setState(() => _locked = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(
      settingsControllerProvider.select((s) => s.themeMode),
    );

    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      routerConfig: router,
      locale: const Locale('th'),
      supportedLocales: const [Locale('th')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        if (!_locked) return child ?? const SizedBox.shrink();
        final colors = context.colors;
        return Stack(
          children: [
            child ?? const SizedBox.shrink(),
            Positioned.fill(
              child: ColoredBox(
                color: colors.background,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FloatingEmptyBadge(
                        icon: PhosphorIconsDuotone.lockKey,
                        backgroundColor: colors.primaryContainer,
                        iconColor: colors.primary,
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'SmartScan ถูกล็อกอยู่',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 18),
                      CuteTapBounce(
                        onTap: _unlock,
                        child: FilledButton.icon(
                          onPressed: _unlock,
                          icon: const PhosphorIcon(
                            PhosphorIconsBold.fingerprint,
                            size: 20,
                          ),
                          label: const Text('ปลดล็อก'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
