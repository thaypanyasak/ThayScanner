import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/documents/presentation/home_screen.dart';
import '../features/documents/presentation/trash_screen.dart';
import '../features/editor/presentation/document_editor_screen.dart';
import '../features/editor/presentation/page_preview_screen.dart';
import '../features/settings/presentation/settings_screen.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => const HomeScreen(),
      ),
      GoRoute(
        path: '/trash',
        builder: (_, __) => const TrashScreen(),
      ),
      GoRoute(
        path: '/document/:id',
        builder: (_, state) => DocumentEditorScreen(
          documentId: state.pathParameters['id']!,
        ),
        routes: [
          GoRoute(
            path: 'page/:pageId',
            builder: (_, state) => PagePreviewScreen(
              documentId: state.pathParameters['id']!,
              initialPageId: state.pathParameters['pageId']!,
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/settings',
        builder: (_, __) => const SettingsScreen(),
      ),
    ],
  );
});
