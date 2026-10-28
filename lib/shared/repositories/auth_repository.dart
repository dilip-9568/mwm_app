import '../models/user.dart';

enum AuthError { invalidCredentials }

class AuthException implements Exception {
  const AuthException(this.error);
  final AuthError error;
}

/// Authentication against CIT_EWS / SAP Business One.
///
/// Future implementation: `POST /api/auth/login`, `POST /api/auth/logout`
/// (see MWM_API_Requirements.pdf §3.1). Tokens must go to secure storage.
abstract interface class AuthRepository {
  Future<List<Company>> companies();

  Future<Session> signIn({required Company company, required String username, required String password});

  /// Signs in with the built-in demo profile. Demo builds only.
  Future<Session> demoAccess(Company company);

  Future<void> signOut();
}
