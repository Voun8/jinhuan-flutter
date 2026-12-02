import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _kThemeModePrefKey = 'jinhuan_theme_mode';

/// Manages the app's Light / Dark / System [ThemeMode] with persistence.
///
/// Defaults to [ThemeMode.light] (Warm Paper Light) to showcase the signature
/// Jinhuan aesthetic immediately, while letting users switch to Deep Forest Dark
/// or follow the OS setting.
class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    _hydrate();
    return ThemeMode.light;
  }

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!ref.mounted) return;
      final raw = prefs.getString(_kThemeModePrefKey);
      final parsed = _parseMode(raw);
      if (parsed != null && parsed != state) {
        state = parsed;
      }
    } catch (_) {
      // Ignore storage errors in headless/test environments.
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kThemeModePrefKey, mode.name);
    } catch (_) {
      // Ignore persistence errors.
    }
  }

  /// Toggles directly between Warm Paper Light and Deep Forest Dark.
  Future<void> toggleLightDark(BuildContext context) async {
    final currentBrightness = Theme.of(context).brightness;
    final next = currentBrightness == Brightness.dark
        ? ThemeMode.light
        : ThemeMode.dark;
    await setThemeMode(next);
  }

  /// Cycles through light -> dark -> system.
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

/// Riverpod 3.x provider for current [ThemeMode].
final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

/// Controls the Boss Key / 飞书项目周报 disguise overlay (`true` = disguised).
class BossKeyNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;

  void enable() => state = true;

  void disable() => state = false;

  void setEnabled(bool enabled) => state = enabled;
}

/// Riverpod 3.x provider for Boss Key disguise mode.
final bossKeyProvider = NotifierProvider<BossKeyNotifier, bool>(
  BossKeyNotifier.new,
);
