import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hisab_mate/app.dart';
import 'package:hisab_mate/core/notifications/reminder_service.dart';
import 'package:hisab_mate/data/mock/in_memory_repositories.dart';
import 'package:hisab_mate/data/neon/neon_auth_client.dart';
import 'package:hisab_mate/data/providers/repository_providers.dart';
import 'package:hisab_mate/domain/enums/ledger_enums.dart';
import 'package:hisab_mate/domain/models/budget_plan.dart';
import 'package:hisab_mate/domain/models/contact_person.dart';
import 'package:hisab_mate/domain/models/loan_entry.dart';
import 'package:hisab_mate/domain/models/wallet_transaction.dart';
import 'package:hisab_mate/domain/services/ledger_calculator.dart';
import 'package:hisab_mate/features/dashboard/presentation/widgets/net_worth_hero_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Icon-only 5-tab floating nav bar', () {
    testWidgets(
      'renders 5 icon-only nav items with tooltips and zero visible text labels',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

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

        const expectedTooltips = <String, String>{
          'nav_home': 'Home',
          'nav_khata': 'Khata',
          'nav_wallets': 'Wallets',
          'nav_budget': 'Budget',
          'nav_profile': 'Profile',
        };

        for (final entry in expectedTooltips.entries) {
          final navFinder = find.byKey(ValueKey(entry.key));
          expect(navFinder, findsOneWidget);
          expect(
            find.descendant(of: navFinder, matching: find.text(entry.value)),
            findsNothing,
          );
          expect(find.byTooltip(entry.value), findsOneWidget);
        }
      },
    );
  });

  group('NeonAuthClient Google OAuth handoff', () {
    test('extractChallengeCookies handles session_challenge and misspelled session_challange', () {
      const header =
          '__Secure-neon-auth.session_challenge=abc123; Path=/; HttpOnly, '
          '__Secure-neon-auth.session_challange=xyz789; Path=/; Secure';
      final extracted = NeonAuthClient.extractChallengeCookies(header);
      expect(extracted, isNotNull);
      expect(extracted, contains('__Secure-neon-auth.session_challenge=abc123'));
      expect(extracted, contains('__Secure-neon-auth.session_challange=xyz789'));
    });

    test('signInWithGoogle completes start -> social -> browser -> poll -> get-session flow', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      Uri? launchedUri;
      var pollCount = 0;

      final mockHttp = MockClient((req) async {
        final path = req.url.path;
        if (path == '/auth/google/start' && req.method == 'POST') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['attemptId'], isA<String>());
          expect((body['pollTokenHash'] as String).length, 64);
          return http.Response(jsonEncode({'ok': true}), 201);
        }
        if (path.endsWith('/sign-in/social') && req.method == 'POST') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['provider'], 'google');
          expect(body['callbackURL'], contains('/auth/google/callback?attempt='));
          expect(body['disableRedirect'], true);
          return http.Response(
            jsonEncode({
              'url': 'https://accounts.google.com/o/oauth2/v2/auth?state=test',
            }),
            200,
            headers: {
              'set-cookie':
                  '__Secure-neon-auth.session_challenge=chal_1; Path=/; HttpOnly, '
                  '__Secure-neon-auth.session_challange=chal_2; Path=/; HttpOnly',
            },
          );
        }
        if (path == '/auth/google/poll' && req.method == 'GET') {
          expect(req.headers['X-Poll-Token'], isNotEmpty);
          pollCount++;
          if (pollCount == 1) {
            return http.Response(jsonEncode({'status': 'pending'}), 200);
          }
          return http.Response(
            jsonEncode({
              'status': 'complete',
              'verifier': 'verifier_from_callback',
            }),
            200,
          );
        }
        if (path.endsWith('/get-session') && req.method == 'GET') {
          expect(
            req.url.queryParameters['neon_auth_session_verifier'],
            'verifier_from_callback',
          );
          expect(req.headers['Cookie'], contains('chal_1'));
          expect(req.headers['Cookie'], contains('chal_2'));
          return http.Response(
            jsonEncode({
              'user': {
                'id': 'u_google_1',
                'email': 'mate@example.com',
                'name': 'Google Mate',
              },
            }),
            200,
            headers: {
              'set-cookie':
                  '__Secure-neon-auth.session_token=tok_google_1; Path=/; HttpOnly',
            },
          );
        }
        return http.Response('unexpected ${req.method} ${req.url}', 500);
      });

      final client = NeonAuthClient(
        httpClient: mockHttp,
        authBaseUrl: 'https://auth.example.test/neondb/auth',
        authOrigin: 'https://auth.example.test',
        apiBaseUrl: 'https://api.example.test',
        externalBrowserLauncher: (uri) async {
          launchedUri = uri;
          return true;
        },
      );

      final user = await client.signInWithGoogle(
        pollInterval: const Duration(milliseconds: 1),
        timeout: const Duration(seconds: 5),
      );

      expect(launchedUri?.host, 'accounts.google.com');
      expect(pollCount, 2);
      expect(user.id, 'u_google_1');
      expect(user.email, 'mate@example.com');
      expect(await client.hasStoredSession(), isTrue);
    });
  });

  group('ReminderService v1.5.0 safety & icon checks', () {
    test('requestPermissions and sendTestNotification fail safely in headless Android test env', () async {
      final service = ReminderService();
      final permissionOk = await service.requestPermissions();
      final testSent = await service.sendTestNotification();
      expect(permissionOk, isFalse);
      expect(testSent, isFalse);

      final next = service.computeNextScheduleDate(hour: 22, minute: 0);
      expect(next.isAfter(DateTime.now()), isTrue);
      expect(next.hour, 22);
      expect(next.minute, 0);
    });
  });

  group('LedgerCalculator dedup & fallback + local timezone parsing', () {
    test('deduplicates duplicate contact matches and includes unmatched active shared loans', () {
      final now = DateTime(2026, 12, 28, 12, 0);
      final c1 = ContactPerson(
        id: 'c_1',
        displayName: 'Rakib A',
        linkedUid: 'u_rakib',
        connectionId: 'conn_me_rakib',
        createdAt: now,
      );
      final c1Dup = ContactPerson(
        id: 'c_2',
        displayName: 'Rakib Duplicate',
        linkedUid: 'u_rakib',
        connectionId: 'conn_me_rakib',
        createdAt: now,
      );
      final sharedEntry = LoanEntry(
        id: 'loan_shared_1',
        contactId: 'c_1',
        connectionId: 'conn_me_rakib',
        lenderId: 'u_me',
        borrowerId: 'u_rakib',
        createdByUid: 'u_me',
        participantIds: const ['u_me', 'u_rakib'],
        entryType: LoanEntryType.loan,
        amountPaisa: 10000,
        note: 'Tea',
        occurredAt: now,
        createdAt: now,
        updatedAt: now,
      );
      final orphanLoan = LoanEntry(
        id: 'loan_orphan_1',
        contactId: 'c_orphan',
        connectionId: 'conn_me_orphan',
        lenderId: 'u_orphan',
        borrowerId: 'u_me',
        createdByUid: 'u_orphan',
        participantIds: const ['u_me', 'u_orphan'],
        entryType: LoanEntryType.loan,
        amountPaisa: 5000,
        note: 'Rickshaw',
        occurredAt: now,
        createdAt: now,
        updatedAt: now,
      );

      final summary = LedgerCalculator.computeDebtSummary(
        viewerUid: 'u_me',
        contacts: [c1, c1Dup],
        allEntries: [sharedEntry, orphanLoan],
      );

      // Shared entry counted only once (10000 Pabo), orphan loan still included (5000 Debo).
      expect(summary.totalPaboPaisa, 10000);
      expect(summary.totalDeboPaisa, 5000);
      expect(summary.netPositionPaisa, 5000);
      expect(summary.contactSummaries.length, 3);
    });

    test('BudgetPlan and WalletTransaction convert UTC ISO-8601 strings to local time', () {
      final plan = BudgetPlan.fromMap({
        'cycleKey': '2026-12',
        'totalLimitPaisa': 600000,
        'startDate': '2026-12-01T00:00:00.000Z',
        'endDate': '2026-12-31T23:59:59.000Z',
      });
      final tx = WalletTransaction.fromMap({
        'id': 'tx_1',
        'type': 'expense',
        'amountPaisa': 5000,
        'walletId': 'wallet_cash',
        'countsTowardBudget': true,
        'occurredAt': '2026-12-28T18:30:00.000Z',
        'createdAt': '2026-12-28T18:30:00.000Z',
      });

      expect(plan.startDate.isUtc, isFalse);
      expect(plan.endDate.isUtc, isFalse);
      expect(tx.occurredAt.isUtc, isFalse);
      expect(tx.createdAt.isUtc, isFalse);
    });
  });

  group('NetWorthHeroCard transparent breakdown sheet', () {
    testWidgets(
      'tapping Effective Net opens How Your Numbers Work formula breakdown sheet',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final store = InMemoryHostelStore(
          seedClock: DateTime(2026, 12, 28, 12, 0),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: const MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  padding: EdgeInsets.all(16),
                  child: NetWorthHeroCard(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final netBtn = find.byKey(const ValueKey<String>('hero_effective_net_btn'));
        expect(netBtn, findsOneWidget);
        await tester.tap(netBtn);
        await tester.pumpAndSettle();

        expect(find.text('How Your Numbers Work'), findsOneWidget);
        expect(find.text('Adjust Budget & Cycle Reset Day'), findsOneWidget);
      },
    );
  });
}
