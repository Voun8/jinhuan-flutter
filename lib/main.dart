import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/theme/jinhuan_theme.dart';
import 'core/theme/theme_provider.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb) {
    PaintingBinding.instance.imageCache
      ..maximumSize = 1500
      ..maximumSizeBytes = 180 << 20;
  }
  runApp(const ProviderScope(child: JinhuanApp()));
}

class JinhuanApp extends ConsumerWidget {
  const JinhuanApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: '尽欢 Jinhuan',
      debugShowCheckedModeBanner: false,
      theme: JinhuanTheme.warmPaper,
      darkTheme: JinhuanTheme.deepForest,
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
