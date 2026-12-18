import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../storage/app_preferences.dart';

const String _kThemeModePrefKey = 'jinhuan_theme_mode';

/// 管理应用浅色 / 深色 / 跟随系统 [ThemeMode] 状态并持久化。
///
/// 优先同步读取 [preloadedPrefsProvider]，消除深色模式冷启动首帧闪白问题。
class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    final preloaded = ref.watch(preloadedPrefsProvider);
    if (preloaded != null) {
      return _parseMode(preloaded.getString(_kThemeModePrefKey)) ??
          ThemeMode.light;
    }
    Future<void>.microtask(_hydrate);
    return ThemeMode.light;
  }

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!ref.mounted) return;
      final parsed = _parseMode(prefs.getString(_kThemeModePrefKey));
      if (parsed != null && parsed != state) {
        state = parsed;
      }
    } catch (e) {
      debugPrint('ThemeModeNotifier 读取本地主题失败: $e');
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    try {
      final prefs =
          ref.read(preloadedPrefsProvider) ??
          await SharedPreferences.getInstance();
      await prefs.setString(_kThemeModePrefKey, mode.name);
    } catch (e) {
      debugPrint('ThemeModeNotifier 持久化主题失败: $e');
    }
  }

  /// 在浅色与深色之间切换。
  Future<void> toggleLightDark(BuildContext context) async {
    final currentBrightness = Theme.of(context).brightness;
    final next = currentBrightness == Brightness.dark
        ? ThemeMode.light
        : ThemeMode.dark;
    await setThemeMode(next);
  }

  /// 按 浅色 -> 深色 -> 跟随系统 循环切换。
  Future<void> cycleThemeMode() async {
    final next = switch (state) {
      ThemeMode.light => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.system,
      ThemeMode.system => ThemeMode.light,
    };
    await setThemeMode(next);
  }

  static ThemeMode? _parseMode(String? raw) {
    return switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => null,
    };
  }
}

/// 当前主题模式 Provider。
final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);
