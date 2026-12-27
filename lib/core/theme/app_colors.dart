import 'package:material_ui/material_ui.dart';

/// Semantic color tokens for HisabMate — R1 Interactive Mobile UI Prototype
/// (`#F6F7FA` crisp alabaster canvas, `#FFFFFF` 24px/28px cards, `#141519`
/// obsidian pills & dark analytics hero, `#7B72F7`–`#9087FF` indigo hero
/// gradient, `#F7C578` apricot highlights, `#16A34A`/`#22C55E` mint positive,
/// `#EF4444` coral negative).
class AppColors {
  const AppColors._();

  // Brand & Hero Gradient Tokens (R1)
  static const Color indigoStart = Color(0xFF7B72F7);
  static const Color indigoEnd = Color(0xFF9087FF);
  static const Color primarySeed = indigoStart;
  static const Color accentTeal = Color(0xFF22C55E);

  // Obsidian & Apricot Highlights (R1)
  static const Color obsidian = Color(0xFF141519);
  static const Color obsidianElevated = Color(0xFF1F2128);
  static const Color apricot = Color(0xFFF7C578);
  static const Color apricotSoft = Color(0xFFFFF4DF);
  static const Color apricotInk = Color(0xFF7C4A03);

  // Mint Positive & Coral Negative (R1)
  static const Color mintPositive = Color(0xFF16A34A);
  static const Color mintSoft = Color(0xFFDCFCE7);
  static const Color coralNegative = Color(0xFFEF4444);
  static const Color coralSoft = Color(0xFFFEE2E2);

  // Material You / R1 Container Tones (Light)
  static const Color primaryContainerLight = Color(0xFFECEAFF);
  static const Color onPrimaryContainerLight = Color(0xFF3E35B8);
  static const Color secondaryLight = apricotInk;
  static const Color secondaryContainerLight = apricotSoft;
  static const Color onSecondaryContainerLight = apricotInk;
  static const Color tertiaryLight = Color(0xFF4F46E5);
  static const Color tertiaryContainerLight = Color(0xFFE0E7FF);
  static const Color onTertiaryContainerLight = Color(0xFF312E81);

  // Material You / R1 Container Tones (Dark)
  static const Color primaryContainerDark = Color(0xFF272448);
  static const Color onPrimaryContainerDark = Color(0xFFC9C4FF);
  static const Color secondaryContainerDark = Color(0xFF3A2E19);
  static const Color onSecondaryContainerDark = apricot;
  static const Color tertiaryContainerDark = Color(0xFF1F253D);
  static const Color onTertiaryContainerDark = Color(0xFFC7D2FE);

  // Bangladeshi Wallet Brand Identities (Compile-time const for WalletType)
  static const Color bkashPink = Color(0xFFE2136E);
  static const Color nagadOrange = Color(0xFFF7941D);
  static const Color handCashEmerald = Color(0xFF16A34A);
  static const Color customWalletIndigo = Color(0xFF7B72F7);

  // Debt Ledger Semantics (Compile-time const)
  /// Pabo (To Receive / Friend owes me)
  static const Color paboGreen = Color(0xFF22C55E);

  /// Debo (To Pay / I owe friend)
  static const Color deboCoral = Color(0xFFEF4444);

  /// Warning / Pending Wallet Allocation / Near Budget Cap
  static const Color warningAmber = apricot;

  // Dark Mode Surfaces
  static const Color darkBackground = Color(0xFF0D0E12);
  static const Color darkSurface = Color(0xFF141519);
  static const Color darkCard = Color(0xFF1C1E26);
  static const Color darkSurfaceContainer = Color(0xFF232631);
  static const Color darkSurfaceContainerHigh = Color(0xFF2B2E3B);
  static const Color darkHairlineBorder = Color(0xFF2A2D38);

  // Light Mode Surfaces
  static const Color lightBackground = Color(0xFFEEF0F6);
  static const Color lightCanvas = Color(0xFFF6F7FA);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceContainer = Color(0xFFEEF0F6);
  static const Color lightSurfaceContainerHigh = Color(0xFFE4E7F0);
  static const Color lightInkPrimary = obsidian;
  static const Color lightInkSecondary = Color(0xFF64748B);
  static const Color lightMutedForeground = Color(0xFF94A3B8);
  static const Color lightHairlineBorder = Color(0xFFE6E8EF);

  // High-contrast Light Mode Semantic Text Tokens
  static const Color lightPaboText = mintPositive;
  static const Color lightDeboText = coralNegative;
  static const Color lightWarningText = apricotInk;

  // R1 Hero Gradient & Subtle Elevation Shadows
  static const LinearGradient heroIndigoGradient = LinearGradient(
    colors: <Color>[indigoStart, indigoEnd],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const List<BoxShadow> lightCardShadow = <BoxShadow>[
    BoxShadow(
      color: Color(0x0A141519),
      blurRadius: 16,
      offset: Offset(0, 4),
    ),
  ];

  static const List<BoxShadow> floatingPillShadow = <BoxShadow>[
    BoxShadow(
      color: Color(0x26000000),
      blurRadius: 20,
      offset: Offset(0, 8),
    ),
  ];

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
      brightness == Brightness.light ? indigoStart : indigoEnd;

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
