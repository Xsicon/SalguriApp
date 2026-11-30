import 'dart:ui';

class AppColors {
  AppColors._();

  // Background, card, text and border colours follow the theme. They are
  // read as plain static values in many places with no BuildContext, so the
  // app keeps [_dark] in step with the theme (main.dart, on every rebuild
  // the theme change already causes), as the business app does.
  static bool _dark = false;
  static void syncBrightness(bool isDark) => _dark = isDark;
  static bool get isDark => _dark;

  // The fixed light and dark values, for the theme definitions themselves.
  static const Color lightSurface = Color(0xFFF8FAFC);
  static const Color lightTextPrimary = Color(0xFF0F172A);
  static const Color lightTextMuted = Color(0xFF94A3B8);
  static const Color lightBorder = Color(0xFFE2E8F0);
  static const Color lightDivider = Color(0xFFF1F5F9);
  static const Color darkSurface = Color(0xFF0F172A);
  static const Color darkCard = Color(0xFF1E293B);

  // ─── Primary Palette ────────────────────────────────────────────────────────
  static const Color primary = Color(0xFF2563EB);       // Blue
  static const Color primaryDark = Color(0xFF1D4ED8);    // Darker blue
  static const Color primaryLight = Color(0xFF93C5FD);   // Light blue
  static Color get primarySoft => _dark ? const Color(0xFF1E3A5F) : const Color(0xFFDBEAFE); // Very soft blue

  // ─── Accent ─────────────────────────────────────────────────────────────────
  static const Color accent = Color(0xFFF59E0B);         // Warm Gold
  static const Color accentLight = Color(0xFFFDE68A);    // Light gold
  static Color get accentSoft => _dark ? const Color(0xFF3F2E0A) : const Color(0xFFFEF3C7); // Very soft gold

  // ─── Neutrals ───────────────────────────────────────────────────────────────
  static const Color white = Color(0xFFFFFFFF);
  static const Color black = Color(0xFF000000);
  static Color get surface => _dark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC); // Cool white
  static Color get cardBg => _dark ? const Color(0xFF1E293B) : const Color(0xFFFFFFFF);
  static Color get textPrimary => _dark ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A); // Dark slate
  static Color get textSecondary => _dark ? const Color(0xFFCBD5E1) : const Color(0xFF64748B); // Muted slate
  static Color get textMuted => _dark ? const Color(0xFF94A3B8) : const Color(0xFF94A3B8); // Light slate
  static Color get border => _dark ? const Color(0xFF334155) : const Color(0xFFE2E8F0); // Subtle border
  static Color get divider => _dark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9); // Very subtle divider

  // ─── Status ─────────────────────────────────────────────────────────────────
  static const Color success = Color(0xFF22C55E);
  static Color get successSoft => _dark ? const Color(0xFF0B3B24) : const Color(0xFFDCFCE7);
  static const Color error = Color(0xFFEF4444);
  static Color get errorSoft => _dark ? const Color(0xFF4A1515) : const Color(0xFFFEE2E2);
  static const Color warning = Color(0xFFF59E0B);
  static Color get warningSoft => _dark ? const Color(0xFF3F2E0A) : const Color(0xFFFEF3C7);

  // ─── Glass Effect ───────────────────────────────────────────────────────────
  static Color get glassBg => _dark ? const Color(0xCC1E293B) : const Color(0xCCFFFFFF); // 80% white
  static const Color glassBorder = Color(0x33FFFFFF);     // 20% white
  static const Color glassShadow = Color(0x0A0F172A);    // Very subtle shadow

  // White opacity variants
  static const Color white10 = Color(0x1AFFFFFF);
  static const Color white20 = Color(0x33FFFFFF);
  static const Color white40 = Color(0x66FFFFFF);
  static const Color white50 = Color(0x80FFFFFF);
  static const Color white60 = Color(0x99FFFFFF);
  static const Color white90 = Color(0xE6FFFFFF);
}
