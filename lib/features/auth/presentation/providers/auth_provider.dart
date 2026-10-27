import 'package:flutter/material.dart';
import '../../data/repositories/auth_repository.dart';
import '../../../../core/storage/secure_storage.dart';
import '../../../../shared/services/logger_service.dart';

class AuthProvider extends ChangeNotifier {
  final AuthRepository _authRepository = AuthRepository();
  final LoggerService _logger = LoggerService();

  bool _isAuthenticated = false;
  bool _isLoading = true;
  String? _username;
  String? _userId;
  String? _error;

  bool get isAuthenticated => _isAuthenticated;
  bool get isLoading => _isLoading;
  String? get username => _username;
  String? get userId => _userId;
  String? get error => _error;

  AuthProvider() {
    _initializeSession();
  }

  Future<void> _initializeSession() async {
    _isLoading = true;
    notifyListeners();

    try {
      await SecureStorage.initialize();
      final hasValidSession = await _authRepository.restoreSession();

      if (hasValidSession) {
        _isAuthenticated = true;
        _username = _authRepository.getCurrentUsername();
        _userId = _authRepository.getCurrentUserId();
        _logger.info('Session restored for user: $_username');
      } else {
        _isAuthenticated = false;
        _username = null;
        _userId = null;
      }
    } catch (e) {
      _logger.error('Failed to initialize session: $e');
      _isAuthenticated = false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> login(String username, String password) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await _authRepository.login(username, password);

      if (result.isSuccess) {
        _isAuthenticated = true;
        _username = result.username;
        _userId = result.userId;
        _error = null;
        _logger.info('Login successful for user: $username');
      } else {
        _isAuthenticated = false;
        _error = result.error ?? 'Login failed';
        _logger.error('Login failed: ${result.error}');
      }
    } catch (e) {
      _isAuthenticated = false;
      _error = e.toString();
      _logger.error('Login error: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }

    return _isAuthenticated;
  }

  Future<void> logout() async {
    _isLoading = true;
    notifyListeners();

    try {
      await _authRepository.logout();
      _isAuthenticated = false;
      _username = null;
      _userId = null;
      _error = null;
      _logger.info('Logout successful');
    } catch (e) {
      _error = e.toString();
      _logger.error('Logout error: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }
}
