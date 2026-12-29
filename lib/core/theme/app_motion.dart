import 'package:material_ui/material_ui.dart';

/// Shared motion tokens for HisabMate's Operate-mode UI.
///
/// Follows calm, responsive fintech timing: fast feedback, confident
/// exponential ease-out arrivals, exits faster than entrances, zero bounce,
/// and strict Reduce Motion support via [MediaQuery.maybeDisableAnimationsOf].
class AppMotion {
  const AppMotion._();

  // Duration scale
  /// Immediate tactile press feedback (110ms).
  static const Duration instant = Duration(milliseconds: 110);

  /// Chips, pills, toggles, icon pops, and compact indicator shifts (160ms).
  static const Duration snappy = Duration(milliseconds: 160);

  /// Routine state swaps, size reveals, sheet exits, theme crossfade (220ms).
  static const Duration state = Duration(milliseconds: 220);

  /// Sliding navigation pill indicator (240ms).
  static const Duration navPill = Duration(milliseconds: 240);

  /// Root route fade-through switches (260ms).
  static const Duration rootFade = Duration(milliseconds: 260);

  /// Integer paisa balance roll on live updates (280ms).
  static const Duration moneyRoll = Duration(milliseconds: 280);

  /// Directional step transitions and larger layout shifts (300ms).
  static const Duration layout = Duration(milliseconds: 300);

  /// Modal bottom sheet entrance (320ms; exits faster via [state]).
  static const Duration sheetEnter = Duration(milliseconds: 320);

  /// Single-shot progress bars and chart arc sweeps (460ms).
  static const Duration chart = Duration(milliseconds: 460);

  // Easing curves
  /// Exponential ease-out for confident arrivals (`cubic-bezier(0.16, 1, 0.3, 1)`).
  static const Curve decelerate = Cubic(0.16, 1.0, 0.3, 1.0);

  /// Standard curve for routine state and bar transitions.
  static const Curve standard = Curves.easeOutCubic;

  /// Faster exit curve so dismissals clear out crisply.
  static const Curve exit = Curves.easeInCubic;

  /// Safe Reduce Motion lookup that also works above [MaterialApp]
  /// (e.g. for `MaterialApp.themeAnimationStyle`).
  static bool _prefersReducedMotion(BuildContext context) {
    final fromMediaQuery = MediaQuery.maybeDisableAnimationsOf(context);
    if (fromMediaQuery != null) return fromMediaQuery;
    return WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
  }

  /// Returns `false` when the platform or test requests reduced animations.
  static bool spatialEnabled(BuildContext context) =>
      !_prefersReducedMotion(context);

  /// Returns [Duration.zero] when reduced animations are active.
  static Duration durationFor(BuildContext context, Duration duration) =>
      _prefersReducedMotion(context) ? Duration.zero : duration;

  /// Modal bottom sheet animation style (320ms enter / 220ms exit),
  /// honoring Reduce Motion with [AnimationStyle.noAnimation].
  static AnimationStyle sheetStyle(BuildContext context) =>
      _prefersReducedMotion(context)
          ? AnimationStyle.noAnimation
          : const AnimationStyle(
              duration: sheetEnter,
              reverseDuration: state,
              curve: decelerate,
              reverseCurve: exit,
            );

  /// Light/Dark theme crossfade style (220ms), honoring Reduce Motion.
  static AnimationStyle themeStyle(BuildContext context) =>
      _prefersReducedMotion(context)
          ? AnimationStyle.noAnimation
          : const AnimationStyle(
              duration: state,
              reverseDuration: state,
              curve: decelerate,
              reverseCurve: exit,
            );
}
