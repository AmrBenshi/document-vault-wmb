import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'data/auth_repository.dart';
import 'data/settings_repository.dart';
import 'data/database/app_database.dart';
import 'presentation/session_host.dart';
import 'presentation/viewmodels/session_view_model.dart';
import 'presentation/viewmodels/vault_view_model.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SettingsRepository? settings;
  try {
    settings = await SettingsRepository.open();
  } catch (_) {
    debugPrint('Settings storage is unavailable.');
  }
  AuthRepository? auth;
  try {
    // Android resources are generated from the owner's google-services.json.
    await Firebase.initializeApp();
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: false,
    );
    auth = AuthRepository(FirebaseAuth.instance, SecureSessionStore());
  } catch (_) {
    // A project without Firebase configuration is still a usable local vault.
    debugPrint('Firebase is unavailable. Starting in local mode.');
  }
  runApp(
    MultiProvider(
      providers: [
        if (settings != null)
          Provider<SettingsRepository>.value(value: settings),
        ChangeNotifierProvider(create: (_) => SessionViewModel(auth)),
      ],
      child: const SessionHost(),
    ),
  );
}

// Local vault entry point also used by widget tests.
Widget vaultApp(AppDatabase db, {SettingsRepository? settings}) =>
    MultiProvider(
      providers: [
        if (settings != null)
          Provider<SettingsRepository>.value(value: settings),
        Provider<AppDatabase>(
          create: (_) => db,
          lazy: false,
          dispose: (_, database) => database.close(),
        ),
        ChangeNotifierProvider(create: (_) => VaultViewModel(db)),
      ],
      child: const DocumentVaultApp(),
    );
