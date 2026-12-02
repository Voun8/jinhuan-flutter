import 'package:flutter/material.dart';

/// Official Jinhuan (尽欢) Brand Kit v1 color tokens.
///
/// Covers:
/// - Warm Paper Light (default warm ivory paper + pine forest ink + apple accent)
/// - Deep Forest Dark (deep pine night + warm off-white ink + apple accent)
/// - Coral-Gold Red Packet (hand-drawn paper coral + hard comic offset shadow)
/// - Fish Valley Pixel-Wood (pixel signboard warm wood + sea + meadow)
/// - Guess Room, 5-tier Badge Rings, and Semantic Status colors.
abstract final class JinhuanColors {
  // ---------------------------------------------------------------------------
  // Apple iOS 26 Minimalist Light (Clean neutral canvas + pine forest accent)
  // ---------------------------------------------------------------------------
  static const Color lightBg = Color(0xFFF2F2F7);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurface2 = Color(0xFFEBEBF0);
  static const Color lightSurface3 = Color(0xFFE2E2E8);
  static const Color lightLine = Color(0x1F000000);
  static const Color lightText = Color(0xFF111815);
  static const Color lightText2 = Color(0xFF5A6560);
  static const Color lightText3 = Color(0xFF8E9792);
  static const Color lightPrimary = Color(0xFF1B6B4F);
  static const Color lightPrimaryInk = Color(0xFFFFFFFF);
  static const Color lightPrimarySoft = Color(0xFFE4F2EC);
  static const Color brandAccent = Color(0xFF8CC46B);

  // ---------------------------------------------------------------------------
  // Apple iOS 26 Minimalist Dark (True OLED black + elevated system dark cards)
  // ---------------------------------------------------------------------------
  static const Color darkBg = Color(0xFF000000);
  static const Color darkSurface = Color(0xFF1C1C1E);
  static const Color darkSurface2 = Color(0xFF2C2C2E);
  static const Color darkSurface3 = Color(0xFF3A3A3C);
  static const Color darkLine = Color(0x26FFFFFF);
  static const Color darkText = Color(0xFFF5F7F6);
  static const Color darkTextBright = Color(0xFFFFFFFF);
  static const Color darkText2 = Color(0xFFAEAEB2);
  static const Color darkText3 = Color(0xFF8E8E93);
  static const Color darkPrimary = Color(0xFF32D583);
  static const Color darkPrimaryInk = Color(0xFF082216);
  static const Color darkPrimarySoft = Color(0xFF163226);

  // ---------------------------------------------------------------------------
  // Semantic Status Colors
  // ---------------------------------------------------------------------------
  static const Color lightLike = Color(0xFFE5484D);
  static const Color lightLikeSoft = Color(0xFFFDECEB);
  static const Color darkLike = Color(0xFFFF6B6F);
  static const Color darkLikeSoft = Color(0xFF3A2224);

  static const Color lightGold = Color(0xFFB7791F);
  static const Color lightGoldSoft = Color(0xFFFBF1DF);
  static const Color darkGold = Color(0xFFE0A64A);
  static const Color darkGoldSoft = Color(0xFF33291A);

  static const Color lightOk = Color(0xFF1F8A5B);
  static const Color lightOkSoft = Color(0xFFE4F5EC);
  static const Color darkOk = Color(0xFF34D399);
  static const Color darkOkSoft = Color(0xFF1A382B);

  static const Color lightErr = Color(0xFFD93A2B);
  static const Color lightErrSoft = Color(0xFFFDECEB);
  static const Color darkErr = Color(0xFFFF6B6F);
  static const Color darkErrSoft = Color(0xFF3A2224);

  static const Color lightWarn = Color(0xFFD97706);
  static const Color lightWarnSoft = Color(0xFFFEF3C7);
  static const Color darkWarn = Color(0xFFFBBF24);
  static const Color darkWarnSoft = Color(0xFF362A14);

  static const Color lightInfo = Color(0xFF2563EB);
  static const Color lightInfoSoft = Color(0xFFDBEAFE);
  static const Color darkInfo = Color(0xFF60A5FA);
  static const Color darkInfoSoft = Color(0xFF1B2C42);

  // ---------------------------------------------------------------------------
  // Coral-Gold Red Packet Palette
  // ---------------------------------------------------------------------------
  static const Color redPacketCoral = Color(0xFFF29A85);
  static const Color redPacketCoralDeep = Color(0xFFE5816A);
  static const Color redPacketOpened = Color(0xFFF4DCC7);
  static const Color redPacketShadow = Color(0xFF663F37);
  static const Color redPacketGold = Color(0xFFFFE6B8);
  static const Color redPacketSeal = Color(0xFFFFF5DD);
  static const Color redPacketInk = Color(0xFF422F29);
  static const Color redPacketPaperLight = Color(0xFFFFF9EC);
  static const Color redPacketPaperDark = Color(0xFF25372F);
  static const Color redPacketCoinTop = Color(0xFFFFDF7D);
  static const Color redPacketCoinMid = Color(0xFFFFF1CA);
  static const Color redPacketCoinInk = Color(0xFF6C4018);

  // ---------------------------------------------------------------------------
  // Fish Valley Pixel-Wood Palette
  // ---------------------------------------------------------------------------
  static const Color valleyWood = Color(0xFFF2E2BF);
  static const Color valleyWoodDark = Color(0xFFE4CC9A);
  static const Color valleyBorder = Color(0xFF5A361F);
  static const Color valleyBorderSub = Color(0xFF8D6443);
  static const Color valleyInk = Color(0xFF3B2416);
  static const Color valleyCream = Color(0xFFFFF7E3);
  static const Color valleyGrass = Color(0xFF7BA05B);
  static const Color valleyWater = Color(0xFF4A8DB7);
  static const Color valleySeaDeep = Color(0xFF1F4C86);
  static const Color valleyConfirmTop = Color(0xFF5FB85A);
  static const Color valleyConfirmBottom = Color(0xFF3A854A);
  static const Color valleyEnergyTop = Color(0xFFFFE066);
  static const Color valleyEnergyBottom = Color(0xFFF2A91E);
  static const Color valleyLowEnergyTop = Color(0xFFFF8A7A);
  static const Color valleyLowEnergyBottom = Color(0xFFD9473A);

  // ---------------------------------------------------------------------------
  // Guess Room Palette
  // ---------------------------------------------------------------------------
  static const Color guessPaperLight = Color(0xFFF7FBF1);
  static const Color guessBorderLight = Color(0xFFC3DDC5);
  static const Color guessPrimaryLight = Color(0xFF347C67);
  static const Color guessHintBgLight = Color(0xFFFFF7E7);

  static const Color guessPaperDark = Color(0xFF21362F);
  static const Color guessBorderDark = Color(0xFF52705E);
  static const Color guessPrimaryDark = Color(0xFFA6DFC1);

  // ---------------------------------------------------------------------------
  // 5-Tier Badge Ring & Rainbow Gradients
  // ---------------------------------------------------------------------------
  static const List<Color> tier1Bronze = [
    Color(0xFFB45309),
    Color(0xFFF59E0B),
    Color(0xFF92400E),
  ];

  static const List<Color> tier2Silver = [
    Color(0xFF64748B),
    Color(0xFFF1F5F9),
    Color(0xFF94A3B8),
  ];

  static const List<Color> tier3Gold = [
    Color(0xFFB45309),
    Color(0xFFFDE047),
    Color(0xFFD97706),
    Color(0xFFFEF08A),
  ];

  static const List<Color> tier4Rainbow = [
    Color(0xFFF472B6),
    Color(0xFFFBBF24),
    Color(0xFF34D399),
    Color(0xFF60A5FA),
    Color(0xFFA78BFA),
    Color(0xFFF472B6),
  ];

  static const List<Color> tier5Legend = [
    Color(0xFFFF5E8A),
    Color(0xFFFFD166),
    Color(0xFF4ADE80),
    Color(0xFF38BDF8),
    Color(0xFFC084FC),
    Color(0xFFFFD166),
    Color(0xFFFF5E8A),
  ];

  /// Fancy username default light-theme rainbow (high contrast on Warm Paper).
  static const List<Color> fancyRainbowLight = [
    Color(0xFFD6336C),
    Color(0xFFD97706),
    Color(0xFF15803D),
    Color(0xFF0284C7),
    Color(0xFF7C3AED),
  ];

  /// Fancy username default dark-theme rainbow (luminous on Deep Forest).
  static const List<Color> fancyRainbowDark = [
    Color(0xFFFF85B3),
    Color(0xFFFDE047),
    Color(0xFF6EE7B7),
    Color(0xFF7DD3FC),
    Color(0xFFD8B4FE),
  ];

  // ---------------------------------------------------------------------------
  // Radii & Shadow Presets
  // ---------------------------------------------------------------------------
  static const double radiusCard = 16;
  static const double radiusSm = 10;
  static const double radiusPill = 999;

  static const BoxShadow cardShadowLight = BoxShadow(
    color: Color(0x0D17201B),
    blurRadius: 16,
    offset: Offset(0, 4),
  );

  static const BoxShadow cardShadowDark = BoxShadow(
    color: Color(0x33050C08),
    blurRadius: 16,
    offset: Offset(0, 4),
  );

  static const BoxShadow hardComicShadow = BoxShadow(
    color: redPacketShadow,
    blurRadius: 0,
    offset: Offset(2, 3),
  );
}
