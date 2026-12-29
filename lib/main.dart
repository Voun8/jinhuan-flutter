import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/router/app_router.dart';
import 'core/storage/app_preferences.dart';
import 'core/theme/jinhuan_theme.dart';
import 'core/theme/theme_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb) {
    PaintingBinding.instance.imageCache
      ..maximumSize = 400
      ..maximumSizeBytes = 80 << 20;
  }
  SharedPreferences? preloadedPrefs;
  try {
    preloadedPrefs = await SharedPreferences.getInstance();
  } catch (_) {}
  runApp(
    ProviderScope(
      overrides: [
        if (preloadedPrefs != null)
          preloadedPrefsProvider.overrideWithValue(preloadedPrefs),
      ],
      child: const JinhuanApp(),
    ),
  );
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
