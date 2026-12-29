import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../../data/auth_repository.dart';

class SessionViewModel extends ChangeNotifier {
  SessionViewModel(this.repository) {
    if (repository == null) {
      ready = true;
      return;
    }
    _subscription = repository!.changes.listen(
      _onUser,
      onError: (Object error) {
        account = null;
        ready = true;
        sessionWarning = 'Could not restore the Firebase session.';
        if (!_disposed) notifyListeners();
      },
    );
  }

  final AuthRepository? repository;
  bool get configured => repository != null;
  bool ready = false;
  VaultAccount? account;
  String? sessionWarning;
  bool _disposed = false;
  StreamSubscription<User?>? _subscription;
  Future<void> _tokenWork = Future.value();

  void _queueToken(User? user) {
    _tokenWork = _tokenWork.then((_) async {
      bool stored;
      try {
        stored = await repository!.storeToken(user);
      } catch (_) {
        stored = false;
      }
      if (_disposed || account?.uid != user?.uid) return;
      sessionWarning = stored
          ? null
          : 'Secure session storage is unavailable. Retry when connected.';
      notifyListeners();
    });
  }

  void _onUser(User? user) {
    account = repository!.accountOf(user);
    ready = true;
    sessionWarning = null;
    notifyListeners();
    _queueToken(user);
  }

  Future<void> authenticate(
    String email,
    String password, {
    required bool register,
  }) async {
    if (repository == null) throw StateError('Firebase setup is required.');
    await repository!.authenticate(email, password, register: register);
  }

  Future<void> signOut() async {
    if (repository == null) return;
    await repository!.signOut();
    _queueToken(null);
    await _tokenWork;
  }

  @override
  void dispose() {
    _disposed = true;
    _subscription?.cancel();
    super.dispose();
  }
}
