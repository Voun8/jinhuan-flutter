import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'jinhuan_colors.dart';

/// Custom ThemeExtension exposing all Jinhuan semantic palette tokens.
@immutable
class JinhuanPalette extends ThemeExtension<JinhuanPalette> {
  const JinhuanPalette({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.surface3,
    required this.line,
    required this.text,
    required this.text2,
    required this.text3,
    required this.primary,
    required this.primaryInk,
    required this.primarySoft,
    required this.brandAccent,
    required this.like,
    required this.likeSoft,
    required this.gold,
    required this.goldSoft,
    required this.ok,
    required this.okSoft,
    required this.err,
    required this.errSoft,
    required this.warn,
    required this.warnSoft,
    required this.info,
    required this.infoSoft,
    required this.cardShadow,
    required this.glassFill,
    required this.glassRimBright,
    required this.glassRimSoft,
    required this.glassShadow,
    required this.isDark,
  });

  final Color bg;
  final Color surface;
  final Color surface2;
  final Color surface3;
  final Color line;
  final Color text;
  final Color text2;
  final Color text3;
  final Color primary;
  final Color primaryInk;
  final Color primarySoft;
  final Color brandAccent;
  final Color like;
  final Color likeSoft;
  final Color gold;
  final Color goldSoft;
  final Color ok;
  final Color okSoft;
  final Color err;
  final Color errSoft;
  final Color warn;
  final Color warnSoft;
  final Color info;
  final Color infoSoft;
  final BoxShadow cardShadow;
  final Color glassFill;
  final Color glassRimBright;
  final Color glassRimSoft;
  final BoxShadow glassShadow;
  final bool isDark;

  static const JinhuanPalette light = JinhuanPalette(
    bg: JinhuanColors.lightBg,
    surface: JinhuanColors.lightSurface,
    surface2: JinhuanColors.lightSurface2,
    surface3: JinhuanColors.lightSurface3,
    line: JinhuanColors.lightLine,
    text: JinhuanColors.lightText,
    text2: JinhuanColors.lightText2,
    text3: JinhuanColors.lightText3,
    primary: JinhuanColors.lightPrimary,
    primaryInk: JinhuanColors.lightPrimaryInk,
    primarySoft: JinhuanColors.lightPrimarySoft,
    brandAccent: JinhuanColors.brandAccent,
    like: JinhuanColors.lightLike,
    likeSoft: JinhuanColors.lightLikeSoft,
    gold: JinhuanColors.lightGold,
    goldSoft: JinhuanColors.lightGoldSoft,
    ok: JinhuanColors.lightOk,
    okSoft: JinhuanColors.lightOkSoft,
    err: JinhuanColors.lightErr,
    errSoft: JinhuanColors.lightErrSoft,
    warn: JinhuanColors.lightWarn,
    warnSoft: JinhuanColors.lightWarnSoft,
    info: JinhuanColors.lightInfo,
    infoSoft: JinhuanColors.lightInfoSoft,
    cardShadow: JinhuanColors.cardShadowLight,
    glassFill: Color(0x9EFFFFFF), // Luminous pearl-warm glaze (alpha ~0.62)
    glassRimBright: Color(0xD9FFFFFF), // Bright top-left specular rim (alpha ~0.85)
    glassRimSoft: Color(0x4D1F6B4F), // Pine-refracted bottom-right edge (alpha ~0.30)
    glassShadow: BoxShadow(
      color: Color(0x1A172D25),
      blurRadius: 24,
      spreadRadius: -2,
      offset: Offset(0, 10),
    ),
    isDark: false,
  );

  static const JinhuanPalette dark = JinhuanPalette(
    bg: JinhuanColors.darkBg,
    surface: JinhuanColors.darkSurface,
    surface2: JinhuanColors.darkSurface2,
    surface3: JinhuanColors.darkSurface3,
    line: JinhuanColors.darkLine,
    text: JinhuanColors.darkText,
    text2: JinhuanColors.darkText2,
    text3: JinhuanColors.darkText3,
    primary: JinhuanColors.darkPrimary,
    primaryInk: JinhuanColors.darkPrimaryInk,
    primarySoft: JinhuanColors.darkPrimarySoft,
    brandAccent: JinhuanColors.brandAccent,
    like: JinhuanColors.darkLike,
    likeSoft: JinhuanColors.darkLikeSoft,
    gold: JinhuanColors.darkGold,
    goldSoft: JinhuanColors.darkGoldSoft,
    ok: JinhuanColors.darkOk,
    okSoft: JinhuanColors.darkOkSoft,
    err: JinhuanColors.darkErr,
    errSoft: JinhuanColors.darkErrSoft,
    warn: JinhuanColors.darkWarn,
    warnSoft: JinhuanColors.darkWarnSoft,
    info: JinhuanColors.darkInfo,
    infoSoft: JinhuanColors.darkInfoSoft,
    cardShadow: JinhuanColors.cardShadowDark,
    glassFill: Color(0xA61D3329), // Smoky luminous forest-obsidian glaze
    glassRimBright: Color(0x73E8EFEA), // Crisp luminous top-left rim
    glassRimSoft: Color(0x4DB7CE78), // Subtle apple-green refracted edge
    glassShadow: BoxShadow(
      color: Color(0x52040A07),
      blurRadius: 28,
      spreadRadius: -2,
      offset: Offset(0, 12),
    ),
    isDark: true,
  );

  @override
  JinhuanPalette copyWith({
    Color? bg,
    Color? surface,
    Color? surface2,
    Color? surface3,
    Color? line,
    Color? text,
    Color? text2,
    Color? text3,
    Color? primary,
    Color? primaryInk,
    Color? primarySoft,
    Color? brandAccent,
    Color? like,
    Color? likeSoft,
    Color? gold,
    Color? goldSoft,
    Color? ok,
    Color? okSoft,
    Color? err,
    Color? errSoft,
    Color? warn,
    Color? warnSoft,
    Color? info,
    Color? infoSoft,
    BoxShadow? cardShadow,
    Color? glassFill,
    Color? glassRimBright,
    Color? glassRimSoft,
    BoxShadow? glassShadow,
    bool? isDark,
  }) {
    return JinhuanPalette(
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      surface2: surface2 ?? this.surface2,
      surface3: surface3 ?? this.surface3,
      line: line ?? this.line,
      text: text ?? this.text,
      text2: text2 ?? this.text2,
      text3: text3 ?? this.text3,
      primary: primary ?? this.primary,
      primaryInk: primaryInk ?? this.primaryInk,
      primarySoft: primarySoft ?? this.primarySoft,
      brandAccent: brandAccent ?? this.brandAccent,
      like: like ?? this.like,
      likeSoft: likeSoft ?? this.likeSoft,
      gold: gold ?? this.gold,
      goldSoft: goldSoft ?? this.goldSoft,
      ok: ok ?? this.ok,
      okSoft: okSoft ?? this.okSoft,
      err: err ?? this.err,
      errSoft: errSoft ?? this.errSoft,
      warn: warn ?? this.warn,
      warnSoft: warnSoft ?? this.warnSoft,
      info: info ?? this.info,
      infoSoft: infoSoft ?? this.infoSoft,
      cardShadow: cardShadow ?? this.cardShadow,
      glassFill: glassFill ?? this.glassFill,
      glassRimBright: glassRimBright ?? this.glassRimBright,
      glassRimSoft: glassRimSoft ?? this.glassRimSoft,
      glassShadow: glassShadow ?? this.glassShadow,
      isDark: isDark ?? this.isDark,
    );
  }

  @override
  JinhuanPalette lerp(covariant ThemeExtension<JinhuanPalette>? other, double t) {
    if (other is! JinhuanPalette) return this;
    return JinhuanPalette(
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surface2: Color.lerp(surface2, other.surface2, t)!,
      surface3: Color.lerp(surface3, other.surface3, t)!,
      line: Color.lerp(line, other.line, t)!,
      text: Color.lerp(text, other.text, t)!,
      text2: Color.lerp(text2, other.text2, t)!,
      text3: Color.lerp(text3, other.text3, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      primaryInk: Color.lerp(primaryInk, other.primaryInk, t)!,
      primarySoft: Color.lerp(primarySoft, other.primarySoft, t)!,
      brandAccent: Color.lerp(brandAccent, other.brandAccent, t)!,
      like: Color.lerp(like, other.like, t)!,
      likeSoft: Color.lerp(likeSoft, other.likeSoft, t)!,
      gold: Color.lerp(gold, other.gold, t)!,
      goldSoft: Color.lerp(goldSoft, other.goldSoft, t)!,
      ok: Color.lerp(ok, other.ok, t)!,
      okSoft: Color.lerp(okSoft, other.okSoft, t)!,
      err: Color.lerp(err, other.err, t)!,
      errSoft: Color.lerp(errSoft, other.errSoft, t)!,
      warn: Color.lerp(warn, other.warn, t)!,
      warnSoft: Color.lerp(warnSoft, other.warnSoft, t)!,
      info: Color.lerp(info, other.info, t)!,
      infoSoft: Color.lerp(infoSoft, other.infoSoft, t)!,
      cardShadow: BoxShadow.lerp(cardShadow, other.cardShadow, t) ?? cardShadow,
      glassFill: Color.lerp(glassFill, other.glassFill, t)!,
      glassRimBright: Color.lerp(glassRimBright, other.glassRimBright, t)!,
      glassRimSoft: Color.lerp(glassRimSoft, other.glassRimSoft, t)!,
      glassShadow:
          BoxShadow.lerp(glassShadow, other.glassShadow, t) ?? glassShadow,
      isDark: t < 0.5 ? isDark : other.isDark,
    );
  }
}

/// Convenient BuildContext accessor for [JinhuanPalette].
extension JinhuanThemeContext on BuildContext {
  JinhuanPalette get jinhuan {
    final ext = Theme.of(this).extension<JinhuanPalette>();
    if (ext != null) return ext;
    return Theme.of(this).brightness == Brightness.dark
        ? JinhuanPalette.dark
        : JinhuanPalette.light;
  }
}

/// Complete Material 3 themes for Jinhuan (尽欢):
/// - [warmPaper] (Light mode)
/// - [deepForest] (Dark mode)
abstract final class JinhuanTheme {
  /// Default Warm Paper Light theme.
  static ThemeData get warmPaper => _buildTheme(JinhuanPalette.light);

  /// Deep Forest Dark theme.
  static ThemeData get deepForest => _buildTheme(JinhuanPalette.dark);

  /// Alias for [warmPaper].
  static ThemeData get light => warmPaper;

  /// Alias for [deepForest].
  static ThemeData get dark => deepForest;

  /// Brand serif slogan typography («摸鱼片刻，尽欢就好。»).
  static TextStyle sloganStyle(BuildContext context, {double fontSize = 15}) {
    final p = context.jinhuan;
    return TextStyle(
      fontFamilyFallback: const [
        'Songti SC',
        'Noto Serif SC',
        'STSong',
        'serif',
      ],
      fontSize: fontSize,
      height: 1.5,
      letterSpacing: 1.8,
      fontWeight: FontWeight.w500,
      color: p.text2,
    );
  }

  /// Applies tabular numerals to counters, prices, timestamps, and D-coins.
  static TextStyle tabular(TextStyle style) =>
      style.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  static ThemeData _buildTheme(JinhuanPalette p) {
    final brightness = p.isDark ? Brightness.dark : Brightness.light;
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: p.primary,
      onPrimary: p.primaryInk,
      primaryContainer: p.primarySoft,
      onPrimaryContainer: p.text,
      secondary: p.brandAccent,
      onSecondary: JinhuanColors.lightText,
      secondaryContainer: p.surface2,
      onSecondaryContainer: p.text,
      tertiary: p.gold,
      onTertiary: p.isDark ? JinhuanColors.lightText : Colors.white,
      tertiaryContainer: p.goldSoft,
      onTertiaryContainer: p.gold,
      error: p.err,
      onError: Colors.white,
      errorContainer: p.errSoft,
      onErrorContainer: p.err,
      surface: p.surface,
      onSurface: p.text,
      surfaceContainerLowest: p.surface,
      surfaceContainerLow: p.bg,
      surfaceContainer: p.surface,
      surfaceContainerHigh: p.surface2,
      surfaceContainerHighest: p.surface3,
      onSurfaceVariant: p.text2,
      outline: p.line,
      outlineVariant: p.line.withValues(alpha: 0.55),
      shadow: p.cardShadow.color,
      scrim: Colors.black.withValues(alpha: 0.45),
      inverseSurface: p.isDark ? JinhuanColors.lightSurface : JinhuanColors.darkSurface,
      onInverseSurface: p.isDark ? JinhuanColors.lightText : JinhuanColors.darkText,
      inversePrimary: p.isDark ? JinhuanColors.lightPrimary : JinhuanColors.darkPrimary,
    );

    const fontFallback = [
      'PingFang SC',
      'HarmonyOS Sans SC',
      'Hiragino Sans GB',
      'Microsoft YaHei',
      'Roboto',
      'sans-serif',
    ];

    final textTheme = TextTheme(
      displaySmall: TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        height: 1.25,
        letterSpacing: -0.4,
        color: p.text,
        fontFamilyFallback: fontFallback,
      ),
      headlineMedium: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        height: 1.3,
        letterSpacing: -0.2,
        color: p.text,
        fontFamilyFallback: fontFallback,
      ),
      headlineSmall: TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        height: 1.35,
        color: p.text,
        fontFamilyFallback: fontFallback,
      ),
      titleLarge: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        height: 1.35,
        color: p.text,
        fontFamilyFallback: fontFallback,
      ),
      titleMedium: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        height: 1.4,
        color: p.text,
        fontFamilyFallback: fontFallback,
      ),
      titleSmall: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        height: 1.4,
        color: p.text,
        fontFamilyFallback: fontFallback,
      ),
      bodyLarge: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w400,
        height: 1.6,
        color: p.text,
        fontFamilyFallback: fontFallback,
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.55,
        color: p.text,
        fontFamilyFallback: fontFallback,
      ),
      bodySmall: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: p.text2,
        fontFamilyFallback: fontFallback,
      ),
      labelLarge: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.2,
        color: p.text,
        fontFamilyFallback: fontFallback,
      ),
      labelMedium: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 1.2,
        color: p.text2,
        fontFamilyFallback: fontFallback,
      ),
      labelSmall: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        height: 1.2,
        color: p.text3,
        fontFamilyFallback: fontFallback,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: p.bg,
      canvasColor: p.bg,
      textTheme: textTheme,
      extensions: [p],
      splashFactory: InkSparkle.splashFactory,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
        },
      ),
      dividerTheme: DividerThemeData(
        color: p.line,
        thickness: 0.5,
        space: 0.5,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: p.bg,
        foregroundColor: p.text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        shadowColor: Colors.transparent,
        centerTitle: false,
        titleSpacing: 16,
        titleTextStyle: textTheme.titleLarge,
        iconTheme: IconThemeData(color: p.text, size: 22),
      ),
      cardTheme: CardThemeData(
        color: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
        ),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        showDragHandle: true,
        dragHandleColor: p.text3.withValues(alpha: 0.4),
        dragHandleSize: const Size(36, 4.5),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: p.primarySoft,
        elevation: 0,
        height: 64,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? p.primary : p.text3,
            size: 22,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? p.primary : p.text3,
            fontFamilyFallback: fontFallback,
          );
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surface2,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        hintStyle: textTheme.bodyMedium?.copyWith(color: p.text3),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.primary, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.err, width: 1.2),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.surface2,
        selectedColor: p.primarySoft,
        disabledColor: p.surface2.withValues(alpha: 0.5),
        labelStyle: textTheme.labelMedium?.copyWith(color: p.text),
        secondaryLabelStyle: textTheme.labelMedium?.copyWith(color: p.primary),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(JinhuanColors.radiusPill),
          side: BorderSide(color: p.line, width: 1),
        ),
        side: BorderSide(color: p.line, width: 1),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.primary,
          foregroundColor: p.primaryInk,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(JinhuanColors.radiusPill),
          ),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            fontFamilyFallback: fontFallback,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.text,
          side: BorderSide(color: p.line, width: 1.2),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(JinhuanColors.radiusPill),
          ),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            fontFamilyFallback: fontFallback,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.primary,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(JinhuanColors.radiusPill),
          ),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            fontFamilyFallback: fontFallback,
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: p.primary,
        foregroundColor: p.primaryInk,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: p.primary,
        unselectedLabelColor: p.text3,
        indicatorColor: p.primary,
        dividerColor: p.line,
        labelStyle: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          fontFamilyFallback: fontFallback,
        ),
        unselectedLabelStyle: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          fontFamilyFallback: fontFallback,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.isDark ? JinhuanColors.lightSurface : JinhuanColors.darkSurface,
        contentTextStyle: TextStyle(
          color: p.isDark ? JinhuanColors.lightText : JinhuanColors.darkText,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
          fontFamilyFallback: fontFallback,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(JinhuanColors.radiusPill),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return p.primaryInk;
          return p.text3;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return p.primary;
          return p.surface3;
        }),
      ),
    );
  }
}
