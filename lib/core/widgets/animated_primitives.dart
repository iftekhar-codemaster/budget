import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../utils/money.dart';

/// Tactile press-down scale wrapper using a translucent [Listener] so it never
/// competes with [InkWell] or [GestureDetector] in the gesture arena.
class PressScale extends StatefulWidget {
  const PressScale({
    super.key,
    required this.child,
    this.scale = 0.96,
    this.enabled = true,
    this.duration = AppMotion.instant,
    this.curve = AppMotion.decelerate,
  });

  final Widget child;
  final double scale;
  final bool enabled;
  final Duration duration;
  final Curve curve;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _pressed = false;

  void _setPressed(bool next) {
    if (_pressed == next || !mounted) return;
    setState(() => _pressed = next);
  }

  @override
  Widget build(BuildContext context) {
    final allowScale = widget.enabled && AppMotion.spatialEnabled(context);
    final targetScale = allowScale && _pressed ? widget.scale : 1.0;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: widget.enabled ? (_) => _setPressed(true) : null,
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: targetScale,
        duration: AppMotion.durationFor(context, widget.duration),
        curve: widget.curve,
        child: widget.child,
      ),
    );
  }
}

/// Displays an exact integer `paisa` amount formatted via [Money.format] with
/// tabular numerals, rolling smoothly via [IntTween] only when the value
/// changes (unless [animateFromZero] is explicitly set to `true`).
class AnimatedPaisaText extends StatelessWidget {
  const AnimatedPaisaText({
    super.key,
    required this.paisa,
    this.style,
    this.showPlusSign = false,
    this.animateFromZero = false,
    this.duration,
    this.maxLines,
    this.overflow,
    this.textAlign,
    this.prefix = '',
    this.suffix = '',
  });

  final int paisa;
  final TextStyle? style;
  final bool showPlusSign;
  final bool animateFromZero;
  final Duration? duration;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;
  final String prefix;
  final String suffix;

  TextStyle _resolvedStyle(BuildContext context) {
    final base = style ?? DefaultTextStyle.of(context).style;
    final existing = base.fontFeatures;
    if (existing == null || existing.isEmpty) {
      return base.copyWith(fontFeatures: AppColors.tabularFigures);
    }
    if (existing.contains(const FontFeature.tabularFigures())) {
      return base;
    }
    return base.copyWith(
      fontFeatures: <FontFeature>[
        ...existing,
        ...AppColors.tabularFigures,
      ],
    );
  }

  Widget _buildText(int value, TextStyle resolvedStyle) {
    return Text(
      '$prefix${Money.format(value, showPlusSign: showPlusSign)}$suffix',
      style: resolvedStyle,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
    );
  }

  @override
  Widget build(BuildContext context) {
    final resolvedStyle = _resolvedStyle(context);

    if (!AppMotion.spatialEnabled(context)) {
      return _buildText(paisa, resolvedStyle);
    }

    return TweenAnimationBuilder<int>(
      tween: IntTween(
        begin: animateFromZero ? 0 : paisa,
        end: paisa,
      ),
      duration: AppMotion.durationFor(context, duration ?? AppMotion.moneyRoll),
      curve: AppMotion.decelerate,
      builder: (context, animatedPaisa, _) =>
          _buildText(animatedPaisa, resolvedStyle),
    );
  }
}

/// Determinate rounded progress bar that smoothly tweens both value (clamped
/// to `0.0..1.0`) and optional active [color].
class AnimatedProgressBar extends StatelessWidget {
  const AnimatedProgressBar({
    super.key,
    required this.value,
    this.color,
    this.backgroundColor,
    this.minHeight = 6,
    this.borderRadius = const BorderRadius.all(Radius.circular(999)),
    this.duration = AppMotion.chart,
    this.curve = AppMotion.decelerate,
    this.animateFromZero = false,
  });

  final double value;
  final Color? color;
  final Color? backgroundColor;
  final double minHeight;
  final BorderRadiusGeometry borderRadius;
  final Duration duration;
  final Curve curve;
  final bool animateFromZero;

  @override
  Widget build(BuildContext context) {
    final clamped = value.isFinite ? value.clamp(0.0, 1.0) : 0.0;
    final effectiveDuration = AppMotion.durationFor(context, duration);

    return ClipRRect(
      borderRadius: borderRadius,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(
          begin: animateFromZero ? 0.0 : clamped,
          end: clamped,
        ),
        duration: effectiveDuration,
        curve: curve,
        builder: (context, animatedValue, _) {
          if (color == null) {
            return LinearProgressIndicator(
              value: animatedValue,
              minHeight: minHeight,
              backgroundColor: backgroundColor,
            );
          }

          return TweenAnimationBuilder<Color?>(
            tween: ColorTween(begin: color, end: color),
            duration: effectiveDuration,
            curve: curve,
            builder: (context, animatedColor, _) {
              return LinearProgressIndicator(
                value: animatedValue,
                minHeight: minHeight,
                color: animatedColor,
                backgroundColor: backgroundColor,
              );
            },
          );
        },
      ),
    );
  }
}

/// Single-child fade switcher that immediately replaces its child when key or
/// runtimeType changes and runs a crisp single-shot [FadeTransition].
///
/// Because only ONE child subtree exists at any moment, rapid A→B→A toggling
/// can never trigger `Duplicate keys found.`, `_dependents.isEmpty`, or
/// multi-child `Stack` overflows.
class SingleChildFade extends StatefulWidget {
  const SingleChildFade({
    super.key,
    required this.child,
    this.duration = AppMotion.snappy,
    this.curve = AppMotion.decelerate,
  });

  final Widget child;
  final Duration duration;
  final Curve curve;

  @override
  State<SingleChildFade> createState() => _SingleChildFadeState();
}

class _SingleChildFadeState extends State<SingleChildFade>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late CurvedAnimation _opacity;
  Duration _effectiveDuration = AppMotion.snappy;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
      value: 1.0,
    );
    _opacity = CurvedAnimation(parent: _controller, curve: widget.curve);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _effectiveDuration = AppMotion.durationFor(context, widget.duration);
    if (_effectiveDuration == Duration.zero && _controller.value < 1.0) {
      _controller.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant SingleChildFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.curve != widget.curve) {
      _opacity.dispose();
      _opacity = CurvedAnimation(parent: _controller, curve: widget.curve);
    }
    _effectiveDuration = AppMotion.durationFor(context, widget.duration);
    if (!Widget.canUpdate(oldWidget.child, widget.child)) {
      if (_effectiveDuration == Duration.zero) {
        _controller.value = 1.0;
      } else {
        _controller.duration = _effectiveDuration;
        _controller.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _opacity.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final effectiveDuration = AppMotion.durationFor(context, widget.duration);
    if (effectiveDuration == Duration.zero) {
      return widget.child;
    }
    return FadeTransition(
      opacity: _opacity,
      child: widget.child,
    );
  }
}

/// Composes [AnimatedSize] with a single-child [FadeTransition] anchored at
/// [alignment] so conditional banners, form fields, and resolved cards
/// expand/collapse smoothly without ever mounting duplicate-keyed subtrees.
class SmoothSizeSwitcher extends StatefulWidget {
  const SmoothSizeSwitcher({
    super.key,
    required this.child,
    this.duration = AppMotion.state,
    this.reverseDuration,
    this.alignment = Alignment.topCenter,
    this.clipBehavior = Clip.antiAlias,
  });

  final Widget child;
  final Duration duration;
  final Duration? reverseDuration;
  final AlignmentGeometry alignment;
  final Clip clipBehavior;

  @override
  State<SmoothSizeSwitcher> createState() => _SmoothSizeSwitcherState();
}

class _SmoothSizeSwitcherState extends State<SmoothSizeSwitcher>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final CurvedAnimation _opacity;
  Duration _effectiveDuration = AppMotion.state;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
      value: 1.0,
    );
    _opacity = CurvedAnimation(
      parent: _controller,
      curve: AppMotion.decelerate,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _effectiveDuration = AppMotion.durationFor(context, widget.duration);
    if (_effectiveDuration == Duration.zero && _controller.value < 1.0) {
      _controller.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant SmoothSizeSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    _effectiveDuration = AppMotion.durationFor(context, widget.duration);
    if (!Widget.canUpdate(oldWidget.child, widget.child)) {
      if (_effectiveDuration == Duration.zero) {
        _controller.value = 1.0;
      } else {
        _controller.duration = _effectiveDuration;
        _controller.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _opacity.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final effectiveDuration = AppMotion.durationFor(context, widget.duration);
    if (effectiveDuration == Duration.zero) {
      return widget.child;
    }
    final effectiveReverse = AppMotion.durationFor(
      context,
      widget.reverseDuration ?? widget.duration,
    );

    return AnimatedSize(
      duration: effectiveDuration,
      reverseDuration: effectiveReverse,
      curve: AppMotion.decelerate,
      alignment: widget.alignment,
      clipBehavior: widget.clipBehavior,
      child: FadeTransition(
        opacity: _opacity,
        child: widget.child,
      ),
    );
  }
}

/// Directional horizontal step transition with subtle slide + fade.
///
/// Uses a single-child [AnimationController] so rapid step toggling can never
/// collide on `GlobalKey`s or `ValueKey`s. Falls back to a pure opacity fade
/// (zero [SlideTransition]) when reduced animations are enabled.
class DirectionalStepSwitcher extends StatefulWidget {
  const DirectionalStepSwitcher({
    super.key,
    required this.isForward,
    required this.child,
    this.duration = AppMotion.layout,
    this.reverseDuration,
    this.alignment = Alignment.topCenter,
  });

  final bool isForward;
  final Widget child;
  final Duration duration;
  final Duration? reverseDuration;
  final AlignmentGeometry alignment;

  @override
  State<DirectionalStepSwitcher> createState() =>
      _DirectionalStepSwitcherState();
}

class _DirectionalStepSwitcherState extends State<DirectionalStepSwitcher>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final CurvedAnimation _progress;
  late Animation<Offset> _slide;
  bool _spatial = true;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
      value: 1.0,
    );
    _progress = CurvedAnimation(
      parent: _controller,
      curve: AppMotion.decelerate,
    );
    _slide = _buildSlide(widget.isForward);
  }

  Animation<Offset> _buildSlide(bool isForward) {
    return Tween<Offset>(
      begin: Offset(isForward ? 0.06 : -0.06, 0),
      end: Offset.zero,
    ).animate(_progress);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _spatial = AppMotion.spatialEnabled(context);
  }

  @override
  void didUpdateWidget(covariant DirectionalStepSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    final childChanged = !Widget.canUpdate(oldWidget.child, widget.child);
    if (oldWidget.isForward != widget.isForward || childChanged) {
      _slide = _buildSlide(widget.isForward);
    }
    if (childChanged) {
      final effectiveDuration = _spatial ? widget.duration : AppMotion.snappy;
      _controller.duration = effectiveDuration;
      if (effectiveDuration == Duration.zero) {
        _controller.value = 1.0;
      } else {
        _controller.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spatial = AppMotion.spatialEnabled(context);
    _spatial = spatial;

    final fade = FadeTransition(
      opacity: _progress,
      child: widget.child,
    );

    if (!spatial) {
      return fade;
    }

    return SlideTransition(
      position: _slide,
      child: fade,
    );
  }
}

/// Single-shot entrance reveal (opacity + subtle vertical translate) using an
/// [AnimationController] interval instead of [Future.delayed] so tests settle
/// deterministically and zero pending timers are created.
///
/// Under reduced motion, skips the spatial translate and stagger delay.
class EntranceReveal extends StatefulWidget {
  const EntranceReveal({
    super.key,
    required this.child,
    this.index = 0,
    this.duration = AppMotion.layout,
    this.offsetY = 10.0,
    this.delayStep = const Duration(milliseconds: 35),
    this.maxDelay = const Duration(milliseconds: 175),
  });

  final Widget child;
  final int index;
  final Duration duration;
  final double offsetY;
  final Duration delayStep;
  final Duration maxDelay;

  @override
  State<EntranceReveal> createState() => _EntranceRevealState();
}

class _EntranceRevealState extends State<EntranceReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  CurvedAnimation? _progress;
  bool _started = false;
  bool _spatial = true;

  Duration get _cappedDelay {
    final safeIndex = widget.index < 0 ? 0 : widget.index;
    final rawMs = safeIndex * widget.delayStep.inMilliseconds;
    final cappedMs = rawMs > widget.maxDelay.inMilliseconds
        ? widget.maxDelay.inMilliseconds
        : rawMs;
    return Duration(milliseconds: cappedMs);
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextSpatial = AppMotion.spatialEnabled(context);
    _spatial = nextSpatial;

    if (!_started) {
      _started = true;
      if (!nextSpatial) {
        _controller.value = 1.0;
        return;
      }

      final delay = _cappedDelay;
      final totalMs = delay.inMilliseconds + widget.duration.inMilliseconds;
      if (totalMs <= 0) {
        _controller.value = 1.0;
        return;
      }

      _controller.duration = Duration(milliseconds: totalMs);
      final beginFraction = delay.inMilliseconds / totalMs;
      _progress = CurvedAnimation(
        parent: _controller,
        curve: Interval(beginFraction, 1.0, curve: AppMotion.decelerate),
      );
      _controller.forward();
    } else if (!nextSpatial && _controller.value < 1.0) {
      _controller.value = 1.0;
    }
  }

  @override
  void dispose() {
    _progress?.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final progress = _progress;
    if (!_spatial || progress == null) {
      return widget.child;
    }

    return AnimatedBuilder(
      animation: progress,
      child: widget.child,
      builder: (context, child) {
        final t = progress.value.clamp(0.0, 1.0);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, widget.offsetY * (1.0 - t)),
            child: child,
          ),
        );
      },
    );
  }
}
