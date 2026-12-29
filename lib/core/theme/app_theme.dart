import 'package:material_ui/material_ui.dart';
import 'app_colors.dart';

/// Light & Dark themes for HisabMate — R1 Interactive Mobile UI Prototype
/// (`#F6F7FA` light / `#0D0E12` dark canvas, `24px`/`28px` rounded cards,
/// `#141519` obsidian pills, `#7B72F7`–`#9087FF` indigo accents, and
/// `Plus Jakarta Sans` typography with safe sans-serif fallbacks).
class AppTheme {
  const AppTheme._();

  static const String fontFamily = 'Plus Jakarta Sans';
  static const List<String> fontFamilyFallback = <String>[
    'Inter',
    'Roboto',
    'sans-serif',
  ];

  // Preserves native iOS/macOS swipe-back defaults from PageTransitionsTheme
  // without referencing Material's deprecated CupertinoPageTransitionsBuilder.
  static final PageTransitionsTheme _pageTransitionsTheme =
      PageTransitionsTheme(
    builders: <TargetPlatform, PageTransitionsBuilder>{
      ...const PageTransitionsTheme().builders,
      TargetPlatform.android: const PredictiveBackPageTransitionsBuilder(),
      TargetPlatform.linux: const FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.windows: const FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.fuchsia: const FadeForwardsPageTransitionsBuilder(),
    },
  );

  static TextStyle textStyle({
    Color? color,
    double? fontSize,
    FontWeight? fontWeight,
    double? letterSpacing,
    double? height,
    List<FontFeature>? fontFeatures,
  }) {
    return TextStyle(
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      color: color,
      fontSize: fontSize,
      fontWeight: fontWeight,
      letterSpacing: letterSpacing,
      height: height,
      fontFeatures: fontFeatures,
    );
  }

  static TextTheme _buildTextTheme(Brightness brightness) {
    final base = brightness == Brightness.light
        ? Typography.material2021().black
        : Typography.material2021().white;
    final inkPrimary =
        brightness == Brightness.light ? AppColors.lightInkPrimary : Colors.white;
    final inkSecondary = brightness == Brightness.light
        ? AppColors.lightInkSecondary
        : const Color(0xFFA1A7B5);

    TextStyle applyBase(TextStyle? style, {Color? color}) {
      return (style ?? const TextStyle()).copyWith(
        fontFamily: fontFamily,
        fontFamilyFallback: fontFamilyFallback,
        color: color,
      );
    }

    return base.copyWith(
      displayLarge: applyBase(
        base.displayLarge?.copyWith(fontWeight: FontWeight.w800),
        color: inkPrimary,
      ),
      displayMedium: applyBase(
        base.displayMedium?.copyWith(fontWeight: FontWeight.w800),
        color: inkPrimary,
      ),
      displaySmall: applyBase(
        base.displaySmall?.copyWith(fontWeight: FontWeight.w800),
        color: inkPrimary,
      ),
      headlineLarge: applyBase(
        base.headlineLarge?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -0.6,
        ),
        color: inkPrimary,
      ),
      headlineMedium: applyBase(
        base.headlineMedium?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
        color: inkPrimary,
      ),
      headlineSmall: applyBase(
        base.headlineSmall?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.35,
        ),
        color: inkPrimary,
      ),
      titleLarge: applyBase(
        base.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        color: inkPrimary,
      ),
      titleMedium: applyBase(
        base.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
        color: inkPrimary,
      ),
      titleSmall: applyBase(
        base.titleSmall?.copyWith(fontWeight: FontWeight.w600),
        color: inkPrimary,
      ),
      bodyLarge: applyBase(
        base.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
        color: inkPrimary,
      ),
      bodyMedium: applyBase(
        base.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
        color: inkPrimary,
      ),
      bodySmall: applyBase(
        base.bodySmall?.copyWith(fontWeight: FontWeight.w500),
        color: inkSecondary,
      ),
      labelLarge: applyBase(
        base.labelLarge?.copyWith(fontWeight: FontWeight.w600),
        color: inkPrimary,
      ),
      labelMedium: applyBase(
        base.labelMedium?.copyWith(fontWeight: FontWeight.w600),
        color: inkSecondary,
      ),
      labelSmall: applyBase(
        base.labelSmall?.copyWith(fontWeight: FontWeight.w600),
        color: inkSecondary,
      ),
    );
  }

  static ThemeData get light {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppColors.primarySeed,
      brightness: Brightness.light,
      primary: AppColors.indigoStart,
      onPrimary: Colors.white,
      primaryContainer: AppColors.primaryContainerLight,
      onPrimaryContainer: AppColors.onPrimaryContainerLight,
      secondary: AppColors.obsidian,
      onSecondary: Colors.white,
      secondaryContainer: AppColors.secondaryContainerLight,
      onSecondaryContainer: AppColors.onSecondaryContainerLight,
      tertiary: AppColors.tertiaryLight,
      tertiaryContainer: AppColors.tertiaryContainerLight,
      onTertiaryContainer: AppColors.onTertiaryContainerLight,
      error: AppColors.coralNegative,
      surface: AppColors.lightSurface,
      onSurface: AppColors.lightInkPrimary,
      onSurfaceVariant: AppColors.lightInkSecondary,
      surfaceContainerHighest: AppColors.lightSurfaceContainerHigh,
      outlineVariant: AppColors.lightHairlineBorder,
    );

    final lightTextTheme = _buildTextTheme(Brightness.light);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      textTheme: lightTextTheme,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.lightCanvas,
      pageTransitionsTheme: _pageTransitionsTheme,
      dividerTheme: const DividerThemeData(
        color: AppColors.lightHairlineBorder,
        thickness: 1,
        space: 1,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.lightCanvas,
        surfaceTintColor: Colors.transparent,
        foregroundColor: AppColors.lightInkPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textStyle(
          color: AppColors.lightInkPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.lightSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(
            color: AppColors.lightHairlineBorder,
            width: 1,
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.obsidian,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 64,
        indicatorColor: AppColors.lightSurface,
        indicatorShape: const StadiumBorder(),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 21,
            color: selected
                ? AppColors.obsidian
                : Colors.white.withAlpha(185),
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return textStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            color: selected
                ? AppColors.obsidian
                : Colors.white.withAlpha(185),
          );
        }),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppColors.obsidian,
        foregroundColor: Colors.white,
        elevation: 2,
        highlightElevation: 4,
        shape: const StadiumBorder(),
        extendedTextStyle: textStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.obsidian,
          foregroundColor: Colors.white,
          shape: const StadiumBorder(),
          textStyle: textStyle(
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.indigoStart,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: const StadiumBorder(),
          textStyle: textStyle(
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.lightInkPrimary,
          side: const BorderSide(color: AppColors.lightHairlineBorder),
          shape: const StadiumBorder(),
          textStyle: textStyle(
            fontWeight: FontWeight.w600,
            fontSize: 13.5,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          textStyle: textStyle(
            fontWeight: FontWeight.w600,
            fontSize: 13.5,
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          textStyle: WidgetStatePropertyAll(
            textStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          shape: const WidgetStatePropertyAll(StadiumBorder()),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.lightSurface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.obsidian,
        contentTextStyle: textStyle(
          color: Colors.white,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
        actionTextColor: AppColors.apricot,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.lightSurfaceContainer,
        selectedColor: AppColors.obsidian,
        secondarySelectedColor: AppColors.obsidian,
        side: const BorderSide(color: Colors.transparent),
        shape: const StadiumBorder(),
        labelStyle: textStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: AppColors.lightInkPrimary,
        ),
        secondaryLabelStyle: textStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.lightSurfaceContainer,
        labelStyle: textStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: AppColors.lightInkSecondary,
        ),
        hintStyle: textStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
          color: AppColors.lightMutedForeground,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 13,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.lightHairlineBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.lightHairlineBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(
            color: AppColors.indigoStart,
            width: 1.5,
          ),
        ),
      ),
    );
  }

  static ThemeData get dark {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppColors.primarySeed,
      brightness: Brightness.dark,
      primary: AppColors.indigoEnd,
      onPrimary: Colors.white,
      primaryContainer: AppColors.primaryContainerDark,
      onPrimaryContainer: AppColors.onPrimaryContainerDark,
      secondary: AppColors.apricot,
      onSecondary: AppColors.obsidian,
      secondaryContainer: AppColors.secondaryContainerDark,
      onSecondaryContainer: AppColors.onSecondaryContainerDark,
      tertiaryContainer: AppColors.tertiaryContainerDark,
      onTertiaryContainer: AppColors.onTertiaryContainerDark,
      error: AppColors.coralNegative,
      surface: AppColors.darkCard,
      onSurface: Colors.white,
      onSurfaceVariant: const Color(0xFFA1A7B5),
      surfaceContainerHighest: AppColors.darkSurfaceContainerHigh,
      outlineVariant: AppColors.darkHairlineBorder,
    );

    final darkTextTheme = _buildTextTheme(Brightness.dark);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      textTheme: darkTextTheme,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.darkBackground,
      pageTransitionsTheme: _pageTransitionsTheme,
      dividerTheme: const DividerThemeData(
        color: AppColors.darkHairlineBorder,
        thickness: 1,
        space: 1,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.darkBackground,
        surfaceTintColor: Colors.transparent,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textStyle(
          color: colorScheme.onSurface,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.darkCard,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(
            color: AppColors.darkHairlineBorder,
            width: 1,
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.obsidian,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 64,
        indicatorColor: AppColors.lightSurface,
        indicatorShape: const StadiumBorder(),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 21,
            color: selected
                ? AppColors.obsidian
                : Colors.white.withAlpha(185),
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return textStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            color: selected
                ? AppColors.obsidian
                : Colors.white.withAlpha(185),
          );
        }),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppColors.indigoStart,
        foregroundColor: Colors.white,
        elevation: 2,
        highlightElevation: 4,
        shape: const StadiumBorder(),
        extendedTextStyle: textStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.indigoStart,
          foregroundColor: Colors.white,
          shape: const StadiumBorder(),
          textStyle: textStyle(
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.indigoStart,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: const StadiumBorder(),
          textStyle: textStyle(
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          side: const BorderSide(color: AppColors.darkHairlineBorder),
          shape: const StadiumBorder(),
          textStyle: textStyle(
            fontWeight: FontWeight.w600,
            fontSize: 13.5,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          textStyle: textStyle(
            fontWeight: FontWeight.w600,
            fontSize: 13.5,
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          textStyle: WidgetStatePropertyAll(
            textStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          shape: const WidgetStatePropertyAll(StadiumBorder()),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.darkSurface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.obsidianElevated,
        contentTextStyle: textStyle(
          color: Colors.white,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
        actionTextColor: AppColors.apricot,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.darkSurfaceContainer,
        selectedColor: AppColors.indigoStart,
        secondarySelectedColor: AppColors.indigoStart,
        side: const BorderSide(color: Colors.transparent),
        shape: const StadiumBorder(),
        labelStyle: textStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
        secondaryLabelStyle: textStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.darkSurfaceContainer,
        labelStyle: textStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: const Color(0xFFA1A7B5),
        ),
        hintStyle: textStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
          color: const Color(0xFF7B8294),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 13,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.darkHairlineBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.darkHairlineBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(
            color: AppColors.indigoEnd,
            width: 1.5,
          ),
        ),
      ),
    );
  }
}
