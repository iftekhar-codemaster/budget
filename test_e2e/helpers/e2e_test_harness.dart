import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hisab_mate/app.dart';
import 'package:hisab_mate/core/config/app_environment.dart';
import 'package:hisab_mate/core/router/app_router.dart';
import 'package:hisab_mate/data/mock/in_memory_repositories.dart';
import 'package:hisab_mate/data/providers/repository_providers.dart';
import 'package:hisab_mate/domain/enums/ledger_enums.dart';
import 'package:hisab_mate/domain/models/app_user.dart';
import 'package:hisab_mate/domain/models/contact_person.dart';
import 'package:hisab_mate/domain/models/loan_entry.dart';
import 'package:hisab_mate/domain/models/wallet.dart';
import 'package:hisab_mate/domain/models/wallet_transaction.dart';
import 'package:hisab_mate/domain/services/ledger_calculator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Standard mobile and tablet viewports exercised across the 4-tier E2E suite.
const Size kPhoneViewport = Size(390, 844);
const Size kCompactPhoneViewport = Size(360, 800);
const Size kNarrowViewport = Size(320, 640);
const Size kTabletViewport = Size(840, 900);

/// Public environment configs that compile before AND after M2 (`neonLive`).
const AppEnvironment kDemoEnv = AppEnvironment(
  backendMode: BackendMode.mockDemo,
  isFirebaseInitialized: false,
);

const AppEnvironment kLiveEnv = AppEnvironment(
  backendMode: BackendMode.firebaseLive,
  isFirebaseInitialized: false,
);

/// Bottom navigation tab keys defined in `PROJECT.md` Contract §4.
const ValueKey<String> kNavHomeKey = ValueKey<String>('nav_home');
const ValueKey<String> kNavKhataKey = ValueKey<String>('nav_khata');
const ValueKey<String> kNavWalletsKey = ValueKey<String>('nav_wallets');
const ValueKey<String> kNavBudgetKey = ValueKey<String>('nav_budget');
const ValueKey<String> kNavProfileKey = ValueKey<String>('nav_profile');

/// Resets mock `SharedPreferences` storage before each E2E test so persisted
/// theme, auth session cookies, or offline caches never leak between tests.
void initE2eTestEnvironment({
  Map<String, Object> initialPrefs = const <String, Object>{},
}) {
  // `test_e2e/` is an opaque-box E2E test directory outside Dart's hardcoded
  // `test/` path checked by `invalid_use_of_visible_for_testing_member`.
  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues(initialPrefs);
}

/// Executes [body] under a deterministic [viewport] while capturing any
/// `FlutterError` (including `RenderFlex` layout overflows) and restoring
/// `FlutterError.onError` and viewport metrics on exit.
Future<void> runWithViewportAndErrorCapture(
  WidgetTester tester, {
  Size viewport = kPhoneViewport,
  required Future<void> Function(List<FlutterErrorDetails> capturedErrors) body,
}) async {
  tester.view.physicalSize = viewport;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  final capturedErrors = <FlutterErrorDetails>[];
  final previousOnError = FlutterError.onError;
  FlutterError.onError = capturedErrors.add;

  try {
    await body(capturedErrors);
    expect(
      capturedErrors,
      isEmpty,
      reason: capturedErrors.map((e) => e.exceptionAsString()).join('\n'),
    );
  } finally {
    FlutterError.onError = previousOnError;
  }
}

/// Mounts the full production [HisabMateApp] inside a [ProviderScope] using
/// strictly public providers. Returns the mounted [ProviderContainer].
Future<ProviderContainer> pumpHisabMateApp(
  WidgetTester tester, {
  required InMemoryHostelStore store,
  AppEnvironment env = kDemoEnv,
  List<Override> extraOverrides = const <Override>[],
  Key? scopeKey,
  Size? viewport,
  EdgeInsets? viewInsets,
  bool settle = true,
}) async {
  if (viewport != null) {
    tester.view.physicalSize = viewport;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  Widget child = const HisabMateApp();
  if (viewInsets != null) {
    final effectiveSize = viewport ?? kCompactPhoneViewport;
    child = MediaQuery(
      data: MediaQueryData(size: effectiveSize, viewInsets: viewInsets),
      child: child,
    );
  }

  await tester.pumpWidget(
    ProviderScope(
      key: scopeKey ?? UniqueKey(),
      overrides: <Override>[
        appEnvironmentProvider.overrideWithValue(env),
        inMemoryStoreProvider.overrideWithValue(store),
        ...extraOverrides,
      ],
      child: child,
    ),
  );

  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
  }

  return ProviderScope.containerOf(tester.element(find.byType(HisabMateApp)));
}

/// Safely simulates a cold app restart inside a single `testWidgets` without
/// colliding on GoRouter's library-level `_rootNavigatorKey`.
Future<ProviderContainer> unmountAndRemountHisabMateApp(
  WidgetTester tester, {
  required InMemoryHostelStore store,
  AppEnvironment env = kDemoEnv,
  List<Override> extraOverrides = const <Override>[],
  Size? viewport,
  bool settle = true,
}) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  return pumpHisabMateApp(
    tester,
    store: store,
    env: env,
    extraOverrides: extraOverrides,
    scopeKey: UniqueKey(),
    viewport: viewport,
    settle: settle,
  );
}

/// Reads the live [ProviderContainer] for the mounted [HisabMateApp].
ProviderContainer readAppContainer(WidgetTester tester) {
  return ProviderScope.containerOf(tester.element(find.byType(HisabMateApp)));
}

/// Reads the active [GoRouter] from the mounted [HisabMateApp].
GoRouter readRouter(WidgetTester tester) {
  return readAppContainer(tester).read(appRouterProvider);
}

/// Returns the current router URI string (including query parameters).
String currentLocation(WidgetTester tester) {
  return readRouter(tester).routerDelegate.currentConfiguration.uri.toString();
}

/// Navigates via [GoRouter.go] and pumps the tree.
Future<void> navigateToRoute(
  WidgetTester tester,
  String location, {
  bool settle = true,
}) async {
  readRouter(tester).go(location);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
  }
}

/// Taps a bottom navigation pill by its public [ValueKey].
Future<void> tapNavTab(
  WidgetTester tester,
  ValueKey<String> navKey, {
  bool settle = true,
}) async {
  final finder = find.byKey(navKey);
  expect(
    finder,
    findsOneWidget,
    reason: 'Expected bottom navigation tab with key $navKey to be visible.',
  );
  await tester.tap(finder);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
  }
}

/// Finds vertical [Scrollable]s only so horizontal carousels do not intercept
/// vertical scroll gestures.
Finder verticalScrollables() {
  return find.byWidgetPredicate(
    (widget) =>
        widget is Scrollable && widget.axisDirection == AxisDirection.down,
  );
}

/// Scrolls vertically until [finder] is rendered and visible on screen.
Future<void> scrollUntilFound(
  WidgetTester tester,
  Finder finder, {
  double delta = 260,
  int maxScrolls = 30,
  Finder? scrollable,
}) async {
  if (finder.evaluate().isNotEmpty) {
    await tester.ensureVisible(finder.first);
    await tester.pumpAndSettle();
    return;
  }
  final targetScrollable = scrollable ?? verticalScrollables().first;
  await tester.scrollUntilVisible(
    finder,
    delta,
    maxScrolls: maxScrolls,
    scrollable: targetScrollable,
  );
  await tester.pumpAndSettle();
}

/// Scrolls [finder] into view and taps it.
Future<void> scrollAndTap(
  WidgetTester tester,
  Finder finder, {
  double delta = 260,
  Finder? scrollable,
  bool settle = true,
}) async {
  await scrollUntilFound(
    tester,
    finder,
    delta: delta,
    scrollable: scrollable,
  );
  await tester.tap(finder.first);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
  }
}

/// Produces M2-safe stream overrides representing a freshly initialized user
/// with 3 `৳0` wallets, 0 contacts, 0 loans, and 0 transactions.
List<Override> createZeroBalanceEmptyOverrides({DateTime? now}) {
  final ts = now ?? DateTime.now();
  final zeroWallets = <Wallet>[
    Wallet(
      id: 'wallet_cash',
      name: 'Hand Cash',
      type: WalletType.handCash,
      balancePaisa: 0,
      updatedAt: ts,
      isDefault: true,
    ),
    Wallet(
      id: 'wallet_bkash',
      name: 'bKash',
      type: WalletType.bkash,
      balancePaisa: 0,
      updatedAt: ts,
    ),
    Wallet(
      id: 'wallet_nagad',
      name: 'Nagad',
      type: WalletType.nagad,
      balancePaisa: 0,
      updatedAt: ts,
    ),
  ];

  return <Override>[
    walletsStreamProvider.overrideWith(
      (ref) => Stream<List<Wallet>>.value(zeroWallets),
    ),
    transactionsStreamProvider.overrideWith(
      (ref) => Stream<List<WalletTransaction>>.value(
        const <WalletTransaction>[],
      ),
    ),
    contactsStreamProvider.overrideWith(
      (ref) => Stream<List<ContactPerson>>.value(const <ContactPerson>[]),
    ),
    allLoanEntriesStreamProvider.overrideWith(
      (ref) => Stream<List<LoanEntry>>.value(const <LoanEntry>[]),
    ),
  ];
}

/// Produces an M2-safe override with only 1 active wallet (`< 2` wallets).
List<Override> createSingleWalletOverrides({
  int balancePaisa = 50000,
  DateTime? now,
}) {
  final ts = now ?? DateTime.now();
  final singleWallet = <Wallet>[
    Wallet(
      id: 'wallet_cash',
      name: 'Hand Cash',
      type: WalletType.handCash,
      balancePaisa: balancePaisa,
      updatedAt: ts,
      isDefault: true,
    ),
  ];
  return <Override>[
    walletsStreamProvider.overrideWith(
      (ref) => Stream<List<Wallet>>.value(singleWallet),
    ),
  ];
}

/// Registers a new user through the live `AuthScreen` Register tab UI.
Future<void> registerLiveUserViaAuthUi(
  WidgetTester tester, {
  required String displayName,
  required String email,
  required String password,
  String? phone,
  String? bkash,
}) async {
  final introNext = find.byKey(const ValueKey<String>('auth_intro_next_btn'));
  if (introNext.evaluate().isNotEmpty) {
    // Walk through the 3-step welcome tour: Next -> Next -> Sign Up
    for (var i = 0; i < 3; i++) {
      await scrollAndTap(tester, introNext);
    }
  } else {
    await scrollAndTap(tester, find.text('Register'));
  }

  final nameField = find.widgetWithText(TextFormField, 'Display Name');
  final emailField = find.widgetWithText(TextFormField, 'Email');
  final passwordField = find.widgetWithText(TextFormField, 'Password');

  await tester.enterText(nameField, displayName);
  await tester.enterText(emailField, email);
  await tester.enterText(passwordField, password);

  if (phone != null || bkash != null) {
    final toggleOptional = find.byKey(
      const ValueKey<String>('auth_toggle_optional_numbers_btn'),
    );
    final phoneField = find.widgetWithText(
      TextFormField,
      'BD Phone (Optional)',
    );
    if (toggleOptional.evaluate().isNotEmpty && phoneField.evaluate().isEmpty) {
      await scrollAndTap(tester, toggleOptional);
    }
  }

  if (phone != null) {
    final phoneField = find.widgetWithText(
      TextFormField,
      'BD Phone (Optional)',
    );
    if (phoneField.evaluate().isNotEmpty) {
      await tester.enterText(phoneField, phone);
    }
  }
  if (bkash != null) {
    final bkashField = find.widgetWithText(
      TextFormField,
      'bKash Receipt Number (Optional)',
    );
    if (bkashField.evaluate().isNotEmpty) {
      await tester.enterText(bkashField, bkash);
    }
  }

  await scrollAndTap(tester, find.text('Create Account with Email'));
}

/// Opaque-box finder matching the Setup Wizard's step progression CTA button.
Finder findWizardNextButton() {
  final continueBtn = find.text('Continue');
  if (continueBtn.evaluate().isNotEmpty) {
    return continueBtn;
  }
  final nextBtn = find.text('Next');
  if (nextBtn.evaluate().isNotEmpty) {
    return nextBtn;
  }
  return find.textContaining('Next');
}

/// Opaque-box finder matching the Setup Wizard's final completion CTA button.
Finder findWizardFinishButton() {
  final startTracking = find.textContaining('Start Tracking');
  if (startTracking.evaluate().isNotEmpty) {
    return startTracking;
  }
  final finishSetup = find.textContaining('Finish');
  if (finishSetup.evaluate().isNotEmpty) {
    return finishSetup;
  }
  return find.textContaining('Complete');
}

/// Reads current `AppUser?` from [ProviderContainer] via Dart 3 pattern matching.
AppUser? readCurrentUser(ProviderContainer container) {
  return switch (container.read(currentUserProvider)) {
    AsyncData(:final value) => value,
    _ => null,
  };
}

/// Reads current active wallets from [ProviderContainer].
List<Wallet> readWallets(ProviderContainer container) {
  return switch (container.read(walletsStreamProvider)) {
    AsyncData(:final value) => value,
    _ => const <Wallet>[],
  };
}

/// Reads the exact integer `paisa` balance of [walletId].
int readWalletBalancePaisa(ProviderContainer container, String walletId) {
  final wallets = readWallets(container);
  for (final wallet in wallets) {
    if (wallet.id == walletId) {
      return wallet.balancePaisa;
    }
  }
  throw StateError('Wallet "$walletId" not found in active wallets.');
}

/// Reads current cycle budget spent in exact integer `paisa`.
int readCycleSpentPaisa(ProviderContainer container) {
  return container.read(budgetStatusProvider)?.spentThisCyclePaisa ?? 0;
}

/// Reads current contacts from [ProviderContainer].
List<ContactPerson> readContacts(ProviderContainer container) {
  return switch (container.read(contactsStreamProvider)) {
    AsyncData(:final value) => value,
    _ => const <ContactPerson>[],
  };
}

/// Reads current loan entries from [ProviderContainer].
List<LoanEntry> readLoans(ProviderContainer container) {
  return switch (container.read(allLoanEntriesStreamProvider)) {
    AsyncData(:final value) => value,
    _ => const <LoanEntry>[],
  };
}

/// Reads current [OverallDebtSummary].
OverallDebtSummary readDebtSummary(ProviderContainer container) {
  return container.read(debtSummaryProvider);
}

/// Installs a mock clipboard handler and returns the captured text list.
List<String> installClipboardCapture() {
  final copied = <String>[];
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, (MethodCall call) async {
        if (call.method == 'Clipboard.setData') {
          final args = call.arguments;
          if (args is Map<Object?, Object?>) {
            final text = args['text'];
            if (text is String) {
              copied.add(text);
            }
          }
        }
        return null;
      });
  addTearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });
  return copied;
}
