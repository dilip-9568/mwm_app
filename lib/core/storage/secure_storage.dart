import 'package:shared_preferences/shared_preferences.dart';

class SecureStorage {
  static const String _sessionTokenKey = 'session_token';
  static const String _usernameKey = 'username';
  static const String _userIdKey = 'user_id';
  static const String _expiryKey = 'session_expiry';

  static late SharedPreferences _prefs;

  static Future<void> initialize() async {
    _prefs = await SharedPreferences.getInstance();
  }

  static Future<void> saveSession({
    required String token,
    required String username,
    required String userId,
    required DateTime expiry,
  }) async {
    await _prefs.setString(_sessionTokenKey, token);
    await _prefs.setString(_usernameKey, username);
    await _prefs.setString(_userIdKey, userId);
    await _prefs.setString(_expiryKey, expiry.toIso8601String());
  }

  static String? getSessionToken() {
    return _prefs.getString(_sessionTokenKey);
  }

  static String? getUsername() {
    return _prefs.getString(_usernameKey);
  }

  static String? getUserId() {
    return _prefs.getString(_userIdKey);
  }

  static DateTime? getSessionExpiry() {
    final expiry = _prefs.getString(_expiryKey);
    if (expiry == null) return null;
    return DateTime.parse(expiry);
  }

  static bool isSessionValid() {
    final token = getSessionToken();
    if (token == null) return false;

    final expiry = getSessionExpiry();
    if (expiry == null) return false;

    return DateTime.now().isBefore(expiry);
  }

  static Future<void> clearSession() async {
    await _prefs.remove(_sessionTokenKey);
    await _prefs.remove(_usernameKey);
    await _prefs.remove(_userIdKey);
    await _prefs.remove(_expiryKey);
  }
}
