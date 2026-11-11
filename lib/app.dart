import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'router.dart';
import 'theme/app_theme.dart';
import 'theme/theme_mode_provider.dart';

class RoogaApp extends ConsumerStatefulWidget {
  const RoogaApp({super.key});

  @override
  ConsumerState<RoogaApp> createState() => _RoogaAppState();
}

class _RoogaAppState extends ConsumerState<RoogaApp> {
  // Created once so hot reload and theme changes keep the current page.
  late final GoRouter _router = createRouter(initialLocation: Routes.welcome);

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: '5rooga',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ref.watch(themeModeProvider),
      routerConfig: _router,
    );
  }
}
