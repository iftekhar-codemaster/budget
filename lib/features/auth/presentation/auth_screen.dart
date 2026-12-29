import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/id_generator.dart';
import '../../../core/widgets/hisab_mate_logo.dart';
import '../../../data/neon/neon_sync_store.dart';
import '../../../data/providers/repository_providers.dart';

/// Onboarding & Authentication Screen:
/// 1. Continue with Google (Neon Auth browser handoff / Firebase / Demo)
/// 2. Sign in / Register with Email (with Display Name, optional BD Phone & bKash)
/// 3. Try Instant Hostel Demo Mode
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _displayNameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _bkashCtrl = TextEditingController();

  bool _isRegisterMode = false;
  bool _isBusy = false;
  bool _isGoogleBusy = false;
  bool _obscurePassword = true;
  String? _errorMessage;

  @override
  void dispose() {
    _displayNameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _phoneCtrl.dispose();
    _bkashCtrl.dispose();
    super.dispose();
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
      if (mounted) {
        context.go(user.onboardingCompleted ? '/dashboard' : '/setup');
      }
    } catch (e) {
      if (mounted) {
        final msg = e.toString().replaceFirst('Exception: ', '');
        if (!msg.toLowerCase().contains('cancelled')) {
          setState(() => _errorMessage = 'Google sign-in failed: $msg');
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

  Future<void> _handleEmailSubmit() async {
    if (_isBusy) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });

    try {
      ref.read(demoModeOverrideProvider.notifier).setEnabled(false);
      final authRepo = ref.read(authRepositoryProvider);
      final user = _isRegisterMode
          ? await authRepo.registerWithEmail(
              displayName: _displayNameCtrl.text.trim(),
              email: _emailCtrl.text.trim(),
              password: _passwordCtrl.text,
              phone: IdGenerator.normalizeBdPhone(_phoneCtrl.text),
              bkashNumber: IdGenerator.normalizeBdPhone(_bkashCtrl.text),
            )
          : await authRepo.signInWithEmail(
              email: _emailCtrl.text.trim(),
              password: _passwordCtrl.text,
            );
      if (mounted) {
        context.go(user.onboardingCompleted ? '/dashboard' : '/setup');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = 'Authentication failed: $e');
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
      if (mounted) {
        context.go('/dashboard');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = 'Unable to launch Demo Mode: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final env = ref.watch(appEnvironmentProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final brightness = theme.brightness;
    final deboColor = AppColors.deboFor(brightness);
    final warningColor = AppColors.warningFor(brightness);
    final accentColor = AppColors.accentFor(brightness);

    final heroBanner = Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: AppColors.heroIndigoGradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: AppColors.lightCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const HisabMateLogo(size: 48, onGradientHero: true),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'HisabMate',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.textStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.6,
                      ),
                    ),
                    Text(
                      'Hostel Ledger • Offline-First',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.textStyle(
                        color: Colors.white.withAlpha(215),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Never lose track of ৳40 tong tea or ৳50 rickshaw loans. Sync 1-on-1 Pabo/Debo, bKash/Nagad wallets, and your monthly hostel budget.',
            style: AppTheme.textStyle(
              color: Colors.white,
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.apricot,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              env.isNeonLive
                  ? 'Neon Cloud Sync • Offline-First'
                  : 'Offline-First Hostel Ledger',
              style: AppTheme.textStyle(
                color: AppColors.obsidian,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );

    final authControls = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_errorMessage != null) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: deboColor.withAlpha(24),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: deboColor.withAlpha(110),
              ),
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
                    _errorMessage!,
                    style: TextStyle(
                      color: deboColor,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        FilledButton.icon(
          onPressed: _isBusy ? null : _handleGoogleSignIn,
          icon: _isGoogleBusy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.login_rounded),
          label: const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Text(
              'Continue with Google',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
        if (_isGoogleBusy) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                    style: TextStyle(
                      fontSize: 12.5,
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
        ],
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const <ButtonSegment<bool>>[
                      ButtonSegment<bool>(
                        value: false,
                        label: Text(
                          'Sign in',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        icon: Icon(Icons.mail_outline_rounded, size: 18),
                      ),
                      ButtonSegment<bool>(
                        value: true,
                        label: Text(
                          'Register',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        icon: Icon(Icons.person_add_alt_1_rounded, size: 18),
                      ),
                    ],
                    selected: <bool>{_isRegisterMode},
                    onSelectionChanged: _isBusy
                        ? null
                        : (selection) {
                            setState(() {
                              _isRegisterMode = selection.first;
                              _errorMessage = null;
                            });
                          },
                  ),
                  const SizedBox(height: 14),
                  if (_isRegisterMode) ...[
                    TextFormField(
                      controller: _displayNameCtrl,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Display Name',
                        hintText: 'e.g. Iftekhar (Room 304)',
                        prefixIcon: Icon(Icons.badge_outlined),
                      ),
                      validator: (value) {
                        if (!_isRegisterMode) return null;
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
                  ],
                  TextFormField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      hintText: 'you@hostel.edu.bd',
                      prefixIcon: Icon(Icons.alternate_email_rounded),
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
                    textInputAction: _isRegisterMode
                        ? TextInputAction.next
                        : TextInputAction.done,
                    decoration: InputDecoration(
                      labelText: 'Password',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        onPressed: () {
                          setState(() {
                            _obscurePassword = !_obscurePassword;
                          });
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
                  if (_isRegisterMode) ...[
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _phoneCtrl,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'BD Phone (Optional)',
                        hintText: '017XXXXXXXX',
                        prefixIcon: Icon(Icons.phone_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _bkashCtrl,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.done,
                      decoration: const InputDecoration(
                        labelText: 'bKash Receipt Number (Optional)',
                        hintText: '017XXXXXXXX',
                        prefixIcon: Icon(Icons.payments_outlined),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: _isBusy ? null : _handleEmailSubmit,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: _isBusy
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                              ),
                            )
                          : Text(
                              _isRegisterMode
                                  ? 'Create Account with Email'
                                  : 'Sign in with Email',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: _isBusy ? null : _handleDemoMode,
          icon: Icon(
            Icons.bolt_rounded,
            color: warningColor,
          ),
          label: const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Try Instant Hostel Demo Mode',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          style: OutlinedButton.styleFrom(
            backgroundColor: brightness == Brightness.light
                ? AppColors.apricotSoft
                : AppColors.apricot.withAlpha(24),
            foregroundColor: brightness == Brightness.light
                ? AppColors.obsidian
                : AppColors.apricot,
            side: BorderSide(
              color: AppColors.apricot.withAlpha(180),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Offline-first • Powered by Neon Postgres • Instant Sync',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 6),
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
                color: colorScheme.onSurfaceVariant,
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

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 760;
            final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
            return Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(20, 20, 20, bottomInset + 24),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: isWide ? 880 : 460),
                  child: isWide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 5, child: heroBanner),
                            const SizedBox(width: 24),
                            Expanded(flex: 6, child: authControls),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            heroBanner,
                            const SizedBox(height: 18),
                            authControls,
                          ],
                        ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
