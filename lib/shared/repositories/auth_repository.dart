import '../models/user.dart';

enum AuthError {
  invalidCredentials,

  /// The SAP server could not be reached.
  unreachable,

  /// SAP rejected the login for another reason; see [AuthException.message].
  server,
}

class AuthException implements Exception {
  const AuthException(this.error, [this.message]);
  final AuthError error;

  /// SAP's own error text, when there is one.
  final String? message;
}

/// Authentication against SAP Business One.
///
/// Live: Service Layer `POST /Login` / `POST /Logout`
/// (`service_layer/sl_auth_repository.dart`).
abstract interface class AuthRepository {
  Future<List<Company>> companies();

  /// [onLoadingCache] is called once the credentials are accepted, when
  /// the master data every screen needs starts loading.
  Future<Session> signIn({
    required Company company,
    required String username,
    required String password,
    void Function()? onLoadingCache,
  });

  Future<void> signOut();
}
