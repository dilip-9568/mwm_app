import '../models/session_model.dart';

/// Mock authentication service for development.
/// This is a temporary implementation that will be replaced with real SAP backend API.
/// DO NOT use for production.
class MockAuthService {
  // Simulated user credentials (for development only)
  static const Map<String, String> _mockUsers = {
    'warehouse1': 'password123',
    'warehouse2': 'password456',
  };

  /// Authenticate user with username and password.
  /// Returns a SessionModel if successful.
  /// Throws an exception if authentication fails.
  Future<SessionModel> login(String username, String password) async {
    // Simulate network delay
    await Future.delayed(const Duration(milliseconds: 1000));

    // Validate credentials against mock data
    if (!_mockUsers.containsKey(username)) {
      throw Exception('Invalid username or password');
    }

    if (_mockUsers[username] != password) {
      throw Exception('Invalid username or password');
    }

    // Generate mock session
    final token = 'mock_token_${DateTime.now().millisecondsSinceEpoch}';
    final expiryTime = DateTime.now().add(const Duration(days: 7));

    return SessionModel(
      token: token,
      username: username,
      userId: 'user_$username',
      expiryTime: expiryTime,
    );
  }

  /// Validate if a session token is still valid.
  /// In a real implementation, this would call the backend.
  Future<bool> validateSession(String token) async {
    await Future.delayed(const Duration(milliseconds: 500));
    // For now, just return true if token exists
    return token.isNotEmpty;
  }

  /// Logout by invalidating the session.
  /// In a real implementation, this would call the backend.
  Future<void> logout() async {
    await Future.delayed(const Duration(milliseconds: 300));
    // Mock logout - session is cleared by SecureStorage
  }
}
