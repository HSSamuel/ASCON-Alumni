import 'package:flutter/material.dart';

/// Centralized native system typography for ASCON Alumni.
/// Uses the OS default UI font (Roboto on Android, SF Pro on iOS, system-ui on Web)
/// with LinkedIn-inspired editorial sizing (20 / 16 / 14 / 12) and contrast.
class AppFonts {
  static TextStyle _buildNative({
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
    final style = TextStyle(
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
    return textStyle != null ? textStyle.merge(style) : style;
  }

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
    final FontWeight? normalizedWeight =
        fontWeight == FontWeight.w900 ? FontWeight.w800 : fontWeight;
    final double? effectiveSpacing = letterSpacing ??
        ((fontSize != null && fontSize >= 20)
            ? -0.25
            : ((fontSize != null && fontSize >= 16) ? -0.1 : null));

    return _buildNative(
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
    return _buildNative(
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

  // Standardized editorial presets (LinkedIn-style scale)
  static TextStyle sectionTitle({Color? color}) => display(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        height: 1.25,
        color: color,
      );

  static TextStyle cardTitle({Color? color}) => display(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 1.30,
        color: color,
      );

  static TextStyle bodyCopy({Color? color, FontWeight? fontWeight}) => body(
        fontSize: 14,
        fontWeight: fontWeight ?? FontWeight.w400,
        height: 1.5,
        color: color,
      );

  static TextStyle meta({Color? color, FontWeight? fontWeight}) => body(
        fontSize: 12,
        fontWeight: fontWeight ?? FontWeight.w400,
        height: 1.35,
        color: color,
      );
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
    final Color primaryText =
        isDark ? const Color(0xFFF3F4F6) : const Color(0xFF191919);
    final Color secondaryText =
        isDark ? const Color(0xFF9CA3AF) : const Color(0xFF666666);

    final base = isDark
        ? ThemeData(brightness: Brightness.dark).textTheme
        : ThemeData(brightness: Brightness.light).textTheme;

    return base.copyWith(
      displayLarge: base.displayLarge
          ?.copyWith(color: primaryText, fontWeight: FontWeight.w700),
      displayMedium: base.displayMedium
          ?.copyWith(color: primaryText, fontWeight: FontWeight.w700),
      displaySmall: base.displaySmall
          ?.copyWith(color: primaryText, fontWeight: FontWeight.w700),
      headlineLarge: base.headlineLarge
          ?.copyWith(color: primaryText, fontWeight: FontWeight.w700),
      headlineMedium: base.headlineMedium
          ?.copyWith(color: primaryText, fontWeight: FontWeight.w700),
      headlineSmall: base.headlineSmall?.copyWith(
        color: primaryText,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        height: 1.25,
      ),
      titleLarge: base.titleLarge?.copyWith(
        color: primaryText,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        height: 1.25,
      ),
      titleMedium: base.titleMedium?.copyWith(
        color: primaryText,
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 1.30,
      ),
      titleSmall: base.titleSmall?.copyWith(
        color: primaryText,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.35,
      ),
      bodyLarge: base.bodyLarge?.copyWith(
        color: primaryText,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.43,
      ),
      bodyMedium: base.bodyMedium?.copyWith(
        color: secondaryText,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.43,
      ),
      bodySmall: base.bodySmall?.copyWith(
        color: secondaryText,
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 1.35,
      ),
      labelLarge: base.labelLarge?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.25,
      ),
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
      selectionColor: accentMint.withValues(alpha: 0.26),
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

    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return Colors.grey.shade300;
        if (states.contains(WidgetState.selected)) return Colors.white;
        return const Color(0xFF64748B);
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return Colors.grey.shade200;
        if (states.contains(WidgetState.selected)) return primaryGreen;
        return const Color(0xFFE2E8F0);
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return Colors.transparent;
        return const Color(0xFFCBD5E1);
      }),
    ),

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
      cursorColor: const Color(0xFF34D399),
      selectionColor: const Color(0xFF34D399).withValues(alpha: 0.30),
      selectionHandleColor: const Color(0xFF34D399),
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

    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return Colors.grey.shade700;
        if (states.contains(WidgetState.selected)) return Colors.white;
        return const Color(0xFF94A3B8);
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return Colors.grey.shade800;
        if (states.contains(WidgetState.selected)) {
          return const Color(0xFF2E8B57);
        }
        return const Color(0xFF26312D);
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return Colors.transparent;
        return const Color(0xFF3F4E48);
      }),
    ),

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