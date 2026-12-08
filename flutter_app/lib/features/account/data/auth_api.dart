import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Thin seam over FirebaseAuth so screens can be tested with a fake.
abstract class AuthApi {
  Future<void> signIn(String email, String password);

  /// Creates the account and sends the verification mail
  Future<void> register(String email, String password);
  Future<void> sendVerification();
  Future<void> sendPasswordReset(String email);

  /// Reload the user and report whether the e-mail is verified now
  Future<bool> reloadVerified();
  Future<void> signOut();
}

/// Error carrying the Firebase code (without "auth/"), for authErrorKey
class AuthFailure implements Exception {
  AuthFailure(this.code, this.message);
  final String code;
  final String message;
  @override
  String toString() => message;
}

class FirebaseAuthApi implements AuthApi {
  FirebaseAuth get _a => FirebaseAuth.instance;

  Future<T> _wrap<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(e.code, e.message ?? e.code);
    }
  }

  @override
  Future<void> signIn(String email, String password) => _wrap(() => _a.signInWithEmailAndPassword(email: email, password: password));

  @override
  Future<void> register(String email, String password) => _wrap(() async {
        final c = await _a.createUserWithEmailAndPassword(email: email, password: password);
        await c.user?.sendEmailVerification();
      });

  @override
  Future<void> sendVerification() => _wrap(() async => _a.currentUser?.sendEmailVerification());

  @override
  Future<void> sendPasswordReset(String email) => _wrap(() => _a.sendPasswordResetEmail(email: email));

  @override
  Future<bool> reloadVerified() => _wrap(() async {
        final u = _a.currentUser;
        if (u == null) return false;
        await u.reload();
        // the id token must refresh so the rules see email_verified == true
        await _a.currentUser?.getIdToken(true);
        return _a.currentUser?.emailVerified ?? false;
      });

  @override
  Future<void> signOut() => _a.signOut();
}

final authApiProvider = Provider<AuthApi>((ref) => FirebaseAuthApi());
