import 'package:aquaqueu/models/auth_identity.dart';

abstract interface class AuthRepository {
  AuthIdentity? get currentUser;
  Stream<AuthIdentity?> get authStateChanges;

  Future<AuthIdentity> register({
    required String email,
    required String password,
  });

  Future<void> login({required String email, required String password});
  Future<bool> signInWithGoogle();
  Future<void> sendPasswordResetEmail(String email);
  Future<void> logout();
}
