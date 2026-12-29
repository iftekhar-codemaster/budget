import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:hisab_mate/app.dart';
import 'package:hisab_mate/core/theme/app_motion.dart';
import 'package:hisab_mate/core/theme/app_theme.dart';
import 'package:hisab_mate/core/widgets/animated_primitives.dart';
import 'package:hisab_mate/core/widgets/counterparty_resolution_card.dart';
import 'package:hisab_mate/data/mock/hostel_seed_data.dart';
import 'package:hisab_mate/data/mock/in_memory_repositories.dart';
import 'package:hisab_mate/data/providers/repository_providers.dart';
import 'package:hisab_mate/domain/enums/ledger_enums.dart';
import 'package:hisab_mate/domain/models/budget_plan.dart';
import 'package:hisab_mate/domain/models/contact_person.dart';
import 'package:hisab_mate/domain/models/loan_entry.dart';
import 'package:hisab_mate/domain/repositories/budget_repository.dart';
import 'package:hisab_mate/domain/repositories/loan_repository.dart';
import 'package:hisab_mate/features/budget/presentation/budget_screen.dart';
import 'package:hisab_mate/features/budget/presentation/widgets/budget_plan_editor_sheet.dart';
import 'package:hisab_mate/features/budget/presentation/widgets/safe_to_spend_gauge.dart';
import 'package:hisab_mate/features/onboarding/presentation/setup_wizard_screen.dart';
import 'package:hisab_mate/features/wallets/presentation/wallets_screen.dart';
import 'package:hisab_mate/features/wallets/presentation/widgets/wallet_swap_module.dart';

void main() {
  Widget wrap(Widget child, {bool disableAnimations = false}) {
    return MaterialApp(
      theme: AppTheme.light,
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: Scaffold(body: Center(child: child)),
      ),
    );
  }

  group('AppMotion tokens & helpers', () {
    test('durations follow Operate-mode hierarchy (exit faster than sheet enter)', () {
      expect(AppMotion.instant.inMilliseconds, 110);
      expect(AppMotion.snappy.inMilliseconds, 160);
      expect(AppMotion.state.inMilliseconds, 220);
      expect(AppMotion.layout.inMilliseconds, 300);
      expect(AppMotion.chart.inMilliseconds, 460);
      expect(AppMotion.state < AppMotion.sheetEnter, isTrue);
    });

    testWidgets('helpers respect MediaQuery.disableAnimations', (tester) async {
      late Duration normalDuration;
      late Duration reducedDuration;
      late bool normalSpatial;
      late bool reducedSpatial;
      late AnimationStyle normalSheet;
      late AnimationStyle reducedSheet;
      late AnimationStyle normalTheme;
      late AnimationStyle reducedTheme;

      await tester.pumpWidget(
        MaterialApp(
          home: Column(
            children: [
              MediaQuery(
                data: const MediaQueryData(disableAnimations: false),
                child: Builder(
                  builder: (context) {
                    normalDuration =
                        AppMotion.durationFor(context, AppMotion.layout);
                    normalSpatial = AppMotion.spatialEnabled(context);
                    normalSheet = AppMotion.sheetStyle(context);
                    normalTheme = AppMotion.themeStyle(context);
                    return const SizedBox();
                  },
                ),
              ),
              MediaQuery(
                data: const MediaQueryData(disableAnimations: true),
                child: Builder(
                  builder: (context) {
                    reducedDuration =
                        AppMotion.durationFor(context, AppMotion.layout);
                    reducedSpatial = AppMotion.spatialEnabled(context);
                    reducedSheet = AppMotion.sheetStyle(context);
                    reducedTheme = AppMotion.themeStyle(context);
                    return const SizedBox();
                  },
                ),
              ),
            ],
          ),
        ),
      );

      expect(normalDuration, AppMotion.layout);
      expect(reducedDuration, Duration.zero);
      expect(normalSpatial, isTrue);
      expect(reducedSpatial, isFalse);
      expect(normalSheet.duration, const Duration(milliseconds: 320));
      expect(normalSheet.reverseDuration, const Duration(milliseconds: 220));
      expect(reducedSheet, AnimationStyle.noAnimation);
      expect(normalTheme.duration, AppMotion.state);
      expect(reducedTheme, AnimationStyle.noAnimation);
    });

    test('AppTheme configures platform pageTransitionsTheme safely', () {
      for (final theme in <ThemeData>[AppTheme.light, AppTheme.dark]) {
        final builders = theme.pageTransitionsTheme.builders;
        expect(
          builders[TargetPlatform.android],
          isA<PredictiveBackPageTransitionsBuilder>(),
        );
        expect(
          builders[TargetPlatform.linux],
          isA<FadeForwardsPageTransitionsBuilder>(),
        );
        expect(
          builders[TargetPlatform.windows],
          isA<FadeForwardsPageTransitionsBuilder>(),
        );
        expect(
          builders[TargetPlatform.fuchsia],
          isA<FadeForwardsPageTransitionsBuilder>(),
        );
        // iOS & macOS keep default native swipe-back builders.
        expect(builders[TargetPlatform.iOS], isNotNull);
        expect(builders[TargetPlatform.macOS], isNotNull);
      }
    });
  });

  group('AnimatedPaisaText', () {
    testWidgets(
      'initial mount shows real balance immediately without ৳0 flash and applies tabularFigures',
      (tester) async {
        await tester.pumpWidget(
          wrap(
            const AnimatedPaisaText(
              paisa: 291000,
              prefix: 'Net ',
              suffix: ' Tk',
            ),
          ),
        );

        expect(find.text('Net ৳2,910 Tk'), findsOneWidget);
        expect(find.textContaining('৳0'), findsNothing);

        final text = tester.widget<Text>(find.text('Net ৳2,910 Tk'));
        expect(
          text.style?.fontFeatures,
          contains(const FontFeature.tabularFigures()),
        );
      },
    );

    testWidgets(
      'rolls smoothly via IntTween when paisa changes and settles to exact Money.format',
      (tester) async {
        final amount = ValueNotifier<int>(100000);
        addTearDown(amount.dispose);

        await tester.pumpWidget(
          wrap(
            ValueListenableBuilder<int>(
              valueListenable: amount,
              builder: (_, paisa, _) => AnimatedPaisaText(
                paisa: paisa,
                showPlusSign: true,
              ),
            ),
          ),
        );

        expect(find.text('+৳1,000'), findsOneWidget);

        amount.value = 150050;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));

        // Mid-transition should be between ৳1,000 and ৳1,500.50 (not jumped instantly).
        expect(find.text('+৳1,000'), findsNothing);
        expect(find.text('+৳1,500.50'), findsNothing);
        expect(find.byType(TweenAnimationBuilder<int>), findsOneWidget);

        await tester.pumpAndSettle();
        expect(find.text('+৳1,500.50'), findsOneWidget);
      },
    );

    testWidgets('animateFromZero: true counts up from ৳0 to target',
        (tester) async {
      await tester.pumpWidget(
        wrap(
          const AnimatedPaisaText(
            paisa: 50000,
            animateFromZero: true,
          ),
        ),
      );

      expect(find.text('৳0'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('৳500'), findsOneWidget);
    });

    testWidgets(
      'renders plain Text with exact formatted value when disableAnimations is true',
      (tester) async {
        await tester.pumpWidget(
          wrap(
            const AnimatedPaisaText(paisa: -1850),
            disableAnimations: true,
          ),
        );

        expect(find.text('-৳18.50'), findsOneWidget);
        expect(find.byType(TweenAnimationBuilder<int>), findsNothing);
      },
    );
  });

  group('PressScale', () {
    testWidgets(
      'scales on press without blocking InkWell.onTap',
      (tester) async {
        var tapped = 0;

        await tester.pumpWidget(
          wrap(
            PressScale(
              scale: 0.94,
              child: InkWell(
                onTap: () => tapped++,
                child: const SizedBox(
                  width: 120,
                  height: 48,
                  child: Center(child: Text('Tap Me')),
                ),
              ),
            ),
          ),
        );

        final gesture =
            await tester.startGesture(tester.getCenter(find.text('Tap Me')));
        await tester.pumpAndSettle();

        final pressedScale =
            tester.widget<AnimatedScale>(find.byType(AnimatedScale));
        expect(pressedScale.scale, 0.94);

        await gesture.up();
        await tester.pumpAndSettle();

        final releasedScale =
            tester.widget<AnimatedScale>(find.byType(AnimatedScale));
        expect(releasedScale.scale, 1.0);
        expect(tapped, 1);
      },
    );

    testWidgets('stays unscaled when disabled or disableAnimations is true',
        (tester) async {
      await tester.pumpWidget(
        wrap(
          const PressScale(
            enabled: false,
            scale: 0.9,
            child: Text('Disabled'),
          ),
        ),
      );
      final g1 =
          await tester.startGesture(tester.getCenter(find.text('Disabled')));
      await tester.pumpAndSettle();
      expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1.0);
      await g1.up();

      await tester.pumpWidget(
        wrap(
          const PressScale(
            scale: 0.9,
            child: Text('Reduced'),
          ),
          disableAnimations: true,
        ),
      );
      final g2 =
          await tester.startGesture(tester.getCenter(find.text('Reduced')));
      await tester.pumpAndSettle();
      expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1.0);
      await g2.up();
    });
  });

  group('AnimatedProgressBar', () {
    testWidgets('clamps values cleanly and settles determinately',
        (tester) async {
      await tester.pumpWidget(
        wrap(
          const SizedBox(
            width: 200,
            child: AnimatedProgressBar(
              value: 1.8,
              color: Colors.green,
              backgroundColor: Colors.black12,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      final bar = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(bar.value, 1.0);

      await tester.pumpWidget(
        wrap(
          const SizedBox(
            width: 200,
            child: AnimatedProgressBar(
              value: double.nan,
              color: Colors.red,
            ),
          ),
          disableAnimations: true,
        ),
      );

      await tester.pump();
      final nanBar = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(nanBar.value, 0.0);
    });
  });

  group('SmoothSizeSwitcher', () {
    testWidgets('swaps keyed children and settles cleanly in both motion modes',
        (tester) async {
      final expanded = ValueNotifier<bool>(false);
      addTearDown(expanded.dispose);

      Widget buildHost({required bool disableAnimations}) {
        return wrap(
          ValueListenableBuilder<bool>(
            valueListenable: expanded,
            builder: (_, isExpanded, _) => SmoothSizeSwitcher(
              child: isExpanded
                  ? const SizedBox(
                      key: ValueKey('big'),
                      width: 200,
                      height: 120,
                      child: Text('Expanded'),
                    )
                  : const SizedBox(
                      key: ValueKey('small'),
                      width: 200,
                      height: 40,
                      child: Text('Collapsed'),
                    ),
            ),
          ),
          disableAnimations: disableAnimations,
        );
      }

      await tester.pumpWidget(buildHost(disableAnimations: false));
      expect(find.text('Collapsed'), findsOneWidget);

      expanded.value = true;
      await tester.pumpAndSettle();
      expect(find.text('Expanded'), findsOneWidget);
      expect(find.text('Collapsed'), findsNothing);

      await tester.pumpWidget(buildHost(disableAnimations: true));
      expanded.value = false;
      await tester.pumpAndSettle();
      expect(find.text('Collapsed'), findsOneWidget);
    });
  });

  group('DirectionalStepSwitcher', () {
    testWidgets(
      'slides directionally normally and crossfades without SlideTransition under reduced motion',
      (tester) async {
        final step = ValueNotifier<int>(0);
        addTearDown(step.dispose);

        await tester.pumpWidget(
          wrap(
            ValueListenableBuilder<int>(
              valueListenable: step,
              builder: (_, value, _) => DirectionalStepSwitcher(
                isForward: value > 0,
                child: SizedBox(
                  key: ValueKey<int>(value),
                  width: 200,
                  height: 80,
                  child: Text('Step $value'),
                ),
              ),
            ),
          ),
        );

        step.value = 1;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(
          find.descendant(
            of: find.byType(DirectionalStepSwitcher),
            matching: find.byType(SlideTransition),
          ),
          findsWidgets,
        );
        await tester.pumpAndSettle();
        expect(find.text('Step 1'), findsOneWidget);

        // Under reduced motion: pure crossfade, zero SlideTransition.
        await tester.pumpWidget(
          wrap(
            ValueListenableBuilder<int>(
              valueListenable: step,
              builder: (_, value, _) => DirectionalStepSwitcher(
                isForward: false,
                child: SizedBox(
                  key: ValueKey<int>(value),
                  width: 200,
                  height: 80,
                  child: Text('Step $value'),
                ),
              ),
            ),
            disableAnimations: true,
          ),
        );

        step.value = 0;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 40));

        expect(
          find.descendant(
            of: find.byType(DirectionalStepSwitcher),
            matching: find.byType(SlideTransition),
          ),
          findsNothing,
        );
        await tester.pumpAndSettle();
        expect(find.text('Step 0'), findsOneWidget);
      },
    );
  });

  group('EntranceReveal', () {
    testWidgets(
      'animates opacity and vertical offset once with capped delay and no pending timers',
      (tester) async {
        await tester.pumpWidget(
          wrap(
            const EntranceReveal(
              index: 20, // Tests delay capping cleanly
              offsetY: 10,
              child: Text('Hero'),
            ),
          ),
        );

        final startOpacity = tester.widget<Opacity>(find.byType(Opacity));
        expect(startOpacity.opacity, 0.0);

        await tester.pumpAndSettle();

        final endOpacity = tester.widget<Opacity>(find.byType(Opacity));
        expect(endOpacity.opacity, 1.0);
        final transform = tester.widget<Transform>(find.byType(Transform).first);
        expect(transform.transform.getTranslation().y, 0.0);
      },
    );

    testWidgets(
      'skips spatial translate and delay when disableAnimations is true',
      (tester) async {
        await tester.pumpWidget(
          wrap(
            const EntranceReveal(
              index: 5,
              offsetY: 12,
              child: Text('Static Hero'),
            ),
            disableAnimations: true,
          ),
        );

        expect(find.text('Static Hero'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(EntranceReveal),
            matching: find.byType(Transform),
          ),
          findsNothing,
        );
        await tester.pumpAndSettle();
      },
    );
  });

  group('AppShellScreen sliding pill & Offstage isolation', () {
    for (final size in const <Size>[
      Size(320, 640),
      Size(360, 800),
      Size(840, 900),
    ]) {
      testWidgets(
        'slides indicator cleanly across all 5 tabs with zero overflow at ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          final errors = <FlutterErrorDetails>[];
          final prevOnError = FlutterError.onError;
          FlutterError.onError = (details) => errors.add(details);
          try {
            final store = InMemoryHostelStore(
              seedClock: DateTime(2026, 12, 15, 14, 0),
            );
            await tester.pumpWidget(
              ProviderScope(
                overrides: [inMemoryStoreProvider.overrideWithValue(store)],
                child: const HisabMateApp(),
              ),
            );
            await tester.pumpAndSettle();

            final navStack = find
                .ancestor(
                  of: find.byKey(const ValueKey('nav_home')),
                  matching: find.byType(Stack),
                )
                .first;
            final navPillFinder = find.descendant(
              of: navStack,
              matching: find.byType(AnimatedPositioned),
            );

            final homeLeft = tester
                .widget<AnimatedPositioned>(navPillFinder)
                .left!;
            expect(homeLeft, 0.0);

            // Tap Wallets tab: verify indicator moves right AND Dashboard is Offstage.
            await tester.tap(find.byKey(const ValueKey('nav_wallets')));
            await tester.pumpAndSettle();
            final walletsLeft = tester
                .widget<AnimatedPositioned>(navPillFinder)
                .left!;
            expect(walletsLeft, greaterThan(homeLeft));
            expect(find.text('Quick Log'), findsNothing);

            // Verify Profile tab aligns cleanly at the far right.
            await tester.tap(find.byKey(const ValueKey('nav_profile')));
            await tester.pumpAndSettle();
            final profileLeft = tester
                .widget<AnimatedPositioned>(navPillFinder)
                .left!;
            expect(profileLeft, greaterThan(walletsLeft));

            // Back to Home aligns cleanly at left == 0.
            await tester.tap(find.byKey(const ValueKey('nav_home')));
            await tester.pumpAndSettle();
            expect(
              tester.widget<AnimatedPositioned>(navPillFinder).left,
              0.0,
            );
          } finally {
            FlutterError.onError = prevOnError;
          }

          expect(
            errors,
            isEmpty,
            reason: errors.map((e) => e.exceptionAsString()).join('\n'),
          );
        },
      );
    }
  });

  group('R4 Remediation: Rapid-toggle safety, overflows & error handling', () {
    testWidgets(
      'SmoothSizeSwitcher, DirectionalStepSwitcher, and SingleChildFade handle rapid A->B->A->B @ 16ms with GlobalKeys and zero errors',
      (tester) async {
        final keyA = GlobalKey<FormState>(debugLabel: 'formA');
        final keyB = GlobalKey<FormState>(debugLabel: 'formB');
        final toggle = ValueNotifier<bool>(false);
        final errors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        addTearDown(toggle.dispose);
        FlutterError.onError = (details) => errors.add(details);

        try {
          await tester.pumpWidget(
            wrap(
              ValueListenableBuilder<bool>(
                valueListenable: toggle,
                builder: (_, isB, _) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SmoothSizeSwitcher(
                      child: isB
                          ? Form(
                              key: keyB,
                              child: const SizedBox(
                                height: 60,
                                child: Text('SizeB'),
                              ),
                            )
                          : Form(
                              key: keyA,
                              child: const SizedBox(
                                height: 30,
                                child: Text('SizeA'),
                              ),
                            ),
                    ),
                    DirectionalStepSwitcher(
                      isForward: isB,
                      child: KeyedSubtree(
                        key: ValueKey<bool>(isB),
                        child: Text(isB ? 'StepB' : 'StepA'),
                      ),
                    ),
                    SingleChildFade(
                      child: Text(
                        isB ? 'FadeB' : 'FadeA',
                        key: ValueKey<bool>(isB),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );

          for (var i = 0; i < 8; i++) {
            toggle.value = !toggle.value;
            await tester.pump(const Duration(milliseconds: 16));
          }
          await tester.pumpAndSettle();

          // Reduced motion: zero SlideTransition inside DirectionalStepSwitcher.
          await tester.pumpWidget(
            wrap(
              ValueListenableBuilder<bool>(
                valueListenable: toggle,
                builder: (_, isB, _) => DirectionalStepSwitcher(
                  isForward: isB,
                  child: KeyedSubtree(
                    key: ValueKey<bool>(isB),
                    child: Text(isB ? 'StepB' : 'StepA'),
                  ),
                ),
              ),
              disableAnimations: true,
            ),
          );
          toggle.value = !toggle.value;
          await tester.pump(const Duration(milliseconds: 16));
          expect(
            find.descendant(
              of: find.byType(DirectionalStepSwitcher),
              matching: find.byType(SlideTransition),
            ),
            findsNothing,
          );
          await tester.pumpAndSettle();
        } finally {
          FlutterError.onError = prevOnError;
        }

        expect(
          errors,
          isEmpty,
          reason: errors.map((e) => e.exceptionAsString()).join('\n'),
        );
      },
    );

    testWidgets(
      'WalletSwapModule swap_toggle_btn 5x @ 40ms produces 0 errors and turns == start + 2.5',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final errors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (details) => errors.add(details);
        try {
          final store = InMemoryHostelStore(
            seedClock: DateTime(2026, 12, 15, 14, 0),
          );
          await tester.pumpWidget(
            ProviderScope(
              overrides: [inMemoryStoreProvider.overrideWithValue(store)],
              child: MaterialApp(
                theme: AppTheme.light,
                home: const Scaffold(
                  body: SingleChildScrollView(
                    padding: EdgeInsets.all(16),
                    child: WalletSwapModule(),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final swapBtn = find.byKey(const ValueKey<String>('swap_toggle_btn'));
          final rotationFinder = find.descendant(
            of: swapBtn,
            matching: find.byType(AnimatedRotation),
          );
          final startTurns =
              tester.widget<AnimatedRotation>(rotationFinder).turns;

          for (var i = 0; i < 5; i++) {
            await tester.tap(swapBtn);
            await tester.pump(const Duration(milliseconds: 40));
          }

          final endTurns =
              tester.widget<AnimatedRotation>(rotationFinder).turns;
          expect(endTurns, closeTo(startTurns + 2.5, 0.0001));
          await tester.pumpAndSettle();
        } finally {
          FlutterError.onError = prevOnError;
        }

        expect(
          errors,
          isEmpty,
          reason: errors.map((e) => e.exceptionAsString()).join('\n'),
        );
      },
    );

    testWidgets(
      'WalletSwapModule fee toggle 6x @ 30ms produces 0 errors',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final errors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (details) => errors.add(details);
        try {
          final store = InMemoryHostelStore(
            seedClock: DateTime(2026, 12, 15, 14, 0),
          );
          await tester.pumpWidget(
            ProviderScope(
              overrides: [inMemoryStoreProvider.overrideWithValue(store)],
              child: MaterialApp(
                theme: AppTheme.light,
                home: const Scaffold(
                  body: SingleChildScrollView(
                    padding: EdgeInsets.all(16),
                    child: WalletSwapModule(),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final zeroFee =
              find.byKey(const ValueKey<String>('swap_zero_fee_btn'));
          final trackFee =
              find.byKey(const ValueKey<String>('swap_track_fee_btn'));

          for (var i = 0; i < 6; i++) {
            await tester.tap(i.isEven ? zeroFee : trackFee);
            await tester.pump(const Duration(milliseconds: 30));
          }
          await tester.pumpAndSettle();
        } finally {
          FlutterError.onError = prevOnError;
        }

        expect(
          errors,
          isEmpty,
          reason: errors.map((e) => e.exceptionAsString()).join('\n'),
        );
      },
    );

    testWidgets(
      'SetupWizardScreen rapid 0->1->0->1->2->1->0 @ 16ms produces 0 GlobalKey or overflow errors',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final errors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (details) => errors.add(details);
        try {
          final store = InMemoryHostelStore(
            seedClock: DateTime(2026, 12, 15, 14, 0),
          );
          await tester.pumpWidget(
            ProviderScope(
              overrides: [inMemoryStoreProvider.overrideWithValue(store)],
              child: MaterialApp(
                theme: AppTheme.light,
                home: const SetupWizardScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          Future<void> tapContinue() async {
            final btn = tester.widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Continue'),
            );
            btn.onPressed?.call();
            await tester.pump(const Duration(milliseconds: 16));
          }

          Future<void> tapBack() async {
            final btn = tester.widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Back'),
            );
            btn.onPressed?.call();
            await tester.pump(const Duration(milliseconds: 16));
          }

          await tapContinue(); // 0 -> 1
          await tapBack(); // 1 -> 0
          await tapContinue(); // 0 -> 1
          await tapContinue(); // 1 -> 2
          await tapBack(); // 2 -> 1
          await tapBack(); // 1 -> 0
          await tester.pumpAndSettle();
        } finally {
          FlutterError.onError = prevOnError;
        }

        expect(
          errors,
          isEmpty,
          reason: errors.map((e) => e.exceptionAsString()).join('\n'),
        );
      },
    );

    for (final config in const <({Size size, double scale, String label})>[
      (size: Size(320, 640), scale: 1.0, label: '320x640 @ 1.0x'),
      (size: Size(320, 640), scale: 1.3, label: '320x640 @ 1.3x'),
      (size: Size(360, 800), scale: 1.3, label: '360x800 @ 1.3x'),
    ]) {
      testWidgets(
        'WalletSwapModule standalone + scrolled WalletsScreen with overdraft has 0 overflows at ${config.label}',
        (tester) async {
          tester.view.physicalSize = config.size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          final errors = <FlutterErrorDetails>[];
          final prevOnError = FlutterError.onError;
          FlutterError.onError = (details) => errors.add(details);
          try {
            final store = InMemoryHostelStore(
              seedClock: DateTime(2026, 12, 15, 14, 0),
            );
            // Standalone WalletSwapModule with overdraft amount.
            await tester.pumpWidget(
              ProviderScope(
                overrides: [inMemoryStoreProvider.overrideWithValue(store)],
                child: MaterialApp(
                  theme: AppTheme.light,
                  home: MediaQuery(
                    data: MediaQueryData(
                      size: config.size,
                      textScaler: TextScaler.linear(config.scale),
                    ),
                    child: const Scaffold(
                      body: SingleChildScrollView(
                        padding: EdgeInsets.all(16),
                        child: WalletSwapModule(),
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            await tester.enterText(
              find.byKey(const ValueKey<String>('swap_amount_field')),
              '9999999',
            );
            await tester.pumpAndSettle();

            // Full WalletsScreen scrolled down to WalletSwapModule.
            await tester.pumpWidget(
              ProviderScope(
                overrides: [inMemoryStoreProvider.overrideWithValue(store)],
                child: MaterialApp(
                  theme: AppTheme.light,
                  home: MediaQuery(
                    data: MediaQueryData(
                      size: config.size,
                      textScaler: TextScaler.linear(config.scale),
                    ),
                    child: const WalletsScreen(),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            final listView = find.byType(ListView).first;
            await tester.scrollUntilVisible(
              find.byKey(const ValueKey<String>('wallet_swap_module')),
              200,
              scrollable: find.descendant(
                of: listView,
                matching: find.byType(Scrollable),
              ),
            );
            await tester.pumpAndSettle();
            await tester.enterText(
              find.byKey(const ValueKey<String>('swap_amount_field')),
              '9999999',
            );
            await tester.pumpAndSettle();
          } finally {
            FlutterError.onError = prevOnError;
          }

          expect(
            errors,
            isEmpty,
            reason: errors.map((e) => e.exceptionAsString()).join('\n'),
          );
        },
      );
    }

    testWidgets(
      'BudgetScreen scrolled to SafeToSpendGauge has 0 overflows at 320x640 @ 1.3x',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final errors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (details) => errors.add(details);
        try {
          final store = InMemoryHostelStore(
            seedClock: DateTime(2026, 12, 15, 14, 0),
          );
          await tester.pumpWidget(
            ProviderScope(
              overrides: [inMemoryStoreProvider.overrideWithValue(store)],
              child: MaterialApp(
                theme: AppTheme.light,
                home: const MediaQuery(
                  data: MediaQueryData(
                    size: Size(320, 640),
                    textScaler: TextScaler.linear(1.3),
                  ),
                  child: BudgetScreen(),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.scrollUntilVisible(
            find.byType(SafeToSpendGauge),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          expect(find.byType(SafeToSpendGauge), findsOneWidget);
        } finally {
          FlutterError.onError = prevOnError;
        }

        expect(
          errors,
          isEmpty,
          reason: errors.map((e) => e.exceptionAsString()).join('\n'),
        );
      },
    );

    testWidgets(
      'BudgetPlanEditorSheet._save catches backend failure cleanly without raw leaks',
      (tester) async {
        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );
        final initialPlan = await store
            .watchActiveBudget(
              uid: HostelSeedData.demoUser.uid,
              cycleStartDay: 1,
            )
            .first;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              budgetRepositoryProvider.overrideWithValue(
                _ThrowingBudgetRepo(store),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: Scaffold(
                body: Builder(
                  builder: (context) => Center(
                    child: FilledButton(
                      onPressed: () => BudgetPlanEditorSheet.show(
                        context,
                        plan: initialPlan,
                        cycleStartDay: 1,
                      ),
                      child: const Text('Open Editor'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Editor'));
        await tester.pumpAndSettle();

        final saveBtn =
            find.byKey(const ValueKey<String>('save_budget_plan_btn'));
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(find.byType(BudgetPlanEditorSheet), findsOneWidget);
        expect(
          find.text('Could not save budget plan. Please try again.'),
          findsOneWidget,
        );
        expect(find.textContaining('Neon'), findsNothing);
        expect(find.textContaining('postgres'), findsNothing);
      },
    );

    testWidgets(
      'CounterpartyResolutionCard sanitizes backend exception strings',
      (tester) async {
        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 15, 14, 0),
        );
        final entry = LoanEntry(
          id: 'loan_test_1',
          entryType: LoanEntryType.loan,
          lenderId: 'friend_rakib',
          borrowerId: HostelSeedData.demoUser.uid,
          contactId: 'contact_rakib',
          amountPaisa: 5000,
          note: 'Tea',
          createdByUid: 'friend_rakib',
          occurredAt: DateTime(2026, 12, 15, 12, 0),
          createdAt: DateTime(2026, 12, 15, 12, 0),
          updatedAt: DateTime(2026, 12, 15, 12, 0),
          counterpartyResolution: CounterpartyResolution.pending,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              loanRepositoryProvider.overrideWithValue(
                _ThrowingLoanRepo(store),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: CounterpartyResolutionCard(
                    entry: entry,
                    currentUid: HostelSeedData.demoUser.uid,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Log Expense'));
        await tester.pumpAndSettle();

        expect(
          find.text('Could not update resolution. Please try again.'),
          findsOneWidget,
        );
        expect(find.textContaining('Neon'), findsNothing);
        expect(find.textContaining('postgres'), findsNothing);
      },
    );
  });
}

class _ThrowingBudgetRepo implements BudgetRepository {
  _ThrowingBudgetRepo(this._store);
  final InMemoryHostelStore _store;

  @override
  Stream<BudgetPlan> watchActiveBudget({
    required String uid,
    required int cycleStartDay,
  }) =>
      _store.watchActiveBudget(uid: uid, cycleStartDay: cycleStartDay);

  @override
  Future<void> saveBudgetPlan({
    required String uid,
    required BudgetPlan plan,
  }) async {
    throw Exception('NeonApiException: HTTP 500 internal postgres error');
  }
}

class _ThrowingLoanRepo implements LoanRepository {
  _ThrowingLoanRepo(this._store);
  final InMemoryHostelStore _store;

  @override
  Stream<List<LoanEntry>> watchAllLoanEntries(String uid) =>
      _store.watchAllLoanEntries(uid);

  @override
  Future<LoanEntry> recordLoan({
    required String currentUid,
    required ContactPerson contact,
    required bool currentUserIsLender,
    required int amountPaisa,
    String? walletId,
    String note = '',
    DateTime? occurredAt,
  }) =>
      throw UnimplementedError();

  @override
  Future<LoanEntry> recordRepayment({
    required String currentUid,
    required ContactPerson contact,
    required bool currentUserPaidBack,
    required int amountPaisa,
    String? walletId,
    bool isFullSettlement = false,
    String note = '',
    DateTime? occurredAt,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> resolveCounterpartyImpact({
    required String currentUid,
    required LoanEntry entry,
    required CounterpartyResolution resolution,
    String? targetWalletId,
    String? expenseCategoryId,
  }) async {
    throw Exception('NeonApiException: HTTP 500 internal postgres error');
  }

  @override
  Future<void> flagDispute({
    required String currentUid,
    required LoanEntry entry,
    required String reason,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> softDeleteEntry({
    required String currentUid,
    required LoanEntry entry,
  }) =>
      throw UnimplementedError();
}
