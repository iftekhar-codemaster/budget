import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_mate/data/neon/neon_api_client.dart';
import 'package:hisab_mate/data/neon/neon_auth_client.dart';
import 'package:hisab_mate/data/neon/neon_sync_store.dart';
import 'package:hisab_mate/data/providers/repository_providers.dart';
import 'package:hisab_mate/domain/enums/ledger_enums.dart';
import 'package:hisab_mate/domain/models/app_user.dart';
import 'package:hisab_mate/domain/models/budget_plan.dart';
import 'package:hisab_mate/domain/models/contact_person.dart';
import 'package:hisab_mate/domain/models/wallet.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Builds a synthetic unsigned JWT with the given [expEpochSeconds] claim so
/// [NeonAuthClient]'s local expiry parser can be tested deterministically.
String _makeFakeJwt({required int expEpochSeconds, String sub = 'uid_1'}) {
  final header = base64Url
      .encode(utf8.encode(jsonEncode({'alg': 'EdDSA', 'typ': 'JWT'})))
      .replaceAll('=', '');
  final payload = base64Url
      .encode(
        utf8.encode(jsonEncode({'sub': sub, 'exp': expEpochSeconds})),
      )
      .replaceAll('=', '');
  return '$header.$payload.fakesig';
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('NeonAuthClient', () {
    test('signInEmail sends Origin header, stores session cookie, and caches JWT', () async {
      final seenOrigins = <String?>[];
      var tokenFetchCount = 0;
      final futureExp =
          DateTime.now().toUtc().add(const Duration(minutes: 10)).millisecondsSinceEpoch ~/
              1000;
      final fakeJwt = _makeFakeJwt(expEpochSeconds: futureExp);

      final mockHttp = MockClient((request) async {
        if (request.url.path.endsWith('/sign-in/email')) {
          seenOrigins.add(request.headers['Origin']);
          return http.Response(
            jsonEncode({
              'user': {
                'id': 'u_alice',
                'email': 'alice@hostel.edu.bd',
                'name': 'Alice',
              },
            }),
            200,
            headers: {
              'content-type': 'application/json',
              'set-cookie':
                  '__Secure-neon-auth.session_token=tok_abc123; Path=/; HttpOnly; Secure',
            },
          );
        }
        if (request.url.path.endsWith('/token')) {
          tokenFetchCount++;
          expect(
            request.headers['Cookie'],
            contains('__Secure-neon-auth.session_token=tok_abc123'),
          );
          return http.Response(jsonEncode({'token': fakeJwt}), 200);
        }
        return http.Response('Not found', 404);
      });

      final client = NeonAuthClient(
        httpClient: mockHttp,
        authBaseUrl: 'https://auth.example.test/neondb/auth',
        authOrigin: 'https://api.example.test',
      );

      final user = await client.signInEmail(
        email: 'alice@hostel.edu.bd',
        password: 'password123',
      );
      expect(user.id, 'u_alice');
      expect(seenOrigins, ['https://api.example.test']);
      expect(await client.hasStoredSession(), isTrue);

      final jwt1 = await client.getJwtToken();
      final jwt2 = await client.getJwtToken();
      expect(jwt1, fakeJwt);
      expect(jwt2, fakeJwt);
      expect(tokenFetchCount, 1);

      final jwt3 = await client.getJwtToken(forceRefresh: true);
      expect(jwt3, fakeJwt);
      expect(tokenFetchCount, 2);
    });

    test('getSession handles HTTP 200 null body by clearing stale cookie', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        NeonAuthClient.sessionCookiePrefsKey:
            '__Secure-neon-auth.session_token=stale_tok',
      });

      final mockHttp = MockClient((request) async {
        if (request.url.path.endsWith('/get-session')) {
          return http.Response('null', 200);
        }
        return http.Response('Not found', 404);
      });

      final client = NeonAuthClient(
        httpClient: mockHttp,
        authBaseUrl: 'https://auth.example.test/neondb/auth',
        authOrigin: 'https://api.example.test',
      );

      final sessionUser = await client.getSession();
      expect(sessionUser, isNull);
      expect(await client.hasStoredSession(), isFalse);
    });
  });

  group('NeonApiClient', () {
    test('retries once on HTTP 401 after forcing JWT refresh', () async {
      final futureExp =
          DateTime.now().toUtc().add(const Duration(minutes: 10)).millisecondsSinceEpoch ~/
              1000;
      final jwtV1 = _makeFakeJwt(expEpochSeconds: futureExp, sub: 'v1');
      final jwtV2 = _makeFakeJwt(expEpochSeconds: futureExp, sub: 'v2');

      SharedPreferences.setMockInitialValues(<String, Object>{
        NeonAuthClient.sessionCookiePrefsKey:
            '__Secure-neon-auth.session_token=valid_cookie',
      });

      var tokenCalls = 0;
      var apiCalls = 0;

      final mockHttp = MockClient((request) async {
        if (request.url.path.endsWith('/token')) {
          tokenCalls++;
          return http.Response(
            jsonEncode({'token': tokenCalls == 1 ? jwtV1 : jwtV2}),
            200,
          );
        }
        if (request.url.path == '/v1/bootstrap') {
          apiCalls++;
          final auth = request.headers['Authorization'];
          if (auth == 'Bearer $jwtV1') {
            return http.Response(jsonEncode({'error': 'Expired'}), 401);
          }
          expect(auth, 'Bearer $jwtV2');
          return http.Response(jsonEncode({'ok': true}), 200);
        }
        return http.Response('Not found', 404);
      });

      final authClient = NeonAuthClient(
        httpClient: mockHttp,
        authBaseUrl: 'https://auth.example.test/neondb/auth',
        authOrigin: 'https://api.example.test',
      );
      final apiClient = NeonApiClient(
        authClient: authClient,
        httpClient: mockHttp,
        apiBaseUrl: 'https://api.example.test',
      );

      final res = await apiClient.getJson('/v1/bootstrap');
      expect(res['ok'], isTrue);
      expect(tokenCalls, 2);
      expect(apiCalls, 2);
    });
  });

  group('NeonSyncStore', () {
    test('hydrates bootstrap, queues offline mutations, replays on syncNow, and completes setup', () async {
      final futureExp =
          DateTime.now().toUtc().add(const Duration(minutes: 10)).millisecondsSinceEpoch ~/
              1000;
      final jwt = _makeFakeJwt(expEpochSeconds: futureExp, sub: 'u_rafi');
      final nowIso = DateTime.now().toUtc().toIso8601String();

      var simulateOffline = false;
      final recordedRequests = <String>[];
      var cashBalance = 100000;
      var onboardingCompleted = false;

      final mockHttp = MockClient((request) async {
        if (request.url.path.endsWith('/sign-in/email')) {
          return http.Response(
            jsonEncode({
              'user': {
                'id': 'u_rafi',
                'email': 'rafi@hostel.edu.bd',
                'name': 'Rafi',
              },
            }),
            200,
            headers: {
              'set-cookie':
                  '__Secure-neon-auth.session_token=tok_rafi; Path=/; HttpOnly',
            },
          );
        }
        if (request.url.path.endsWith('/token')) {
          return http.Response(jsonEncode({'token': jwt}), 200);
        }
        if (simulateOffline) {
          throw http.ClientException('Simulated offline network');
        }

        recordedRequests.add('${request.method} ${request.url.path}');

        if (request.method == 'GET' && request.url.path == '/v1/bootstrap') {
          return http.Response(
            jsonEncode({
              'user': {
                'uid': 'u_rafi',
                'displayName': 'Rafi',
                'shortCode': 'HM501R',
                'email': 'rafi@hostel.edu.bd',
                'defaultWalletId': 'wallet_cash',
                'budgetCycleStartDay': 1,
                'nightlyReminderEnabled': true,
                'nightlyReminderHour': 22,
                'nightlyReminderMinute': 30,
                'onboardingCompleted': onboardingCompleted,
              },
              'wallets': [
                {
                  'id': 'wallet_cash',
                  'name': 'Hand Cash',
                  'type': 'handCash',
                  'balancePaisa': cashBalance,
                  'isDefault': true,
                  'isArchived': false,
                  'updatedAt': nowIso,
                },
                {
                  'id': 'wallet_bkash',
                  'name': 'bKash',
                  'type': 'bkash',
                  'balancePaisa': 200000,
                  'isDefault': false,
                  'isArchived': false,
                  'updatedAt': nowIso,
                },
              ],
              'transactions': const <Object>[],
              'contacts': const <Object>[],
              'loans': const <Object>[],
              'budgetPlan': {
                'cycleKey': '2026-12',
                'totalLimitPaisa': 600000,
                'startDate': nowIso,
                'endDate': nowIso,
                'categoryLimitsPaisa': const <String, int>{},
              },
            }),
            200,
          );
        }

        if (request.method == 'POST' &&
            request.url.path == '/v1/transactions/expense') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final amount = (body['amountPaisa'] as num).toInt();
          cashBalance -= amount;
          return http.Response(
            jsonEncode({
              'wallet': {
                'id': 'wallet_cash',
                'name': 'Hand Cash',
                'type': 'handCash',
                'balancePaisa': cashBalance,
                'isDefault': true,
                'isArchived': false,
                'updatedAt': nowIso,
              },
              'transaction': {
                'id': body['id'],
                'type': 'expense',
                'amountPaisa': amount,
                'walletId': 'wallet_cash',
                'categoryId': body['categoryId'],
                'note': body['note'],
                'countsTowardBudget': true,
                'occurredAt': nowIso,
                'createdAt': nowIso,
              },
            }),
            201,
          );
        }

        if (request.method == 'POST' && request.url.path == '/v1/me/setup') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          onboardingCompleted = true;
          final wallets = (body['wallets'] as List).cast<Map<String, dynamic>>();
          cashBalance = (wallets.first['balancePaisa'] as num).toInt();
          return http.Response(
            jsonEncode({
              'user': {
                'uid': 'u_rafi',
                'displayName': body['displayName'] ?? 'Rafi',
                'shortCode': 'HM501R',
                'email': 'rafi@hostel.edu.bd',
                'defaultWalletId': body['defaultWalletId'] ?? 'wallet_cash',
                'budgetCycleStartDay': body['budgetCycleStartDay'] ?? 1,
                'nightlyReminderEnabled': body['nightlyReminderEnabled'] ?? true,
                'nightlyReminderHour': body['nightlyReminderHour'] ?? 22,
                'nightlyReminderMinute': body['nightlyReminderMinute'] ?? 30,
                'onboardingCompleted': true,
              },
              'wallets': wallets
                  .map((w) => {...w, 'isArchived': false, 'updatedAt': nowIso})
                  .toList(),
              'budgetPlan': body['budgetPlan'],
            }),
            200,
          );
        }

        return http.Response(jsonEncode({'ok': true}), 200);
      });

      final authClient = NeonAuthClient(
        httpClient: mockHttp,
        authBaseUrl: 'https://auth.example.test/neondb/auth',
        authOrigin: 'https://api.example.test',
      );
      final apiClient = NeonApiClient(
        authClient: authClient,
        httpClient: mockHttp,
        apiBaseUrl: 'https://api.example.test',
      );
      final store = NeonSyncStore(
        authClient: authClient,
        apiClient: apiClient,
      );

      // 1) Sign in hydrates initial state.
      final signedInUser = await store.signInWithEmail(
        email: 'rafi@hostel.edu.bd',
        password: 'password123',
      );
      expect(signedInUser.uid, 'u_rafi');
      expect(signedInUser.onboardingCompleted, isFalse);

      final initialWallets = await store.watchWallets('u_rafi').first;
      expect(initialWallets.first.balancePaisa, 100000);

      // 2) Go offline and log a ৳50 expense -> optimistic local update + queued mutation.
      simulateOffline = true;
      await store.logExpense(
        uid: 'u_rafi',
        walletId: 'wallet_cash',
        amountPaisa: 5000,
        categoryId: 'tong_snacks',
        note: 'Tong cha',
      );

      final offlineWallets = await store.watchWallets('u_rafi').first;
      expect(offlineWallets.first.balancePaisa, 95000);
      final offlineStatus = await store.watchSyncStatus().first;
      expect(offlineStatus.state, SyncState.offlinePending);
      expect(offlineStatus.pendingMutations, 1);

      // 3) Reconnect and syncNow() -> replays queued expense mutation and clears pending queue.
      simulateOffline = false;
      await store.syncNow();
      expect(recordedRequests, contains('POST /v1/transactions/expense'));
      final syncedStatus = await store.watchSyncStatus().first;
      expect(syncedStatus.state, SyncState.synced);
      expect(syncedStatus.pendingMutations, 0);

      // 4) Complete Setup Wizard atomically.
      final now = DateTime.now();
      await store.completeSetupWizard(
        updatedUser: signedInUser.copyWith(
          displayName: 'Rafi (Room 501)',
          onboardingCompleted: true,
        ),
        wallets: [
          Wallet(
            id: 'wallet_cash',
            name: 'Hand Cash',
            type: WalletType.handCash,
            balancePaisa: 150000,
            updatedAt: now,
            isDefault: true,
          ),
        ],
        budgetPlan: BudgetPlan(
          cycleKey: '2026-12',
          totalLimitPaisa: 750000,
          startDate: now,
          endDate: now.add(const Duration(days: 30)),
          categoryLimitsPaisa: const <String, int>{},
        ),
      );

      expect(recordedRequests, contains('POST /v1/me/setup'));
      final finalizedUser = await store.watchCurrentUser().first;
      expect(finalizedUser?.onboardingCompleted, isTrue);
      expect(finalizedUser?.displayName, 'Rafi (Room 501)');
      final updatedWallets = await store.watchWallets('u_rafi').first;
      expect(updatedWallets.first.balancePaisa, 150000);
    });

    test('deleteAccount calls DELETE /v1/me and clears cached prefs & session', () async {
      final recordedRequests = <String>[];
      final nowIso = DateTime.now().toUtc().toIso8601String();
      final futureExp =
          DateTime.now().toUtc().add(const Duration(minutes: 10)).millisecondsSinceEpoch ~/
              1000;
      final fakeJwt = _makeFakeJwt(expEpochSeconds: futureExp, sub: 'u_del');

      final mockHttp = MockClient((request) async {
        recordedRequests.add('${request.method} ${request.url.path}');
        if (request.url.path.endsWith('/sign-in/email')) {
          return http.Response(
            jsonEncode({
              'user': {
                'id': 'u_del',
                'email': 'del@hostel.edu.bd',
                'name': 'Delete Me',
              },
            }),
            200,
            headers: {
              'set-cookie':
                  '__Secure-neon-auth.session_token=tok_del; Path=/; HttpOnly; Secure',
            },
          );
        }
        if (request.url.path.endsWith('/token')) {
          return http.Response(jsonEncode({'token': fakeJwt}), 200);
        }
        if (request.method == 'GET' && request.url.path == '/v1/bootstrap') {
          return http.Response(
            jsonEncode({
              'user': {
                'uid': 'u_del',
                'displayName': 'Delete Me',
                'shortCode': 'HMDEL1',
                'email': 'del@hostel.edu.bd',
                'budgetCycleStartDay': 1,
                'nightlyReminderEnabled': true,
                'nightlyReminderHour': 22,
                'nightlyReminderMinute': 30,
                'onboardingCompleted': true,
              },
              'wallets': const <Object>[],
              'transactions': const <Object>[],
              'contacts': const <Object>[],
              'loans': const <Object>[],
              'budgetPlan': {
                'cycleKey': '2026-12',
                'totalLimitPaisa': 500000,
                'startDate': nowIso,
                'endDate': nowIso,
                'categoryLimitsPaisa': const <String, int>{},
              },
            }),
            200,
          );
        }
        if (request.method == 'DELETE' && request.url.path == '/v1/me') {
          return http.Response(
            jsonEncode({'deleted': true, 'uid': 'u_del'}),
            200,
          );
        }
        return http.Response(jsonEncode({'ok': true}), 200);
      });

      final authClient = NeonAuthClient(
        httpClient: mockHttp,
        authBaseUrl: 'https://auth.example.test/neondb/auth',
        authOrigin: 'https://api.example.test',
      );
      final apiClient = NeonApiClient(
        authClient: authClient,
        httpClient: mockHttp,
        apiBaseUrl: 'https://api.example.test',
      );
      final store = NeonSyncStore(
        authClient: authClient,
        apiClient: apiClient,
      );

      await store.signInWithEmail(
        email: 'del@hostel.edu.bd',
        password: 'password123',
      );
      final prefsBefore = await SharedPreferences.getInstance();
      expect(prefsBefore.getString('hisabmate_neon_last_uid'), 'u_del');
      expect(prefsBefore.getString('hisabmate_neon_cache_u_del'), isNotNull);
      expect(await authClient.hasStoredSession(), isTrue);

      await store.deleteAccount();

      expect(recordedRequests, contains('DELETE /v1/me'));
      final prefsAfter = await SharedPreferences.getInstance();
      expect(prefsAfter.getString('hisabmate_neon_last_uid'), isNull);
      expect(prefsAfter.getString('hisabmate_neon_cache_u_del'), isNull);
      expect(prefsAfter.getString('hisabmate_neon_queue_u_del'), isNull);
      expect(await authClient.hasStoredSession(), isFalse);
      expect(store.currentUserSync, isNull);
    });

    test('updateContact & deleteContact send PATCH/DELETE, roll back on API error, and replay queued DELETE offline', () async {
      final recordedRequests = <String>[];
      var isOffline = false;
      var failNextPatch = false;
      final nowIso = DateTime.now().toUtc().toIso8601String();
      final futureExp =
          DateTime.now().toUtc().add(const Duration(minutes: 10)).millisecondsSinceEpoch ~/
              1000;
      final fakeJwt = _makeFakeJwt(expEpochSeconds: futureExp, sub: 'u_khata');

      final mockHttp = MockClient((request) async {
        recordedRequests.add('${request.method} ${request.url.path}');
        if (request.url.path.endsWith('/sign-in/email')) {
          return http.Response(
            jsonEncode({
              'user': {
                'id': 'u_khata',
                'email': 'khata@hostel.edu.bd',
                'name': 'Khata Tester',
              },
            }),
            200,
            headers: {
              'set-cookie':
                  '__Secure-neon-auth.session_token=tok_khata; Path=/; HttpOnly; Secure',
            },
          );
        }
        if (request.url.path.endsWith('/token')) {
          return http.Response(jsonEncode({'token': fakeJwt}), 200);
        }
        if (request.method == 'GET' && request.url.path == '/v1/bootstrap') {
          return http.Response(
            jsonEncode({
              'user': {
                'uid': 'u_khata',
                'displayName': 'Khata Tester',
                'shortCode': 'HMKHT1',
                'email': 'khata@hostel.edu.bd',
                'budgetCycleStartDay': 1,
                'nightlyReminderEnabled': true,
                'nightlyReminderHour': 22,
                'nightlyReminderMinute': 30,
                'onboardingCompleted': true,
              },
              'wallets': const <Object>[],
              'transactions': const <Object>[],
              'contacts': [
                {
                  'id': 'c_local_1',
                  'displayName': 'Tong Mama',
                  'phoneNormalized': '01711000111',
                  'bkashNumber': null,
                  'nagadNumber': null,
                  'isPinned': false,
                  'linkedUid': null,
                  'connectionId': null,
                  'shortCode': null,
                  'roleTag': 'Shop',
                  'createdAt': nowIso,
                },
                {
                  'id': 'c_local_2',
                  'displayName': 'Canteen Bhai',
                  'phoneNormalized': null,
                  'bkashNumber': null,
                  'nagadNumber': null,
                  'isPinned': false,
                  'linkedUid': null,
                  'connectionId': null,
                  'shortCode': null,
                  'roleTag': null,
                  'createdAt': nowIso,
                },
              ],
              'sharedLoans': const <Object>[],
              'localLoans': [
                {
                  'id': 'loan_unsettled',
                  'contactId': 'c_local_2',
                  'isSharedSynced': false,
                  'participantIds': const ['u_khata'],
                  'lenderId': 'u_khata',
                  'borrowerId': 'local:c_local_2',
                  'createdByUid': 'u_khata',
                  'entryType': 'loan',
                  'amountPaisa': 5000,
                  'note': 'Samosa',
                  'isDisputed': false,
                  'isDeleted': false,
                  'occurredAt': nowIso,
                  'createdAt': nowIso,
                  'updatedAt': nowIso,
                },
              ],
              'budgetPlans': const <Object>[],
            }),
            200,
          );
        }
        if (isOffline) {
          throw Exception('Simulated offline network failure');
        }
        if (request.method == 'PATCH' && request.url.path == '/v1/contacts/c_local_1') {
          if (failNextPatch) {
            failNextPatch = false;
            return http.Response(jsonEncode({'error': 'Bad request'}), 400);
          }
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'contact': {
                'id': 'c_local_1',
                'displayName': body['displayName'],
                'phoneNormalized': body['phoneNormalized'],
                'bkashNumber': body['bkashNumber'],
                'nagadNumber': body['nagadNumber'],
                'isPinned': body['isPinned'] ?? false,
                'linkedUid': null,
                'connectionId': null,
                'shortCode': null,
                'roleTag': body['roleTag'],
                'createdAt': nowIso,
              },
            }),
            200,
          );
        }
        if (request.method == 'DELETE' && request.url.path == '/v1/contacts/c_local_1') {
          return http.Response(
            jsonEncode({'deleted': true, 'id': 'c_local_1'}),
            200,
          );
        }
        return http.Response(jsonEncode({'ok': true}), 200);
      });

      final authClient = NeonAuthClient(
        httpClient: mockHttp,
        authBaseUrl: 'https://auth.example.test/neondb/auth',
        authOrigin: 'https://api.example.test',
      );
      final apiClient = NeonApiClient(
        authClient: authClient,
        httpClient: mockHttp,
        apiBaseUrl: 'https://api.example.test',
      );
      final store = NeonSyncStore(
        authClient: authClient,
        apiClient: apiClient,
      );

      await store.signInWithEmail(
        email: 'khata@hostel.edu.bd',
        password: 'password123',
      );

      // 1) Rollback on online PATCH 400
      failNextPatch = true;
      await expectLater(
        () => store.updateContact(
          uid: 'u_khata',
          contactId: 'c_local_1',
          displayName: 'Should Rollback',
        ),
        throwsA(isA<NeonApiException>()),
      );
      expect(
        (await store.watchContacts('u_khata').first)
            .firstWhere((c) => c.id == 'c_local_1')
            .displayName,
        'Tong Mama',
      );

      // 2) Online PATCH succeeds
      final updated = await store.updateContact(
        uid: 'u_khata',
        contactId: 'c_local_1',
        displayName: 'Tong Mama Gate 2',
        phone: '+8801811223344',
        bkashNumber: '',
        roleTag: 'Tong / Shop',
        isPinned: true,
      );
      expect(updated.displayName, 'Tong Mama Gate 2');
      expect(updated.phoneNormalized, '01811223344');
      expect(updated.isPinned, isTrue);
      expect(recordedRequests, contains('PATCH /v1/contacts/c_local_1'));

      // 3) Unsettled contact delete blocked locally
      await expectLater(
        () => store.deleteContact(uid: 'u_khata', contactId: 'c_local_2'),
        throwsStateError,
      );

      // 4) Offline DELETE queues mutation & replays as HTTP DELETE when back online
      recordedRequests.clear();
      isOffline = true;
      await store.deleteContact(uid: 'u_khata', contactId: 'c_local_1');
      expect(
        (await store.watchContacts('u_khata').first).any((c) => c.id == 'c_local_1'),
        isFalse,
      );
      final offlineStatus = await store.watchSyncStatus().first;
      expect(offlineStatus.state, SyncState.offlinePending);
      expect(offlineStatus.pendingMutations, 1);

      // Go back online and flush queue -> must replay as DELETE (not POST!)
      isOffline = false;
      recordedRequests.clear();
      await store.syncNow();
      expect(recordedRequests, contains('DELETE /v1/contacts/c_local_1'));
      expect(recordedRequests, isNot(contains('POST /v1/contacts/c_local_1')));
    });
  });

  group('Domain & Theme Persistence Upgrades', () {
    test('AppUser.onboardingCompleted serializes and defaults safely to false', () {
      const fresh = AppUser(
        uid: 'u1',
        displayName: 'Test',
        shortCode: 'HM1234',
      );
      expect(fresh.onboardingCompleted, isFalse);
      expect(fresh.toPrivateSettingsMap()['onboardingCompleted'], isFalse);

      final done = fresh.copyWith(onboardingCompleted: true);
      final roundTrip = AppUser.fromMap(done.toPrivateSettingsMap());
      expect(roundTrip.onboardingCompleted, isTrue);
    });

    test('ContactPerson.fromMap parses ISO-8601 String and epoch millis createdAt', () {
      final fromIso = ContactPerson.fromMap(<String, dynamic>{
        'id': 'c1',
        'displayName': 'Rakib',
        'createdAt': '2026-12-27T10:30:00.000Z',
      });
      expect(fromIso.createdAt.toUtc().year, 2026);
      expect(fromIso.createdAt.toUtc().month, 12);

      final fromMillis = ContactPerson.fromMap(<String, dynamic>{
        'id': 'c2',
        'displayName': 'Tanvir',
        'createdAt': DateTime.utc(2026, 6, 15).millisecondsSinceEpoch,
      });
      expect(fromMillis.createdAt.toUtc().month, 6);
      expect(fromMillis.createdAt.toUtc().day, 15);
    });

    test('ThemeModeNotifier persists selected ThemeMode in SharedPreferences', () async {
      final container1 = ProviderContainer();
      addTearDown(container1.dispose);

      expect(container1.read(themeModeProvider), ThemeMode.light);
      container1.read(themeModeProvider.notifier).setThemeMode(ThemeMode.dark);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(ThemeModeNotifier.prefsKey), 'dark');

      final container2 = ProviderContainer();
      addTearDown(container2.dispose);
      container2.read(themeModeProvider);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(container2.read(themeModeProvider), ThemeMode.dark);
    });
  });
}
