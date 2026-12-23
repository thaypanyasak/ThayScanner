import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/documents/presentation/home_screen.dart';
import '../features/documents/presentation/trash_screen.dart';
import '../features/editor/presentation/document_editor_screen.dart';
import '../features/editor/presentation/page_preview_screen.dart';
import '../features/settings/presentation/settings_screen.dart';

CustomTransitionPage<void> _smoothPage({
  required GoRouterState state,
  required Widget child,
}) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 260),
    reverseTransitionDuration: const Duration(milliseconds: 210),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (MediaQuery.disableAnimationsOf(context)) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.035),
            end: Offset.zero,
          ).animate(curved),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.97, end: 1.0).animate(curved),
            child: child,
          ),
        ),
      );
    },
  );
}

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        pageBuilder: (_, state) => _smoothPage(
          state: state,
          child: const HomeScreen(),
        ),
      ),
      GoRoute(
        path: '/trash',
        pageBuilder: (_, state) => _smoothPage(
          state: state,
          child: const TrashScreen(),
        ),
      ),
      GoRoute(
        path: '/document/:id',
        pageBuilder: (_, state) => _smoothPage(
          state: state,
          child: DocumentEditorScreen(
            documentId: state.pathParameters['id']!,
          ),
        ),
        routes: [
          GoRoute(
            path: 'page/:pageId',
            pageBuilder: (_, state) => _smoothPage(
              state: state,
              child: PagePreviewScreen(
                documentId: state.pathParameters['id']!,
                initialPageId: state.pathParameters['pageId']!,
              ),
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/settings',
        pageBuilder: (_, state) => _smoothPage(
          state: state,
          child: const SettingsScreen(),
        ),
      ),
    ],
  );
});
