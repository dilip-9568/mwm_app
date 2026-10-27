import '../../domain/models/auth_result.dart';
import '../services/mock_auth_service.dart';
import '../../../../shared/services/logger_service.dart';
import '../../../../core/storage/secure_storage.dart';

class AuthRepository {
  final MockAuthService _mockAuthService = MockAuthService();
  final LoggerService _logger = LoggerService();

  /// Attempt to login with username and password.
  /// Returns AuthResult with success or error information.
  Future<AuthResult> login(String username, String password) async {
    try {
      _logger.info('Attempting login for user: $username');

      final session = await _mockAuthService.login(username, password);

      // Save session to secure storage
      await SecureStorage.saveSession(
        token: session.token,
        username: session.username,
        userId: session.userId,
        expiry: session.expiryTime,
      );

      _logger.info('Login successful for user: $username');
      return AuthResult.success(username: username, userId: session.userId);
    } catch (e) {
      _logger.error('Login failed: $e');
      return AuthResult.failure(error: e.toString());
    }
  }

  /// Check if a valid session exists.
  /// Returns true if session is valid, false otherwise.
  bool hasValidSession() {
    return SecureStorage.isSessionValid();
  }

  /// Get the current username from session.
  String? getCurrentUsername() {
    return SecureStorage.getUsername();
  }

  /// Get the current user ID from session.
  String? getCurrentUserId() {
    return SecureStorage.getUserId();
  }

  /// Logout and clear session.
  Future<void> logout() async {
    try {
      _logger.info('Logging out current user');
      await _mockAuthService.logout();
      await SecureStorage.clearSession();
      _logger.info('Logout successful');
    } catch (e) {
      _logger.error('Logout error: $e');
      rethrow;
    }
  }

  /// Restore session from secure storage if it exists and is valid.
  /// This is called on app startup.
  Future<bool> restoreSession() async {
    try {
      if (SecureStorage.isSessionValid()) {
        final token = SecureStorage.getSessionToken();
        final username = SecureStorage.getUsername();

        if (token != null && username != null) {
          _logger.info('Session restored for user: $username');
          return true;
        }
      }
      return false;
    } catch (e) {
      _logger.error('Session restore error: $e');
      return false;
    }
  }
}
