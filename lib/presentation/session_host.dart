import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app.dart';
import '../core/app_theme.dart';
import '../data/settings_repository.dart';
import '../data/database/app_database.dart';
import '../data/sync/cloud_sync_store.dart';
import '../data/sync/local_sync_store.dart';
import '../data/sync/sync_engine.dart';
import 'viewmodels/session_view_model.dart';
import 'viewmodels/sync_view_model.dart';
import 'viewmodels/vault_view_model.dart';

class SessionHost extends StatelessWidget {
  const SessionHost({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionViewModel>();
    if (!session.ready) return const _StartupScreen();
    return _AccountVault(
      key: ValueKey(session.account?.uid),
      uid: session.account?.uid,
    );
  }
}

class _AccountVault extends StatefulWidget {
  const _AccountVault({super.key, required this.uid});
  final String? uid;

  @override
  State<_AccountVault> createState() => _AccountVaultState();
}

class _AccountVaultState extends State<_AccountVault> {
  late Future<AppDatabase> _future;
  AppDatabase? _database;
  SyncViewModel? _sync;

  @override
  void initState() {
    super.initState();
    _future = _open();
  }

  Future<AppDatabase> _open() async {
    final repository = context.read<SessionViewModel>().repository;
    final db = await AppDatabase.open(userId: widget.uid);
    if (!mounted) {
      await db.close();
      throw StateError('The account changed.');
    }
    _database = db;
    if (widget.uid != null && repository != null) {
      _sync = SyncViewModel(
        SyncEngine(
          LocalSyncStore(db),
          FirestoreSyncStore(
            FirebaseFirestore.instance,
            repository.auth,
            widget.uid!,
          ),
        ),
      );
    }
    return db;
  }

  @override
  void dispose() {
    final db = _database;
    final sync = _sync;
    unawaited(() async {
      try {
        await sync?.shutdown();
      } finally {
        await db?.close();
      }
    }());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AppDatabase>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _StartupScreen(
            error: 'Unable to open local storage.',
            retry: () => setState(() => _future = _open()),
          );
        }
        final db = snapshot.data;
        if (db == null) return const _StartupScreen();
        return MultiProvider(
          providers: [
            Provider<AppDatabase>.value(value: db),
            ChangeNotifierProvider(create: (_) => VaultViewModel(db)),
            if (_sync != null)
              ChangeNotifierProvider<SyncViewModel>.value(value: _sync!),
          ],
          // Replacing the account key also replaces the Navigator and editors.
          child: const DocumentVaultApp(),
        );
      },
    );
  }
}

class _StartupScreen extends StatelessWidget {
  const _StartupScreen({this.error, this.retry});
  final String? error;
  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) => MaterialApp(
    locale: const Locale('en'),
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    themeMode: switch (context.read<SettingsRepository?>()?.darkMode) {
      true => ThemeMode.dark,
      false => ThemeMode.light,
      null => ThemeMode.system,
    },
    home: Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: error == null
                ? const CircularProgressIndicator()
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(error!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: retry,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    ),
  );
}
