import 'package:material_ui/material_ui.dart';

/// Semantic color tokens for HisabMate — Material You Botanical Fintech
/// (inspired by Budget Manager Pro: warm sage-cream light canvas + rich emerald
/// hero & harmonized forest-charcoal dark mode).
class AppColors {
  const AppColors._();

  // Brand Core (Banani Material You Botanical Palette)
  static const Color primarySeed = Color(0xFF166A4A); // Botanical Emerald
  static const Color accentTeal = Color(0xFF4CC393); // Calm Mint-Emerald (Dark)

  // Material You Container Tones (Light)
  static const Color primaryContainerLight = Color(0xFFC9EAD7);
  static const Color onPrimaryContainerLight = Color(0xFF0E4D34);
  static const Color secondaryLight = Color(0xFF8A6410);
  static const Color secondaryContainerLight = Color(0xFFFBE9B7);
  static const Color onSecondaryContainerLight = Color(0xFF6F5208);
  static const Color tertiaryLight = Color(0xFF3D5A87);
  static const Color tertiaryContainerLight = Color(0xFFD7E5FB);
  static const Color onTertiaryContainerLight = Color(0xFF2C4568);

  // Material You Container Tones (Dark)
  static const Color primaryContainerDark = Color(0xFF1A3A2D);
  static const Color onPrimaryContainerDark = Color(0xFFB5E6CE);
  static const Color secondaryContainerDark = Color(0xFF3A3018);
  static const Color onSecondaryContainerDark = Color(0xFFF3D486);
  static const Color tertiaryContainerDark = Color(0xFF1E2D42);
  static const Color onTertiaryContainerDark = Color(0xFFBBD3F7);

  // Bangladeshi Wallet Brand Identities
  static const Color bkashPink = Color(0xFFE2136E);
  static const Color nagadOrange = Color(0xFFF7941D);
  static const Color handCashEmerald = Color(0xFF166A4A);
  static const Color customWalletIndigo = Color(0xFF3D5A87);

  // Debt Ledger Semantics
  /// Pabo (To Receive / Friend owes me)
  static const Color paboGreen = Color(0xFF4CC393);

  /// Debo (To Pay / I owe friend)
  static const Color deboCoral = Color(0xFFF43F5E);

  /// Warning / Pending Wallet Allocation / Near Budget Cap
  static const Color warningAmber = Color(0xFFE0A72D);

  // Dark Mode Surfaces (Calm Forest-Charcoal)
  static const Color darkBackground = Color(0xFF101411);
  static const Color darkSurface = Color(0xFF161C18);
  static const Color darkCard = Color(0xFF1C231E);
  static const Color darkSurfaceContainer = Color(0xFF222B25);
  static const Color darkSurfaceContainerHigh = Color(0xFF2A352E);
  static const Color darkHairlineBorder = Color(0xFF2C3630);

  // Light Mode Surfaces (Warm Sage-Alabaster Material You)
  static const Color lightBackground = Color(0xFFEEF1E8); // --color-input
  static const Color lightCanvas = Color(0xFFF6F7F2); // --color-background
  static const Color lightSurface = Color(0xFFFFFFFF); // --color-surface
  static const Color lightSurfaceContainer = Color(0xFFEDF0E8);
  static const Color lightSurfaceContainerHigh = Color(0xFFE4E9DC);
  static const Color lightInkPrimary = Color(0xFF1A1D1A); // --color-foreground
  static const Color lightInkSecondary = Color(0xFF5C655C);
  static const Color lightMutedForeground = Color(0xFF7A8178);
  static const Color lightHairlineBorder = Color(0xFFE3E7DB); // --color-border

  // High-contrast Light Mode Semantic Text Tokens
  static const Color lightPaboText = Color(0xFF166A4A);
  static const Color lightDeboText = Color(0xFFBE123C);
  static const Color lightWarningText = Color(0xFF8A6410);

  /// Tabular figure feature for aligned BDT (৳) currency numerals.
  static const List<FontFeature> tabularFigures = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  static Color paboFor(Brightness brightness) =>
      brightness == Brightness.light ? lightPaboText : paboGreen;

  static Color deboFor(Brightness brightness) =>
      brightness == Brightness.light ? lightDeboText : deboCoral;

  static Color warningFor(Brightness brightness) =>
      brightness == Brightness.light ? lightWarningText : warningAmber;

  static Color accentFor(Brightness brightness) =>
      brightness == Brightness.light ? primarySeed : accentTeal;

  static Color hairlineFor(Brightness brightness) =>
      brightness == Brightness.light ? lightHairlineBorder : darkHairlineBorder;

  static Color surfaceContainerFor(Brightness brightness) =>
      brightness == Brightness.light
          ? lightSurfaceContainer
          : darkSurfaceContainer;

  static Color surfaceContainerHighFor(Brightness brightness) =>
      brightness == Brightness.light
          ? lightSurfaceContainerHigh
          : darkSurfaceContainerHigh;

  static Color primaryContainerFor(Brightness brightness) =>
      brightness == Brightness.light
          ? primaryContainerLight
          : primaryContainerDark;

  static Color onPrimaryContainerFor(Brightness brightness) =>
      brightness == Brightness.light
          ? onPrimaryContainerLight
          : onPrimaryContainerDark;

  static Color secondaryContainerFor(Brightness brightness) =>
      brightness == Brightness.light
          ? secondaryContainerLight
          : secondaryContainerDark;

  static Color onSecondaryContainerFor(Brightness brightness) =>
      brightness == Brightness.light
          ? onSecondaryContainerLight
          : onSecondaryContainerDark;

  static Color tertiaryContainerFor(Brightness brightness) =>
      brightness == Brightness.light
          ? tertiaryContainerLight
          : tertiaryContainerDark;

  static Color onTertiaryContainerFor(Brightness brightness) =>
      brightness == Brightness.light
          ? onTertiaryContainerLight
          : onTertiaryContainerDark;
}
