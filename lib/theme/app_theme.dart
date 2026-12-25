import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Dark Automotive Glassmorphism design tokens matching the LaneGuard reference UI.
class AppColors {
  AppColors._();

  static const Color background = Color(0xFF0B1116);
  static const Color backgroundTop = Color(0xFF131D26);
  static const Color onBackground = Color(0xFFF8FAFC);

  static const Color surface = Color(0xFF151F29);
  static const Color surfaceDim = Color(0xFF101820);
  static const Color surfaceContainerLow = Color(0xFF182430);
  static const Color surfaceContainer = Color(0xFF1B2734);
  static const Color surfaceContainerHigh = Color(0xFF233242);

  static const Color onSurface = Color(0xFFF8FAFC);
  static const Color onSurfaceVariant = Color(0xFF94A3B8);
  static const Color outline = Color(0xFF475569);
  static const Color outlineVariant = Color(0xFF263442);

  static const Color primary = Color(0xFF58E877);
  static const Color primaryBright = Color(0xFF98F9A8);
  static const Color onPrimary = Color(0xFF071A0C);
  static const Color primaryContainer = Color(0xFF153422);
  static const Color onPrimaryContainer = Color(0xFF6EF08B);

  static const Color warning = Color(0xFFF5B73B);
  static const Color onWarning = Color(0xFF241600);
  static const Color warningContainer = Color(0xFF332611);
  static const Color onWarningContainer = Color(0xFFF7C96B);

  static const Color error = Color(0xFFF05A5A);
  static const Color onError = Color(0xFFFFFFFF);
  static const Color errorContainer = Color(0xFF38171B);
  static const Color onErrorContainer = Color(0xFFFCA5A5);

  static const Color inverseSurface = Color(0xFF58E877);
  static const Color inverseOnSurface = Color(0xFF071A0C);
}

class AppSpacing {
  AppSpacing._();

  static const double gutterXs = 4;
  static const double gutterSm = 8;
  static const double gutterMd = 16;
  static const double gutterLg = 24;
  static const double gutterXl = 32;
  static const double section = 24;
  static const double pageMargin = 16;
}

class AppRadius {
  AppRadius._();

  static const double sm = 4;
  static const double base = 8;
  static const double md = 12;
  static const double lg = 18;
  static const double xl = 22;
  static const double full = 9999;
}

class AppTypography {
  AppTypography._();

  static TextStyle _inter({
    required double fontSize,
    required FontWeight fontWeight,
    required double lineHeight,
    required double letterSpacing,
    Color? color,
    bool tabularNums = false,
  }) {
    return GoogleFonts.inter(
      fontSize: fontSize,
      fontWeight: fontWeight,
      height: lineHeight / fontSize,
      letterSpacing: letterSpacing,
      color: color,
      fontFeatures: tabularNums ? const [FontFeature.tabularFigures()] : null,
    );
  }

  static TextStyle displayLg({Color? color, bool tabularNums = false}) =>
      _inter(
        fontSize: 32,
        fontWeight: FontWeight.w600,
        lineHeight: 38,
        letterSpacing: -0.5,
        color: color,
        tabularNums: tabularNums,
      );

  static TextStyle headlineLg({Color? color, bool tabularNums = false}) =>
      _inter(
        fontSize: 24,
        fontWeight: FontWeight.w600,
        lineHeight: 30,
        letterSpacing: -0.25,
        color: color,
        tabularNums: tabularNums,
      );

  static TextStyle headlineMd({Color? color, bool tabularNums = false}) =>
      _inter(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        lineHeight: 26,
        letterSpacing: -0.15,
        color: color,
        tabularNums: tabularNums,
      );

  static TextStyle titleLg({Color? color, bool tabularNums = false}) => _inter(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    lineHeight: 24,
    letterSpacing: 0,
    color: color,
    tabularNums: tabularNums,
  );

  static TextStyle titleMd({Color? color, bool tabularNums = false}) => _inter(
    fontSize: 16,
    fontWeight: FontWeight.w500,
    lineHeight: 22,
    letterSpacing: 0,
    color: color,
    tabularNums: tabularNums,
  );

  static TextStyle bodyLg({Color? color, bool tabularNums = false}) => _inter(
    fontSize: 16,
    fontWeight: FontWeight.w400,
    lineHeight: 24,
    letterSpacing: 0,
    color: color,
    tabularNums: tabularNums,
  );

  static TextStyle bodyMd({Color? color, bool tabularNums = false}) => _inter(
    fontSize: 13.5,
    fontWeight: FontWeight.w400,
    lineHeight: 19,
    letterSpacing: 0,
    color: color,
    tabularNums: tabularNums,
  );

  static TextStyle labelLg({Color? color, bool tabularNums = false}) => _inter(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    lineHeight: 20,
    letterSpacing: 0.1,
    color: color,
    tabularNums: tabularNums,
  );

  static TextStyle labelMd({Color? color, bool tabularNums = false}) => _inter(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    lineHeight: 16,
    letterSpacing: 0.2,
    color: color,
    tabularNums: tabularNums,
  );

  static TextStyle labelSm({Color? color, bool tabularNums = false}) => _inter(
    fontSize: 11,
    fontWeight: FontWeight.w500,
    lineHeight: 14,
    letterSpacing: 0.3,
    color: color,
    tabularNums: tabularNums,
  );
}

ThemeData buildAppTheme() {
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: AppColors.background,
    colorScheme: const ColorScheme.dark(
      primary: AppColors.primary,
      onPrimary: AppColors.onPrimary,
      primaryContainer: AppColors.primaryContainer,
      onPrimaryContainer: AppColors.onPrimaryContainer,
      surface: AppColors.surface,
      onSurface: AppColors.onSurface,
      onSurfaceVariant: AppColors.onSurfaceVariant,
      error: AppColors.error,
      onError: AppColors.onError,
      errorContainer: AppColors.errorContainer,
      onErrorContainer: AppColors.onErrorContainer,
      outline: AppColors.outline,
      outlineVariant: AppColors.outlineVariant,
      inverseSurface: AppColors.inverseSurface,
      onInverseSurface: AppColors.inverseOnSurface,
    ),
  );
}
