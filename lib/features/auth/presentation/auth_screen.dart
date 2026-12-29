import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/id_generator.dart';
import '../../../core/widgets/animated_primitives.dart';
import '../../../core/widgets/hisab_mate_logo.dart';
import '../../../data/neon/neon_sync_store.dart';
import '../../../data/providers/repository_providers.dart';
import 'widgets/auth_visuals.dart';

/// Visual stage displayed by [AuthScreen].
enum AuthFlowStage { intro, login, register }

class _IntroSlideData {
  const _IntroSlideData({
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;
}

const List<_IntroSlideData> _introSlides = <_IntroSlideData>[
  _IntroSlideData(
    title: 'Welcome to HisabMate',
    subtitle:
        'Your Hostel Ledger on the Go. Track 1-on-1 roommate Pabo & Debo micro-loans so ten ৳50 favors never vanish.',
  ),
  _IntroSlideData(
    title: 'Every Wallet, Smartly Coupled',
    subtitle:
        'Manage Hand Cash, bKash, and Nagad in one place. Lending deducts cash right away without inflating your personal budget.',
  ),
  _IntroSlideData(
    title: 'Stay On Pace Every Single Day',
    subtitle:
        'Set your monthly allowance and cycle day to see your live Safe-to-Spend Today — synced securely across your devices.',
  ),
];

/// FinFlex-inspired Authentication & First-Time Onboarding Screen:
/// - First-time users see a 3-step swipeable info tour (`Next -> Next -> Sign Up`)
///   with an obsidian `Skip` pill and `Sign in` shortcut.
/// - Returning / upgrading users land directly on `"Hi, Welcome Back 👋"` Login
///   with Remember Me email persistence, `3-Step Tour` replay, and Google Sign-In.
/// - New users get a clean `Create Your Account` card with collapsible optional
///   BD Phone & bKash receipt numbers.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({
    super.key,
    this.initialStage,
  });

  /// Optional stage override (useful for targeted previews and widget tests).
  final AuthFlowStage? initialStage;

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen>
    with SingleTickerProviderStateMixin {
  final _loginFormKey = GlobalKey<FormState>();
  final _registerFormKey = GlobalKey<FormState>();
  final _displayNameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _bkashCtrl = TextEditingController();
  final _pageCtrl = PageController();

  late final AnimationController _stageAnimController;
  late final CurvedAnimation _stageOpacity;
  late final Animation<Offset> _stageSlide;

  AuthFlowStage? _manualStage;
  int _introPage = 0;
  bool _showOptionalNumbers = false;
  bool _emailPrefilled = false;
  bool _isBusy = false;
  bool _isGoogleBusy = false;
  bool _obscurePassword = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _stageAnimController = AnimationController(
      vsync: this,
      duration: AppMotion.rootFade,
      value: 1.0,
    );
    _stageOpacity = CurvedAnimation(
      parent: _stageAnimController,
      curve: AppMotion.decelerate,
    );
    _stageSlide = Tween<Offset>(
      begin: const Offset(0, 0.03),
      end: Offset.zero,
    ).animate(_stageOpacity);

    final remembered = ref.read(authIntroProvider).rememberedEmail.trim();
    if (remembered.isNotEmpty) {
      _emailCtrl.text = remembered;
      _emailPrefilled = true;
    }
  }

  @override
  void didUpdateWidget(covariant AuthScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_manualStage == null && widget.initialStage != oldWidget.initialStage) {
      _playStageTransition();
    }
  }

  void _playStageTransition() {
    if (!mounted) return;
    _stageAnimController.duration = AppMotion.spatialEnabled(context)
        ? AppMotion.rootFade
        : AppMotion.snappy;
    _stageAnimController.forward(from: 0.0);
  }

  @override
  void dispose() {
    _stageOpacity.dispose();
    _stageAnimController.dispose();
    _displayNameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _phoneCtrl.dispose();
    _bkashCtrl.dispose();
    _pageCtrl.dispose();
    super.dispose();
  }

  void _goToStage(AuthFlowStage next, {bool markSeen = true}) {
    if (!mounted) return;
    setState(() {
      _manualStage = next;
      _errorMessage = null;
    });
    _playStageTransition();
    if (markSeen) {
      ref.read(authIntroProvider.notifier).markIntroSeen();
    }
  }

  void _replayTour() {
    if (!mounted) return;
    setState(() {
      _introPage = 0;
      _manualStage = AuthFlowStage.intro;
      _errorMessage = null;
    });
    _playStageTransition();
    if (_pageCtrl.hasClients) {
      _pageCtrl.jumpToPage(0);
    }
  }

  void _advanceIntro() {
    if (_introPage < _introSlides.length - 1) {
      final nextPage = _introPage + 1;
      setState(() => _introPage = nextPage);
      if (_pageCtrl.hasClients) {
        final duration = AppMotion.durationFor(context, AppMotion.rootFade);
        if (duration == Duration.zero) {
          _pageCtrl.jumpToPage(nextPage);
        } else {
          _pageCtrl.animateToPage(
            nextPage,
            duration: duration,
            curve: AppMotion.standard,
          );
        }
      }
      return;
    }
    _goToStage(AuthFlowStage.register, markSeen: true);
  }

  String _friendlyAuthMessage(Object error, {required String fallback}) {
    final raw = error
        .toString()
        .trim()
        .replaceFirst(
          RegExp(r'^(NeonAuthException|NeonApiException|Exception):\s*'),
          '',
        )
        .trim();
    final lower = raw.toLowerCase();

    // Strict allowlist of safe user-facing auth conditions mapped to static copy.
    // All unknown/internal/DB/network errors fall back cleanly without leaking text.
    if (lower.contains('invalid email or password') ||
        lower.contains('invalid password') ||
        lower.contains('invalid credentials') ||
        lower.contains('invalid_email_or_password') ||
        lower.contains('wrong password')) {
      return 'Incorrect email or password. Please try again.';
    }
    if (lower.contains('already exists') ||
        lower.contains('already registered') ||
        lower.contains('user_already_exists') ||
        lower.contains('email already in use')) {
      return 'An account with this email already exists. Try signing in instead.';
    }
    if (lower.contains('user not found') ||
        lower.contains('account not found') ||
        lower.contains('user_not_found')) {
      return 'No account found with this email. Try creating one first.';
    }
    if (lower.contains('password is too short') ||
        lower.contains('password_too_short') ||
        lower.contains('weak password') ||
        lower.contains('at least 6 characters') ||
        lower.contains('at least 8 characters')) {
      return 'Please choose a stronger password and try again.';
    }
    if (lower.contains('invalid email') || lower.contains('invalid_email')) {
      return 'Please enter a valid email address.';
    }
    if (lower.contains('too many requests') ||
        lower.contains('rate limit') ||
        lower.contains('too_many_requests')) {
      return 'Too many attempts. Please wait a moment and try again.';
    }
    if (lower.contains('google sign-in session expired') ||
        lower.contains('session expired')) {
      return 'Your sign-in session expired. Please try again.';
    }
    if (lower.contains('google sign-in timed out')) {
      return 'Google sign-in timed out. Please try again.';
    }
    if (lower.contains('could not open browser for google sign-in')) {
      return 'Could not open your browser for Google Sign-In.';
    }
    if (lower.contains('google sign-in cancelled')) {
      return 'Google sign-in cancelled.';
    }
    return fallback;
  }

  void _cancelGoogleSignIn() {
    final repo = ref.read(authRepositoryProvider);
    if (repo is NeonSyncStore) {
      repo.cancelPendingGoogleSignIn();
    }
    if (mounted) {
      setState(() {
        _isGoogleBusy = false;
        _isBusy = false;
        _errorMessage = null;
      });
    }
  }

  Future<void> _handleGoogleSignIn() async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _isGoogleBusy = true;
      _errorMessage = null;
    });
    try {
      ref.read(demoModeOverrideProvider.notifier).setEnabled(false);
      final user = await ref.read(authRepositoryProvider).signInWithGoogle();
      await ref.read(authIntroProvider.notifier).recordSuccessfulAuth(
            email: _emailCtrl.text.trim(),
            rememberMe: ref.read(authIntroProvider).rememberMe,
          );
      if (mounted) {
        context.go(user.onboardingCompleted ? '/dashboard' : '/setup');
      }
    } catch (e) {
      if (mounted) {
        final rawLower = e.toString().toLowerCase();
        if (rawLower.contains('account_not_linked')) {
          ref.read(authIntroProvider.notifier).markIntroSeen();
          setState(() {
            _manualStage = AuthFlowStage.login;
            _errorMessage =
                'This email already has an Email & Password account. Sign in with your password below.';
          });
          _playStageTransition();
        } else if (!rawLower.contains('cancelled')) {
          setState(() {
            _errorMessage = _friendlyAuthMessage(
              e,
              fallback: 'Unable to sign in with Google. Please try again.',
            );
          });
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _isGoogleBusy = false;
          _isBusy = false;
        });
      }
    }
  }

  Future<void> _handleEmailSubmit({required bool isRegister}) async {
    if (_isBusy) return;
    final formKey = isRegister ? _registerFormKey : _loginFormKey;
    if (!(formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });

    final email = _emailCtrl.text.trim();
    try {
      ref.read(demoModeOverrideProvider.notifier).setEnabled(false);
      final authRepo = ref.read(authRepositoryProvider);
      final user = isRegister
          ? await authRepo.registerWithEmail(
              displayName: _displayNameCtrl.text.trim(),
              email: email,
              password: _passwordCtrl.text,
              phone: IdGenerator.normalizeBdPhone(_phoneCtrl.text),
              bkashNumber: IdGenerator.normalizeBdPhone(_bkashCtrl.text),
            )
          : await authRepo.signInWithEmail(
              email: email,
              password: _passwordCtrl.text,
            );
      await ref.read(authIntroProvider.notifier).recordSuccessfulAuth(
            email: email,
            rememberMe: ref.read(authIntroProvider).rememberMe,
          );
      if (mounted) {
        context.go(user.onboardingCompleted ? '/dashboard' : '/setup');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = _friendlyAuthMessage(
            e,
            fallback: isRegister
                ? 'Could not create your account. Please try again.'
                : 'Could not sign in. Please check your details and try again.',
          );
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _handleDemoMode() async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });
    try {
      ref.read(demoModeOverrideProvider.notifier).setEnabled(true);
      final authRepo = ref.read(authRepositoryProvider);
      if (authRepo.currentUserSync == null) {
        await authRepo.signInWithGoogle();
      }
      await ref.read(authIntroProvider.notifier).recordSuccessfulAuth(
            email: _emailCtrl.text.trim(),
            rememberMe: ref.read(authIntroProvider).rememberMe,
          );
      if (mounted) {
        context.go('/dashboard');
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage =
              'Unable to open preview mode. Please try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  InputDecoration _roundedInputDecoration({
    required Brightness brightness,
    required String labelText,
    required String hintText,
    required Widget prefixIcon,
    Widget? suffixIcon,
  }) {
    final isDark = brightness == Brightness.dark;
    final fillColor = isDark ? AppColors.darkCard : AppColors.lightSurface;
    final borderColor = AppColors.hairlineFor(brightness);
    final accent = AppColors.accentFor(brightness);

    OutlineInputBorder border(Color color, {double width = 1}) {
      return OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: BorderSide(color: color, width: width),
      );
    }

    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      filled: true,
      fillColor: fillColor,
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      enabledBorder: border(borderColor),
      focusedBorder: border(accent, width: 1.6),
      errorBorder: border(AppColors.deboFor(brightness)),
      focusedErrorBorder: border(AppColors.deboFor(brightness), width: 1.6),
    );
  }

  Widget _buildErrorBanner(Brightness brightness) {
    final msg = _errorMessage;
    final deboColor = AppColors.deboFor(brightness);
    return SmoothSizeSwitcher(
      child: msg == null
          ? const SizedBox.shrink(key: ValueKey<String>('auth_no_error'))
          : Padding(
              key: ValueKey<String>('auth_error_$msg'),
              padding: const EdgeInsets.only(bottom: 14),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: deboColor.withAlpha(24),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: deboColor.withAlpha(110)),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      color: deboColor,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        msg,
                        style: AppTheme.textStyle(
                          color: deboColor,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildGoogleButton(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final bgColor = isDark ? AppColors.darkCard : AppColors.lightSurface;
    final fgColor = isDark ? Colors.white : AppColors.obsidian;
    final borderColor = AppColors.hairlineFor(brightness);
    final accentColor = AppColors.accentFor(brightness);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton(
          onPressed: _isBusy ? null : _handleGoogleSignIn,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            shape: const StadiumBorder(),
            backgroundColor: bgColor,
            foregroundColor: fgColor,
            side: BorderSide(color: borderColor, width: 1.2),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_isGoogleBusy)
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: accentColor,
                  ),
                )
              else
                const GoogleBrandMark(size: 20),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  'Continue with Google',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.textStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: fgColor,
                  ),
                ),
              ),
            ],
          ),
        ),
        SmoothSizeSwitcher(
          child: !_isGoogleBusy
              ? const SizedBox.shrink(
                  key: ValueKey<String>('google_busy_hidden'),
                )
              : Padding(
                  key: const ValueKey<String>('google_busy_visible'),
                  padding: const EdgeInsets.only(top: 8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: accentColor.withAlpha(18),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: accentColor.withAlpha(60)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Waiting for Google Sign-In in browser...',
                            style: AppTheme.textStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: accentColor,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _cancelGoogleSignIn,
                          child: const Text('Cancel'),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildDemoModeButton(Brightness brightness) {
    final isLight = brightness == Brightness.light;
    final warningColor = AppColors.warningFor(brightness);
    return OutlinedButton.icon(
      onPressed: _isBusy ? null : _handleDemoMode,
      icon: Icon(Icons.bolt_rounded, color: warningColor, size: 19),
      label: Text(
        'Try Instant Hostel Demo Mode',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTheme.textStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          color: isLight ? AppColors.obsidian : AppColors.apricot,
        ),
      ),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        shape: const StadiumBorder(),
        backgroundColor:
            isLight ? AppColors.apricotSoft : AppColors.apricot.withAlpha(24),
        foregroundColor: isLight ? AppColors.obsidian : AppColors.apricot,
        side: BorderSide(color: AppColors.apricot.withAlpha(180)),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      ),
    );
  }

  Widget _buildOrDivider(BuildContext context, String label) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    final hairline = AppColors.hairlineFor(Theme.of(context).brightness);
    return Row(
      children: [
        Expanded(child: Divider(color: hairline, thickness: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            label,
            style: AppTheme.textStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
        Expanded(child: Divider(color: hairline, thickness: 1)),
      ],
    );
  }

  Widget _buildBrandWordmark({
    required double logoSize,
    required double borderRadius,
    required double fontSize,
    required Brightness brightness,
  }) {
    final accent = AppColors.accentFor(brightness);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        HisabMateLogo(size: logoSize, borderRadius: borderRadius),
        const SizedBox(width: 9),
        Flexible(
          child: Text(
            'HisabMate',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.textStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              color: accent,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildIntroStage(BuildContext context, Brightness brightness) {
    final theme = Theme.of(context);
    final isDark = brightness == Brightness.dark;
    final accent = AppColors.accentFor(brightness);
    final slide = _introSlides[_introPage];
    final isLastSlide = _introPage == _introSlides.length - 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: _buildBrandWordmark(
                  logoSize: 32,
                  borderRadius: 10,
                  fontSize: 19,
                  brightness: brightness,
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              key: const ValueKey<String>('auth_intro_skip_btn'),
              onPressed:
                  _isBusy ? null : () => _goToStage(AuthFlowStage.login),
              style: FilledButton.styleFrom(
                backgroundColor:
                    isDark ? AppColors.darkSurfaceContainerHigh : AppColors.obsidian,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 8,
                ),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                'Skip',
                style: AppTheme.textStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        _buildErrorBanner(brightness),
        SizedBox(
          height: 220,
          child: PageView.builder(
            controller: _pageCtrl,
            itemCount: _introSlides.length,
            onPageChanged: (index) => setState(() => _introPage = index),
            itemBuilder: (context, index) => AuthOnboardingIllustration(
              stepIndex: index,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          key: const ValueKey<String>('auth_intro_dots'),
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < _introSlides.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              AnimatedContainer(
                duration: AppMotion.durationFor(context, AppMotion.state),
                curve: AppMotion.decelerate,
                width: i == _introPage ? 26 : 8,
                height: 8,
                decoration: BoxDecoration(
                  color: i == _introPage
                      ? AppColors.indigoStart
                      : (isDark
                          ? Colors.white.withAlpha(56)
                          : AppColors.indigoStart.withAlpha(58)),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 22),
        AnimatedSwitcher(
          duration: AppMotion.durationFor(context, AppMotion.state),
          reverseDuration: AppMotion.durationFor(context, AppMotion.snappy),
          switchInCurve: AppMotion.decelerate,
          switchOutCurve: AppMotion.exit,
          child: Column(
            key: ValueKey<int>(_introPage),
            children: [
              Text(
                slide.title,
                textAlign: TextAlign.center,
                style: AppTheme.textStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  height: 1.2,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  slide.subtitle,
                  textAlign: TextAlign.center,
                  style: AppTheme.textStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    height: 1.48,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 26),
        FilledButton(
          key: const ValueKey<String>('auth_intro_next_btn'),
          onPressed: _isBusy ? null : _advanceIntro,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.indigoStart,
            foregroundColor: Colors.white,
            shape: const StadiumBorder(),
            minimumSize: const Size.fromHeight(52),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                isLastSlide ? 'Sign Up' : 'Next',
                style: AppTheme.textStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                isLastSlide
                    ? Icons.arrow_forward_rounded
                    : Icons.chevron_right_rounded,
                size: 20,
                color: Colors.white,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Already have an account? ',
              style: AppTheme.textStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            InkWell(
              key: const ValueKey<String>('auth_intro_signin_btn'),
              borderRadius: BorderRadius.circular(8),
              onTap: _isBusy ? null : () => _goToStage(AuthFlowStage.login),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(
                  'Sign in',
                  style: AppTheme.textStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: accent,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _buildDemoModeButton(brightness),
      ],
    );
  }

  Widget _buildLoginStage(
    BuildContext context,
    Brightness brightness,
    AuthIntroState introState,
  ) {
    final theme = Theme.of(context);
    final isDark = brightness == Brightness.dark;
    final accent = AppColors.accentFor(brightness);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 6),
        Center(
          child: _buildBrandWordmark(
            logoSize: 36,
            borderRadius: 11,
            fontSize: 22,
            brightness: brightness,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Hi, Welcome Back 👋',
          textAlign: TextAlign.center,
          style: AppTheme.textStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
            color: theme.colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Sign in to your account',
          textAlign: TextAlign.center,
          style: AppTheme.textStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
        _buildErrorBanner(brightness),
        Form(
          key: _loginFormKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                decoration: _roundedInputDecoration(
                  brightness: brightness,
                  labelText: 'Email',
                  hintText: 'Input your email',
                  prefixIcon: const Icon(Icons.mail_outline_rounded),
                ),
                validator: (value) {
                  final trimmed = value?.trim() ?? '';
                  if (trimmed.isEmpty || !trimmed.contains('@')) {
                    return 'Enter a valid email address';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _passwordCtrl,
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _handleEmailSubmit(isRegister: false),
                decoration: _roundedInputDecoration(
                  brightness: brightness,
                  labelText: 'Password',
                  hintText: 'Input your password',
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(
                    onPressed: () {
                      setState(() => _obscurePassword = !_obscurePassword);
                    },
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
                validator: (value) {
                  if ((value ?? '').length < 6) {
                    return 'Password must be at least 6 characters';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  InkWell(
                    key: const ValueKey<String>('auth_remember_me_toggle'),
                    borderRadius: BorderRadius.circular(10),
                    onTap: _isBusy
                        ? null
                        : () => ref
                            .read(authIntroProvider.notifier)
                            .setRememberMe(!introState.rememberMe),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 6,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnimatedContainer(
                            duration: AppMotion.durationFor(
                              context,
                              AppMotion.snappy,
                            ),
                            curve: AppMotion.decelerate,
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              color: introState.rememberMe
                                  ? AppColors.indigoStart
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: introState.rememberMe
                                    ? AppColors.indigoStart
                                    : (isDark
                                        ? Colors.white38
                                        : AppColors.lightMutedForeground),
                                width: 1.6,
                              ),
                            ),
                            child: introState.rememberMe
                                ? const Icon(
                                    Icons.check_rounded,
                                    size: 14,
                                    color: Colors.white,
                                  )
                                : null,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Remember me',
                            style: AppTheme.textStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  TextButton(
                    key: const ValueKey<String>('auth_replay_tour_btn'),
                    onPressed: _isBusy ? null : _replayTour,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      '3-Step Tour',
                      style: AppTheme.textStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _isBusy
                    ? null
                    : () => _handleEmailSubmit(isRegister: false),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.indigoStart,
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                  minimumSize: const Size.fromHeight(52),
                ),
                child: (_isBusy && !_isGoogleBusy)
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        'Sign in with Email',
                        style: AppTheme.textStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _buildOrDivider(context, 'Or Sign in with'),
        const SizedBox(height: 16),
        _buildGoogleButton(brightness),
        const SizedBox(height: 12),
        _buildDemoModeButton(brightness),
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              "Don't have an account? ",
              style: AppTheme.textStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            InkWell(
              key: const ValueKey<String>('auth_switch_to_register_btn'),
              borderRadius: BorderRadius.circular(8),
              onTap: _isBusy ? null : () => _goToStage(AuthFlowStage.register),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(
                  'Register',
                  style: AppTheme.textStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: accent,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          'Offline-first • Securely synced across devices',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: [
            TextButton(
              onPressed: () => context.push('/legal/terms'),
              child: const Text('Terms & Conditions'),
            ),
            Text(
              '•',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            TextButton(
              onPressed: () => context.push('/legal/privacy'),
              child: const Text('Privacy Policy'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRegisterStage(BuildContext context, Brightness brightness) {
    final theme = Theme.of(context);
    final isDark = brightness == Brightness.dark;
    final accent = AppColors.accentFor(brightness);
    final cardSurface = isDark ? AppColors.darkCard : AppColors.lightSurface;
    final hairline = AppColors.hairlineFor(brightness);
    final surfaceContainer = AppColors.surfaceContainerFor(brightness);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: surfaceContainer,
                shape: BoxShape.circle,
              ),
              child: IconButton(
                key: const ValueKey<String>('auth_register_back_btn'),
                tooltip: 'Back to Sign in',
                padding: EdgeInsets.zero,
                onPressed:
                    _isBusy ? null : () => _goToStage(AuthFlowStage.login),
                icon: const Icon(Icons.arrow_back_rounded, size: 20),
              ),
            ),
            Expanded(
              child: Center(
                child: _buildBrandWordmark(
                  logoSize: 30,
                  borderRadius: 10,
                  fontSize: 19,
                  brightness: brightness,
                ),
              ),
            ),
            const SizedBox(width: 40),
          ],
        ),
        const SizedBox(height: 16),
        _buildErrorBanner(brightness),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: cardSurface,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: hairline, width: 1),
            boxShadow: isDark ? null : AppColors.lightCardShadow,
          ),
          child: Form(
            key: _registerFormKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Create Your Account',
                  textAlign: TextAlign.center,
                  style: AppTheme.textStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Set up your hostel profile. Your data stays backed up across devices.',
                  textAlign: TextAlign.center,
                  style: AppTheme.textStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    height: 1.4,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 18),
                TextFormField(
                  controller: _displayNameCtrl,
                  textInputAction: TextInputAction.next,
                  decoration: _roundedInputDecoration(
                    brightness: brightness,
                    labelText: 'Display Name',
                    hintText: 'e.g. Iftekhar (Room 304)',
                    prefixIcon: const Icon(Icons.badge_outlined),
                  ),
                  validator: (value) {
                    final trimmed = value?.trim() ?? '';
                    if (trimmed.isEmpty) {
                      return 'Enter your display name';
                    }
                    if (trimmed.length > 60) {
                      return 'Keep name under 60 characters';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  decoration: _roundedInputDecoration(
                    brightness: brightness,
                    labelText: 'Email',
                    hintText: 'you@hostel.edu.bd',
                    prefixIcon: const Icon(Icons.mail_outline_rounded),
                  ),
                  validator: (value) {
                    final trimmed = value?.trim() ?? '';
                    if (trimmed.isEmpty || !trimmed.contains('@')) {
                      return 'Enter a valid email address';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _passwordCtrl,
                  obscureText: _obscurePassword,
                  textInputAction: _showOptionalNumbers
                      ? TextInputAction.next
                      : TextInputAction.done,
                  decoration: _roundedInputDecoration(
                    brightness: brightness,
                    labelText: 'Password',
                    hintText: 'At least 6 characters',
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                    suffixIcon: IconButton(
                      onPressed: () {
                        setState(() => _obscurePassword = !_obscurePassword);
                      },
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                  validator: (value) {
                    if ((value ?? '').length < 6) {
                      return 'Password must be at least 6 characters';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
                  decoration: BoxDecoration(
                    color: surfaceContainer,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Phone & bKash (Optional)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.textStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        key: const ValueKey<String>(
                          'auth_toggle_optional_numbers_btn',
                        ),
                        onPressed: () {
                          setState(
                            () => _showOptionalNumbers = !_showOptionalNumbers,
                          );
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: isDark
                              ? AppColors.darkSurfaceContainerHigh
                              : AppColors.obsidian,
                          foregroundColor: Colors.white,
                          shape: const StadiumBorder(),
                          minimumSize: const Size(0, 32),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _showOptionalNumbers ? 'Hide' : 'Add',
                              style: AppTheme.textStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 2),
                            AnimatedRotation(
                              turns: _showOptionalNumbers ? 0.5 : 0.0,
                              duration: AppMotion.durationFor(
                                context,
                                AppMotion.snappy,
                              ),
                              curve: AppMotion.decelerate,
                              child: const Icon(
                                Icons.expand_more_rounded,
                                size: 16,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                SmoothSizeSwitcher(
                  child: !_showOptionalNumbers
                      ? const SizedBox.shrink(
                          key: ValueKey<String>('auth_optional_closed'),
                        )
                      : Padding(
                          key: const ValueKey<String>('auth_optional_open'),
                          padding: const EdgeInsets.only(top: 12),
                          child: Column(
                            children: [
                              TextFormField(
                                controller: _phoneCtrl,
                                keyboardType: TextInputType.phone,
                                textInputAction: TextInputAction.next,
                                decoration: _roundedInputDecoration(
                                  brightness: brightness,
                                  labelText: 'BD Phone (Optional)',
                                  hintText: '017XXXXXXXX',
                                  prefixIcon: const Icon(Icons.phone_outlined),
                                ),
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _bkashCtrl,
                                keyboardType: TextInputType.phone,
                                textInputAction: TextInputAction.done,
                                decoration: _roundedInputDecoration(
                                  brightness: brightness,
                                  labelText: 'bKash Receipt Number (Optional)',
                                  hintText: '017XXXXXXXX',
                                  prefixIcon: const Icon(
                                    Icons.payments_outlined,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 2,
          runSpacing: 2,
          children: [
            Text(
              'By creating an account, you agree to ',
              style: AppTheme.textStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(4),
              onTap: () => context.push('/legal/terms'),
              child: Text(
                'Terms & Conditions',
                style: AppTheme.textStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
            ),
            Text(
              ' and ',
              style: AppTheme.textStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(4),
              onTap: () => context.push('/legal/privacy'),
              child: Text(
                'Privacy Policy',
                style: AppTheme.textStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed:
              _isBusy ? null : () => _handleEmailSubmit(isRegister: true),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.indigoStart,
            foregroundColor: Colors.white,
            shape: const StadiumBorder(),
            minimumSize: const Size.fromHeight(52),
          ),
          child: (_isBusy && !_isGoogleBusy)
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(
                  'Create Account with Email',
                  style: AppTheme.textStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
        ),
        const SizedBox(height: 16),
        _buildOrDivider(context, 'Or Sign up with'),
        const SizedBox(height: 14),
        _buildGoogleButton(brightness),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Already have an account? ',
              style: AppTheme.textStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            InkWell(
              key: const ValueKey<String>('auth_switch_to_login_btn'),
              borderRadius: BorderRadius.circular(8),
              onTap: _isBusy ? null : () => _goToStage(AuthFlowStage.login),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(
                  'Sign in',
                  style: AppTheme.textStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: accent,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthIntroState>(authIntroProvider, (_, next) {
      if (!_emailPrefilled &&
          next.rememberedEmail.trim().isNotEmpty &&
          _emailCtrl.text.isEmpty) {
        _emailCtrl.text = next.rememberedEmail.trim();
        _emailPrefilled = true;
      }
    });

    final introState = ref.watch(authIntroProvider);
    final stage = _manualStage ??
        widget.initialStage ??
        (introState.hasSeenIntro ? AuthFlowStage.login : AuthFlowStage.intro);
    final brightness = Theme.of(context).brightness;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    final stageChild = KeyedSubtree(
      key: ValueKey<AuthFlowStage>(stage),
      child: switch (stage) {
        AuthFlowStage.intro => _buildIntroStage(context, brightness),
        AuthFlowStage.login => _buildLoginStage(
            context,
            brightness,
            introState,
          ),
        AuthFlowStage.register => _buildRegisterStage(context, brightness),
      },
    );
    final stageTransition = AppMotion.spatialEnabled(context)
        ? FadeTransition(
            opacity: _stageOpacity,
            child: SlideTransition(
              position: _stageSlide,
              child: stageChild,
            ),
          )
        : FadeTransition(
            opacity: _stageOpacity,
            child: stageChild,
          );

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, 16, 20, bottomInset + 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: stageTransition,
            ),
          ),
        ),
      ),
    );
  }
}
