import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

typedef VaultAccount = ({String uid, String email});

class SecureSessionStore {
  SecureSessionStore([this.storage = const FlutterSecureStorage()]);
  final FlutterSecureStorage storage;
  static const key = 'document_vault.firebase_session';

  Future<void> save(String uid, String token) => storage.write(
    key: key,
    value: jsonEncode({'uid': uid, 'idToken': token}),
  );

  Future<({String uid, String token})?> read() async {
    final raw = await storage.read(key: key);
    if (raw == null) return null;
    final value = jsonDecode(raw);
    if (value is! Map ||
        value['uid'] is! String ||
        value['idToken'] is! String) {
      await clear();
      return null;
    }
    return (uid: value['uid'] as String, token: value['idToken'] as String);
  }

  Future<void> clear() => storage.delete(key: key);
}

class AuthRepository {
  AuthRepository(this.auth, this.secureStore);
  final FirebaseAuth auth;
  final SecureSessionStore secureStore;

  Stream<User?> get changes => auth.idTokenChanges();

  VaultAccount? accountOf(User? user) =>
      user == null ? null : (uid: user.uid, email: user.email ?? '');

  Future<void> authenticate(
    String email,
    String password, {
    required bool register,
  }) async {
    try {
      if (register) {
        await auth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
      } else {
        await auth.signInWithEmailAndPassword(email: email, password: password);
      }
    } on FirebaseAuthException catch (error) {
      throw StateError(switch (error.code) {
        'invalid-email' => 'Enter a valid email address.',
        'weak-password' => 'Use a password with at least six characters.',
        'email-already-in-use' => 'An account already exists for this email.',
        'invalid-credential' ||
        'user-not-found' ||
        'wrong-password' => 'The email or password is incorrect.',
        'network-request-failed' =>
          'Check your internet connection and try again.',
        'too-many-requests' => 'Too many attempts. Please try again later.',
        'user-disabled' => 'This account is disabled.',
        'operation-not-allowed' => 'Email sign-in is not enabled in Firebase.',
        _ => 'Could not authenticate. Please try again.',
      });
    }
  }

  Future<void> signOut() => auth.signOut();

  // The SDK owns authentication and token refresh. The encrypted copy is
  // never used to authenticate a different user or bypass Firebase.
  Future<bool> storeToken(User? user) async {
    if (auth.currentUser?.uid != user?.uid) return true;
    if (user == null) {
      await secureStore.clear();
      return true;
    }
    final cached = await secureStore.read();
    if (cached != null && cached.uid != user.uid) await secureStore.clear();
    String? token;
    try {
      token = await user.getIdToken().timeout(const Duration(seconds: 6));
    } catch (_) {
      // Offline refresh may fail; retain only a token for this same account.
      return cached?.uid == user.uid && cached!.token.isNotEmpty;
    }
    if (auth.currentUser?.uid != user.uid) return true;
    if (token == null || token.isEmpty) {
      return cached?.uid == user.uid && cached!.token.isNotEmpty;
    }
    await secureStore.save(user.uid, token);
    return true;
  }
}
