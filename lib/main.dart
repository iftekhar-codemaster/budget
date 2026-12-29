import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/config/app_environment.dart';
import 'core/config/neon_config.dart';
import 'data/providers/repository_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Production bootstrap:
  // Defaults to live Neon Auth + Neon Postgres Function API whenever public
  // Neon endpoints are configured (zero secrets in the app). Falls back to
  // Firebase if configured or Hostel Demo Mode when `FORCE_DEMO=true`.
  final neonReady = !NeonConfig.forceDemo && NeonConfig.isConfigured;

  var firebaseReady = false;
  if (!neonReady && !NeonConfig.forceDemo) {
    try {
      await Firebase.initializeApp();
      firebaseReady = true;
    } catch (_) {
      firebaseReady = false;
    }
  }

  final BackendMode backendMode;
  if (neonReady) {
    backendMode = BackendMode.neonLive;
  } else if (firebaseReady) {
    backendMode = BackendMode.firebaseLive;
  } else {
    backendMode = BackendMode.mockDemo;
  }

  final env = AppEnvironment(
    backendMode: backendMode,
    isFirebaseInitialized: firebaseReady,
    isNeonConfigured: neonReady,
  );

  AuthIntroState? initialAuthIntro;
  try {
    final prefs = await SharedPreferences.getInstance();
    initialAuthIntro = AuthIntroNotifier.readFromPrefs(prefs);
  } catch (_) {
    initialAuthIntro = null;
  }

  runApp(
    ProviderScope(
      overrides: [
        appEnvironmentProvider.overrideWithValue(env),
        if (initialAuthIntro != null)
          initialAuthIntroStateProvider.overrideWithValue(initialAuthIntro),
      ],
      child: const HisabMateApp(),
    ),
  );
}
