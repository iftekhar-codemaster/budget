import 'package:material_ui/material_ui.dart';

/// Semantic color tokens for HisabMate (Modern Fintech Dark + Light Material 3).
class AppColors {
  const AppColors._();

  // Brand Core
  static const Color primarySeed = Color(0xFF0F766E); // Deep Fintech Teal
  static const Color accentTeal = Color(0xFF14B8A6);

  // Bangladeshi Wallet Brand Identities
  static const Color bkashPink = Color(0xFFE2136E);
  static const Color nagadOrange = Color(0xFFF7941D);
  static const Color handCashEmerald = Color(0xFF10B981);
  static const Color customWalletIndigo = Color(0xFF6366F1);

  // Debt Ledger Semantics
  /// Pabo (To Receive / Friend owes me)
  static const Color paboGreen = Color(0xFF10B981);

  /// Debo (To Pay / I owe friend)
  static const Color deboCoral = Color(0xFFF43F5E);

  /// Warning / Pending Wallet Allocation / Near Budget Cap
  static const Color warningAmber = Color(0xFFF59E0B);

  // Dark Mode Surfaces
  static const Color darkBackground = Color(0xFF0B1120);
  static const Color darkSurface = Color(0xFF131C31);
  static const Color darkCard = Color(0xFF1B2640);

  // Light Mode Surfaces
  static const Color lightBackground = Color(0xFFF8FAFC);
  static const Color lightSurface = Color(0xFFFFFFFF);
}
