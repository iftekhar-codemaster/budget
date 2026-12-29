import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hisab_mate_logo.dart';

/// Crisp 4-color Google "G" brand mark rendered via [CustomPainter] for the
/// FinFlex-inspired social login stadium button.
class GoogleBrandMark extends StatelessWidget {
  const GoogleBrandMark({super.key, this.size = 20});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _GoogleGPainter()),
    );
  }
}

class _GoogleGPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final center = Offset(w / 2, h / 2);
    final strokeWidth = w * 0.19;
    final radius = (w - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt
      ..isAntiAlias = true;

    // Red top arc
    paint.color = const Color(0xFFEA4335);
    canvas.drawArc(rect, -2.55, 1.85, false, paint);

    // Yellow left arc
    paint.color = const Color(0xFFFBBC05);
    canvas.drawArc(rect, 2.32, 1.48, false, paint);

    // Green bottom arc
    paint.color = const Color(0xFF34A853);
    canvas.drawArc(rect, 0.72, 1.66, false, paint);

    // Blue bottom-right arc
    paint.color = const Color(0xFF4285F4);
    canvas.drawArc(rect, -0.05, 0.84, false, paint);

    // Blue horizontal crossbar
    final barPaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    final barHeight = strokeWidth;
    final barRect = Rect.fromLTWH(
      center.dx - strokeWidth * 0.05,
      center.dy - barHeight / 2,
      radius + strokeWidth / 2 + strokeWidth * 0.05,
      barHeight,
    );
    canvas.drawRect(barRect, barPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// FinFlex-inspired layered card & doodle illustration matching HisabMate's
/// indigo, apricot, obsidian, and mint palette.
class AuthOnboardingIllustration extends StatelessWidget {
  const AuthOnboardingIllustration({
    super.key,
    required this.stepIndex,
  });

  final int stepIndex;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final cardColor = isDark ? AppColors.darkCard : AppColors.lightSurface;
    final hairline = isDark
        ? Colors.white.withAlpha(32)
        : AppColors.obsidian.withAlpha(24);
    final ink = isDark ? Colors.white : AppColors.obsidian;

    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: 280,
          height: 200,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _IllustrationBackdropPainter(
                    stepIndex: stepIndex,
                    isDark: isDark,
                  ),
                ),
              ),
              switch (stepIndex) {
                0 => _KhataReceiptArtwork(
                    cardColor: cardColor,
                    hairline: hairline,
                    ink: ink,
                    isDark: isDark,
                  ),
                1 => _WalletCouplingArtwork(
                    cardColor: cardColor,
                    hairline: hairline,
                    ink: ink,
                    isDark: isDark,
                  ),
                _ => _SafePaceArtwork(
                    cardColor: cardColor,
                    hairline: hairline,
                    ink: ink,
                    isDark: isDark,
                  ),
              },
            ],
          ),
        ),
      ),
    );
  }
}

class _IllustrationBackdropPainter extends CustomPainter {
  const _IllustrationBackdropPainter({
    required this.stepIndex,
    required this.isDark,
  });

  final int stepIndex;
  final bool isDark;

  void _drawFourPointStar(
    Canvas canvas,
    Offset center,
    double outerR,
    Paint paint,
  ) {
    final innerR = outerR * 0.32;
    final path = Path();
    for (var i = 0; i < 8; i++) {
      final angle = (i * math.pi / 4) - math.pi / 2;
      final r = i.isEven ? outerR : innerR;
      final pt = Offset(
        center.dx + math.cos(angle) * r,
        center.dy + math.sin(angle) * r,
      );
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final indigoGlow = Paint()
      ..color = AppColors.indigoStart.withAlpha(isDark ? 42 : 24)
      ..style = PaintingStyle.fill;
    final apricotGlow = Paint()
      ..color = AppColors.apricot.withAlpha(isDark ? 36 : 58)
      ..style = PaintingStyle.fill;

    if (stepIndex == 0) {
      canvas.drawCircle(const Offset(132, 102), 78, indigoGlow);
      canvas.drawCircle(const Offset(202, 56), 34, apricotGlow);
    } else if (stepIndex == 1) {
      canvas.drawCircle(const Offset(150, 98), 80, apricotGlow);
      canvas.drawCircle(const Offset(78, 62), 38, indigoGlow);
    } else {
      canvas.drawCircle(const Offset(140, 100), 82, indigoGlow);
      canvas.drawCircle(const Offset(214, 146), 32, apricotGlow);
    }

    final starStroke = Paint()
      ..color = (isDark ? Colors.white : AppColors.obsidian).withAlpha(110)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeJoin = StrokeJoin.round;
    final starFill = Paint()
      ..color = AppColors.indigoStart.withAlpha(190)
      ..style = PaintingStyle.fill;
    final apricotDot = Paint()
      ..color = AppColors.apricot
      ..style = PaintingStyle.fill;

    _drawFourPointStar(canvas, const Offset(34, 46), 8, starStroke);
    _drawFourPointStar(canvas, const Offset(248, 42), 9, starFill);
    _drawFourPointStar(canvas, const Offset(242, 152), 7, starStroke);
    canvas.drawCircle(const Offset(40, 154), 4.5, apricotDot);

    final arcPaint = Paint()
      ..color = AppColors.indigoStart.withAlpha(120)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: const Offset(48, 92), radius: 24),
      2.1,
      1.1,
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _IllustrationBackdropPainter oldDelegate) {
    return oldDelegate.stepIndex != stepIndex || oldDelegate.isDark != isDark;
  }
}

class _KhataReceiptArtwork extends StatelessWidget {
  const _KhataReceiptArtwork({
    required this.cardColor,
    required this.hairline,
    required this.ink,
    required this.isDark,
  });

  final Color cardColor;
  final Color hairline;
  final Color ink;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        Transform.rotate(
          angle: -0.08,
          child: Container(
            width: 196,
            height: 132,
            margin: const EdgeInsets.only(right: 18, top: 20),
            decoration: BoxDecoration(
              color: AppColors.apricot,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: isDark ? Colors.white24 : AppColors.obsidian,
                width: 1.4,
              ),
            ),
          ),
        ),
        Transform.rotate(
          angle: 0.025,
          child: Container(
            width: 210,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: hairline, width: 1.4),
              boxShadow: isDark ? null : AppColors.lightCardShadow,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const HisabMateLogo(size: 28, borderRadius: 9),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Room 304 Khata',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.textStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: ink,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.mintSoft,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Pabo',
                        style: AppTheme.textStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: AppColors.mintPositive,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _ReceiptLine(label: 'Tong Tea', amount: '+৳40', ink: ink),
                const SizedBox(height: 6),
                _ReceiptLine(label: 'Rickshaw', amount: '+৳50', ink: ink),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.obsidian,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Net Receivable',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.textStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white.withAlpha(220),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '৳90',
                        style: AppTheme.textStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppColors.apricot,
                          fontFeatures: AppColors.tabularFigures,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          right: 16,
          top: 10,
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: AppColors.paboGreen,
              shape: BoxShape.circle,
              border: Border.all(color: cardColor, width: 2.5),
            ),
            child: const Icon(
              Icons.check_rounded,
              color: Colors.white,
              size: 16,
            ),
          ),
        ),
      ],
    );
  }
}

class _ReceiptLine extends StatelessWidget {
  const _ReceiptLine({
    required this.label,
    required this.amount,
    required this.ink,
  });

  final String label;
  final String amount;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(
          Icons.check_circle_rounded,
          color: AppColors.paboGreen,
          size: 14,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.textStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: ink.withAlpha(210),
            ),
          ),
        ),
        Text(
          amount,
          style: AppTheme.textStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            color: AppColors.mintPositive,
            fontFeatures: AppColors.tabularFigures,
          ),
        ),
      ],
    );
  }
}

class _WalletCouplingArtwork extends StatelessWidget {
  const _WalletCouplingArtwork({
    required this.cardColor,
    required this.hairline,
    required this.ink,
    required this.isDark,
  });

  final Color cardColor;
  final Color hairline;
  final Color ink;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _WalletRowBadge(
              cardColor: cardColor,
              hairline: hairline,
              ink: ink,
              dotColor: AppColors.handCashEmerald,
              name: 'Hand Cash',
              balance: '৳850',
              isDark: isDark,
            ),
            const SizedBox(height: 8),
            Transform.translate(
              offset: const Offset(10, 0),
              child: _WalletRowBadge(
                cardColor: cardColor,
                hairline: hairline,
                ink: ink,
                dotColor: AppColors.bkashPink,
                name: 'bKash',
                balance: '৳2,200',
                isDark: isDark,
              ),
            ),
            const SizedBox(height: 8),
            Transform.translate(
              offset: const Offset(-6, 0),
              child: _WalletRowBadge(
                cardColor: cardColor,
                hairline: hairline,
                ink: ink,
                dotColor: AppColors.nagadOrange,
                name: 'Nagad',
                balance: '৳400',
                isDark: isDark,
              ),
            ),
          ],
        ),
        Positioned(
          bottom: 4,
          right: 14,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.obsidian,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: Colors.white.withAlpha(32),
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.verified_rounded,
                  color: AppColors.apricot,
                  size: 14,
                ),
                const SizedBox(width: 5),
                Text(
                  'Loans ≠ Budget Spend',
                  style: AppTheme.textStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _WalletRowBadge extends StatelessWidget {
  const _WalletRowBadge({
    required this.cardColor,
    required this.hairline,
    required this.ink,
    required this.dotColor,
    required this.name,
    required this.balance,
    required this.isDark,
  });

  final Color cardColor;
  final Color hairline;
  final Color ink;
  final Color dotColor;
  final String name;
  final String balance;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 204,
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: hairline, width: 1.2),
        boxShadow: isDark ? null : AppColors.lightCardShadow,
      ),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.textStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
          ),
          Text(
            balance,
            style: AppTheme.textStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: ink,
              fontFeatures: AppColors.tabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}

class _SafePaceArtwork extends StatelessWidget {
  const _SafePaceArtwork({
    required this.cardColor,
    required this.hairline,
    required this.ink,
    required this.isDark,
  });

  final Color cardColor;
  final Color hairline;
  final Color ink;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        Container(
          width: 224,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: AppColors.heroIndigoGradient,
            borderRadius: BorderRadius.circular(24),
            boxShadow: isDark ? null : AppColors.lightCardShadow,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      'Safe today',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.textStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withAlpha(220),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(36),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: const BoxDecoration(
                                color: AppColors.paboGreen,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'On track · 12d',
                              maxLines: 1,
                              style: AppTheme.textStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '৳250',
                style: AppTheme.textStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  letterSpacing: -0.8,
                  fontFeatures: AppColors.tabularFigures,
                ),
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: 0.44,
                  minHeight: 7,
                  backgroundColor: Colors.white.withAlpha(56),
                  valueColor:
                      const AlwaysStoppedAnimation<Color>(AppColors.apricot),
                ),
              ),
            ],
          ),
        ),
        Positioned(
          bottom: 12,
          right: 16,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: hairline, width: 1.2),
              boxShadow: isDark ? null : AppColors.lightCardShadow,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_done_rounded,
                  color: AppColors.paboGreen,
                  size: 14,
                ),
                const SizedBox(width: 5),
                Text(
                  'Neon Cloud Sync',
                  style: AppTheme.textStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
