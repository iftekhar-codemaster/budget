import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/config/app_environment.dart';
import 'data/providers/repository_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Safe Firebase bootstrap:
  // Automatically runs in live Firebase mode once `google-services.json` /
  // `firebase_options.dart` are added, and gracefully falls back to
  // Hostel Demo Mode (`BackendMode.mockDemo`) during local agent development!
  var firebaseReady = false;
  try {
    await Firebase.initializeApp();
    firebaseReady = true;
  } catch (_) {
    firebaseReady = false;
  }

  final env = AppEnvironment(
    backendMode:
        firebaseReady ? BackendMode.firebaseLive : BackendMode.mockDemo,
    isFirebaseInitialized: firebaseReady,
  );

  runApp(
    ProviderScope(
      overrides: [
        appEnvironmentProvider.overrideWithValue(env),
      ],
      child: const HisabMateApp(),
    ),
  );
}
