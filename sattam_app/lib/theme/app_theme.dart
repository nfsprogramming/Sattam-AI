import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

// ─────────────────────────────────────────────────────
// SattamColors — named color tokens resolved by theme
// ─────────────────────────────────────────────────────

class SattamColors {
  // Base
  final Color bgBase;
  final Color bgDeep;
  final Color surface;
  final Color surfaceContainer;
  final Color surfaceContainerHigh;
  final Color surfaceContainerHighest;
  final Color surfaceBright;

  // Brand
  final Color primary;
  final Color primaryContainer;
  final Color primaryFixed;
  final Color primaryFixedDim;

  // Secondary
  final Color secondary;
  final Color secondaryContainer;

  // Tertiary
  final Color tertiary;

  // Semantic
  final Color sosRed;
  final Color rtiCyan;
  final Color evidencePurple;

  // Text
  final Color textPrimary;
  final Color textOnSurface;
  final Color textOnSurfaceVariant;
  final Color textMuted;
  final Color textDisabled;

  // Borders
  final Color borderStrong;
  final Color borderSubtle;
  final Color outlineVariant;

  // Glass
  final Color glassPanel;

  const SattamColors({
    required this.bgBase,
    required this.bgDeep,
    required this.surface,
    required this.surfaceContainer,
    required this.surfaceContainerHigh,
    required this.surfaceContainerHighest,
    required this.surfaceBright,
    required this.primary,
    required this.primaryContainer,
    required this.primaryFixed,
    required this.primaryFixedDim,
    required this.secondary,
    required this.secondaryContainer,
    required this.tertiary,
    required this.sosRed,
    required this.rtiCyan,
    required this.evidencePurple,
    required this.textPrimary,
    required this.textOnSurface,
    required this.textOnSurfaceVariant,
    required this.textMuted,
    required this.textDisabled,
    required this.borderStrong,
    required this.borderSubtle,
    required this.outlineVariant,
    required this.glassPanel,
  });

  // ──── Dark palette (Apple Pure Black) ────
  static const dark = SattamColors(
    bgBase: Color(0xFF14080C),
    bgDeep: Color(0xFF14080C),
    surface: Color(0xFF231016),
    surfaceContainer: Color(0xFF2F171F),
    surfaceContainerHigh: Color(0xFF3D202A),
    surfaceContainerHighest: Color(0xFF4A2834),
    surfaceBright: Color(0xFF2F171F),
    primary: Color(0xFFC25A76),
    primaryContainer: Color(0xFF8E2C48),
    primaryFixed: Color(0xFFD9B56A),
    primaryFixedDim: Color(0xFFC25A76),
    secondary: Color(0xFFD9B56A),
    secondaryContainer: Color(0xFFD9B56A),
    tertiary: Color(0xFFD9B56A),
    sosRed: Color(0xFFFF6B5E),
    rtiCyan: Color(0xFFD9B56A),
    evidencePurple: Color(0xFFC98AA0),
    textPrimary: Color(0xFFFBF3E6),
    textOnSurface: Color(0xFFF1E6D8),
    textOnSurfaceVariant: Color(0xFFE0D0C8),
    textMuted: Color(0xFFB39CA2),
    textDisabled: Color(0xFF5A3A44),
    borderStrong: Color(0xFF4A2A34),
    borderSubtle: Color(0xFF3A2029),
    outlineVariant: Color(0xFF4A2A34),
    glassPanel: Color(0x99000000),
  );

  // ──── Light palette (Apple-inspired light) ────
  static const light = SattamColors(
    bgBase: Color(0xFFF8F3EC),
    bgDeep: Color(0xFFFFFFFF),
    surface: Color(0xFFFFFFFF),
    surfaceContainer: Color(0xFFF1E9DE),
    surfaceContainerHigh: Color(0xFFE8DCCB),
    surfaceContainerHighest: Color(0xFFDDCDB8),
    surfaceBright: Color(0xFFFFFFFF),
    primary: Color(0xFF4E1426),
    primaryContainer: Color(0xFF4E1426),
    primaryFixed: Color(0xFF8A641F),
    primaryFixedDim: Color(0xFF4E1426),
    secondary: Color(0xFF8A641F),
    secondaryContainer: Color(0xFFD9B56A),
    tertiary: Color(0xFF8A641F),
    sosRed: Color(0xFFC62828),
    rtiCyan: Color(0xFF8A641F),
    evidencePurple: Color(0xFF7A2C45),
    textPrimary: Color(0xFF35101C),
    textOnSurface: Color(0xFF45202B),
    textOnSurfaceVariant: Color(0xFF5C3A45),
    textMuted: Color(0xFF7A646A),
    textDisabled: Color(0xFFC4B4B6),
    borderStrong: Color(0xFFD5C4AE),
    borderSubtle: Color(0xFFEDE3D4),
    outlineVariant: Color(0xFFD5C4AE),
    glassPanel: Color(0xCCFFFFFF),
  );
}

// ─────────────────────────────────────────────────────
// BuildContext extension — makes context.colors work
// ─────────────────────────────────────────────────────

extension SattamColorsExtension on BuildContext {
  SattamColors get colors {
    final brightness = Theme.of(this).brightness;
    return brightness == Brightness.dark
        ? SattamColors.dark
        : SattamColors.light;
  }
}

// ─────────────────────────────────────────────────────
// Legacy static accessors (for any remaining AppColors.* usage)
// ─────────────────────────────────────────────────────

class AppColors {
  // Base (Apple Pure Black & Greys)
  static const bgBase = Color(0xFF14080C);
  static const bgDeep = Color(0xFF14080C);
  static const surface = Color(0xFF231016);
  static const surfaceContainer = Color(0xFF2F171F);
  static const surfaceContainerHigh = Color(0xFF3D202A);
  static const surfaceContainerHighest = Color(0xFF4A2834);
  static const surfaceBright = Color(0xFF2F171F);

  // Brand (Apple Blue)
  static const primary = Color(0xFFC25A76);
  static const primaryContainer = Color(0xFF8E2C48);
  static const primaryFixed = Color(0xFFD9B56A);
  static const primaryFixedDim = Color(0xFFC25A76);

  // Secondary (Apple Orange)
  static const secondary = Color(0xFFD9B56A);
  static const secondaryContainer = Color(0xFFD9B56A);

  // Tertiary (Apple Green)
  static const tertiary = Color(0xFFD9B56A);

  // Semantic
  static const sosRed = Color(0xFFFF6B5E);
  static const rtiCyan = Color(0xFFD9B56A);
  static const evidencePurple = Color(0xFFC98AA0);

  // Text
  static const textPrimary = Color(0xFFFBF3E6);
  static const textOnSurface = Color(0xFFF1E6D8);
  static const textOnSurfaceVariant = Color(0xFFE0D0C8);
  static const textMuted = Color(0xFFB39CA2);
  static const textDisabled = Color(0xFF5A3A44);

  // Borders
  static const borderStrong = Color(0xFF4A2A34);
  static const borderSubtle = Color(0xFF3A2029);
  static const outlineVariant = Color(0xFF4A2A34);

  // Glass
  static const glassPanel = Color(0x99000000); // Semi-transparent black
}

// ─────────────────────────────────────────────────────
// ThemeData factories
// ─────────────────────────────────────────────────────

class AppTheme {
  static const burgundy = Color(0xFF4E1426);
  static const gold = Color(0xFFD9B56A);
  static const plum = Color(0xFF65203A);
  static const ivory = Color(0xFFFBF3E6);
  static const radiusSmall = 12.0;
  static const radiusCard = 28.0;

  /// The one text style used across the app, with serif fallbacks for Indian scripts.
  static TextStyle font({TextStyle? textStyle, Color? color, double? fontSize,
      FontWeight? fontWeight, FontStyle? fontStyle, double? height,
      double? letterSpacing, TextDecoration? decoration}) {
    return GoogleFonts.notoSerif(textStyle: textStyle, color: color, fontSize: fontSize,
            fontWeight: fontWeight, fontStyle: fontStyle, height: height,
            letterSpacing: letterSpacing, decoration: decoration)
        .copyWith(fontFamilyFallback: [
      GoogleFonts.notoSerifTamil().fontFamily!,
      GoogleFonts.notoSerifDevanagari().fontFamily!,
      GoogleFonts.notoSerifTelugu().fontFamily!,
      GoogleFonts.notoSerifBengali().fontFamily!,
    ]);
  }

  static final _appBar = AppBarTheme(
    backgroundColor: burgundy,
    foregroundColor: ivory,
    systemOverlayStyle: SystemUiOverlayStyle.light,
    elevation: 0,
    scrolledUnderElevation: 0,
    surfaceTintColor: Colors.transparent,
    titleTextStyle: font(color: ivory, fontSize: 20, fontWeight: FontWeight.w700),
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(bottomLeft: Radius.circular(32))),
  );

  static ThemeData get darkTheme {
    final c = SattamColors.dark;
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: c.bgBase,
      appBarTheme: _appBar,
      colorScheme: ColorScheme.dark(
        primary: c.primaryContainer,
        secondary: c.secondary,
        surface: c.surface,
      ),
      textTheme: GoogleFonts.notoSerifTextTheme(
        ThemeData.dark().textTheme,
      ).copyWith(
        displayLarge: font(
          color: c.textPrimary,
          fontSize: 40,
          height: 1.1,
          fontWeight: FontWeight.w600,
        ),
        headlineLarge: font(
          color: c.textPrimary,
          fontSize: 28,
          height: 1.2,
          fontWeight: FontWeight.w600,
        ),
        headlineMedium: font(
          color: c.textPrimary,
          fontSize: 22,
          height: 1.2,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: font(
          color: c.textOnSurface,
          fontSize: 16,
          height: 1.6,
        ),
        bodyMedium: font(
          color: c.textOnSurface,
          fontSize: 14,
          height: 1.6,
        ),
        bodySmall: font(
          color: c.textMuted,
          fontSize: 13,
          height: 1.5,
        ),
        labelSmall: font(
          color: c.textMuted,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.05,
        ),
      ),
    );
  }

  static ThemeData get lightTheme {
    final c = SattamColors.light;
    return ThemeData(
      brightness: Brightness.light,
      scaffoldBackgroundColor: c.bgBase,
      appBarTheme: _appBar,
      colorScheme: ColorScheme.light(
        primary: c.primaryContainer,
        secondary: c.secondary,
        surface: c.surface,
      ),
      textTheme: GoogleFonts.notoSerifTextTheme(
        ThemeData.light().textTheme,
      ).copyWith(
        displayLarge: font(
          color: c.textPrimary,
          fontSize: 40,
          height: 1.1,
          fontWeight: FontWeight.w600,
        ),
        headlineLarge: font(
          color: c.textPrimary,
          fontSize: 28,
          height: 1.2,
          fontWeight: FontWeight.w600,
        ),
        headlineMedium: font(
          color: c.textPrimary,
          fontSize: 22,
          height: 1.2,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: font(
          color: c.textOnSurface,
          fontSize: 16,
          height: 1.6,
        ),
        bodyMedium: font(
          color: c.textOnSurface,
          fontSize: 14,
          height: 1.6,
        ),
        bodySmall: font(
          color: c.textMuted,
          fontSize: 13,
          height: 1.5,
        ),
        labelSmall: font(
          color: c.textMuted,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.05,
        ),
      ),
    );
  }
}
