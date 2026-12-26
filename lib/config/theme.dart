import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Centralized typography system for ASCON Alumni.
/// - Display / Headings: Plus Jakarta Sans
/// - Body / UI / Chat: Inter
class AppFonts {
  static TextStyle display({
    TextStyle? textStyle,
    Color? color,
    Color? backgroundColor,
    double? fontSize,
    FontWeight? fontWeight,
    FontStyle? fontStyle,
    double? letterSpacing,
    double? wordSpacing,
    TextBaseline? textBaseline,
    double? height,
    Locale? locale,
    Paint? foreground,
    Paint? background,
    List<Shadow>? shadows,
    List<FontFeature>? fontFeatures,
    TextDecoration? decoration,
    Color? decorationColor,
    TextDecorationStyle? decorationStyle,
    double? decorationThickness,
  }) {
    // Plus Jakarta Sans supports weights up to 800 (ExtraBold)
    final FontWeight? normalizedWeight =
        fontWeight == FontWeight.w900 ? FontWeight.w800 : fontWeight;
    final double? effectiveSpacing =
        letterSpacing ?? ((fontSize != null && fontSize >= 20) ? -0.25 : null);

    return GoogleFonts.plusJakartaSans(
      textStyle: textStyle,
      color: color,
      backgroundColor: backgroundColor,
      fontSize: fontSize,
      fontWeight: normalizedWeight,
      fontStyle: fontStyle,
      letterSpacing: effectiveSpacing,
      wordSpacing: wordSpacing,
      textBaseline: textBaseline,
      height: height,
      locale: locale,
      foreground: foreground,
      background: background,
      shadows: shadows,
      fontFeatures: fontFeatures,
      decoration: decoration,
      decorationColor: decorationColor,
      decorationStyle: decorationStyle,
      decorationThickness: decorationThickness,
    );
  }

  static TextStyle body({
    TextStyle? textStyle,
    Color? color,
    Color? backgroundColor,
    double? fontSize,
    FontWeight? fontWeight,
    FontStyle? fontStyle,
    double? letterSpacing,
    double? wordSpacing,
    TextBaseline? textBaseline,
    double? height,
    Locale? locale,
    Paint? foreground,
    Paint? background,
    List<Shadow>? shadows,
    List<FontFeature>? fontFeatures,
    TextDecoration? decoration,
    Color? decorationColor,
    TextDecorationStyle? decorationStyle,
    double? decorationThickness,
  }) {
    return GoogleFonts.inter(
      textStyle: textStyle,
      color: color,
      backgroundColor: backgroundColor,
      fontSize: fontSize,
      fontWeight: fontWeight,
      fontStyle: fontStyle,
      letterSpacing: letterSpacing,
      wordSpacing: wordSpacing,
      textBaseline: textBaseline,
      height: height,
      locale: locale,
      foreground: foreground,
      background: background,
      shadows: shadows,
      fontFeatures: fontFeatures,
      decoration: decoration,
      decorationColor: decorationColor,
      decorationStyle: decorationStyle,
      decorationThickness: decorationThickness,
    );
  }

  /// Smart drop-in typography helper: uses Plus Jakarta Sans for headings/heavy emphasis
  /// and Inter for clean body copy, chat bubbles, metadata, and labels.
  static TextStyle text({
    TextStyle? textStyle,
    Color? color,
    Color? backgroundColor,
    double? fontSize,
    FontWeight? fontWeight,
    FontStyle? fontStyle,
    double? letterSpacing,
    double? wordSpacing,
    TextBaseline? textBaseline,
    double? height,
    Locale? locale,
    Paint? foreground,
    Paint? background,
    List<Shadow>? shadows,
    List<FontFeature>? fontFeatures,
    TextDecoration? decoration,
    Color? decorationColor,
    TextDecorationStyle? decorationStyle,
    double? decorationThickness,
  }) {
    final bool isHeading = (fontSize != null && fontSize >= 16) ||
        fontWeight == FontWeight.w800 ||
        fontWeight == FontWeight.w900;

    return isHeading
        ? display(
            textStyle: textStyle,
            color: color,
            backgroundColor: backgroundColor,
            fontSize: fontSize,
            fontWeight: fontWeight,
            fontStyle: fontStyle,
            letterSpacing: letterSpacing,
            wordSpacing: wordSpacing,
            textBaseline: textBaseline,
            height: height,
            locale: locale,
            foreground: foreground,
            background: background,
            shadows: shadows,
            fontFeatures: fontFeatures,
            decoration: decoration,
            decorationColor: decorationColor,
            decorationStyle: decorationStyle,
            decorationThickness: decorationThickness,
          )
        : body(
            textStyle: textStyle,
            color: color,
            backgroundColor: backgroundColor,
            fontSize: fontSize,
            fontWeight: fontWeight,
            fontStyle: fontStyle,
            letterSpacing: letterSpacing,
            wordSpacing: wordSpacing,
            textBaseline: textBaseline,
            height: height,
            locale: locale,
            foreground: foreground,
            background: background,
            shadows: shadows,
            fontFeatures: fontFeatures,
            decoration: decoration,
            decorationColor: decorationColor,
            decorationStyle: decorationStyle,
            decorationThickness: decorationThickness,
          );
  }
}

class AppTheme {
  // Brand Colors (Option A: Emerald + Slate & Fresh Mint)
  static const Color primaryGreen = Color(0xFF1B5E3A);
  static const Color deepEmerald = Color(0xFF14532D);
  static const Color accentMint = Color(0xFF10B981);
  static const Color slateInk = Color(0xFF0F172A);
  static const Color softSurface = Color(0xFFF1F5F9);
  static const Color coralAccent = Color(0xFFF43F5E);
  static const Color accentGold = accentMint;

  static TextTheme _buildTextTheme(Brightness brightness) {
    final bool isDark = brightness == Brightness.dark;
    final Color primaryText = isDark ? Colors.white : Colors.black87;
    final Color secondaryText = isDark ? Colors.grey : Colors.black54;

    final base = isDark
        ? ThemeData(brightness: Brightness.dark).textTheme
        : ThemeData(brightness: Brightness.light).textTheme;

    final bodyTheme = GoogleFonts.interTextTheme(base);
    final displayTheme = GoogleFonts.plusJakartaSansTextTheme(base);

    return bodyTheme.copyWith(
      displayLarge: displayTheme.displayLarge
          ?.copyWith(color: primaryText, fontWeight: FontWeight.w800),
      displayMedium: displayTheme.displayMedium
          ?.copyWith(color: primaryText, fontWeight: FontWeight.w800),
      displaySmall: displayTheme.displaySmall
          ?.copyWith(color: primaryText, fontWeight: FontWeight.w700),
      headlineLarge: displayTheme.headlineLarge
          ?.copyWith(color: primaryText, fontWeight: FontWeight.w800),
      headlineMedium: displayTheme.headlineMedium
          ?.copyWith(color: primaryText, fontWeight: FontWeight.w700),
      headlineSmall: displayTheme.headlineSmall
          ?.copyWith(color: primaryText, fontWeight: FontWeight.w700),
      titleLarge: displayTheme.titleLarge
          ?.copyWith(color: primaryText, fontWeight: FontWeight.w700),
      titleMedium: displayTheme.titleMedium
          ?.copyWith(color: primaryText, fontWeight: FontWeight.w600),
      titleSmall: displayTheme.titleSmall
          ?.copyWith(color: primaryText, fontWeight: FontWeight.w600),
      bodyLarge: bodyTheme.bodyLarge?.copyWith(color: primaryText),
      bodyMedium: bodyTheme.bodyMedium?.copyWith(color: secondaryText),
      bodySmall: bodyTheme.bodySmall?.copyWith(color: secondaryText),
      labelLarge: bodyTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
    );
  }

 // 🌞 LIGHT THEME
  static final ThemeData lightTheme = ThemeData(
    brightness: Brightness.light,
    primaryColor: primaryGreen,
    scaffoldBackgroundColor: const Color(0xFFF4F7F6),
    cardColor: Colors.white,
    dividerColor: const Color(0xFFE2E8F0),

    textSelectionTheme: TextSelectionThemeData(
      cursorColor: primaryGreen,
      selectionColor: primaryGreen.withValues(alpha: 0.3),
      selectionHandleColor: primaryGreen,
    ),

    appBarTheme: AppBarTheme(
      backgroundColor: primaryGreen,
      foregroundColor: Colors.white,
      elevation: 0,
      titleTextStyle: AppFonts.display(
        color: Colors.white,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
    ),

    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      hintStyle: TextStyle(color: Colors.grey[500]),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: primaryGreen, width: 1.5)),
    ),

    textTheme: _buildTextTheme(Brightness.light),

    iconTheme: const IconThemeData(color: primaryGreen),
    colorScheme: const ColorScheme.light(
      primary: primaryGreen,
      onPrimary: Colors.white,
      secondary: accentMint,
      onSecondary: Colors.white,
      surface: Colors.white,
      onSurface: slateInk,
      error: coralAccent,
      onError: Colors.white,
    ),
  );

  // 🌙 DARK THEME
  static final ThemeData darkTheme = ThemeData(
    brightness: Brightness.dark,
    primaryColor: primaryGreen,
    scaffoldBackgroundColor: const Color(0xFF0F1412),
    cardColor: const Color(0xFF18201D),
    dividerColor: const Color(0xFF26312D),

    textSelectionTheme: TextSelectionThemeData(
      cursorColor: accentMint,
      selectionColor: accentMint.withValues(alpha: 0.3),
      selectionHandleColor: accentMint,
    ),

    appBarTheme: AppBarTheme(
      backgroundColor: const Color(0xFF14452B),
      foregroundColor: Colors.white,
      elevation: 0,
      titleTextStyle: AppFonts.display(
        color: Colors.white,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
    ),

    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFF2C2C2C),
      hintStyle: TextStyle(color: Colors.grey[500]),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFF2E8B57), width: 1.5)),
    ),

    textTheme: _buildTextTheme(Brightness.dark),

    iconTheme: const IconThemeData(color: Color(0xFF81C784)),
    colorScheme: const ColorScheme.dark(
      primary: Color(0xFF2E8B57),
      onPrimary: Colors.white,
      secondary: accentMint,
      onSecondary: Colors.black87,
      surface: Color(0xFF18201D),
      onSurface: Colors.white,
      error: coralAccent,
      onError: Colors.white,
    ),
  );
}