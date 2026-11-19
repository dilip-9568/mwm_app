import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_settings.dart';

/// Overridden in `main.dart` with the loaded instance.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPreferencesProvider must be overridden'),
);

abstract interface class SettingsRepository {
  AppSettings load();
  Future<void> save(AppSettings settings);
}

/// Persists non-sensitive device settings in SharedPreferences.
/// This is a real (non-mock) implementation and stays as-is later.
class PrefsSettingsRepository implements SettingsRepository {
  PrefsSettingsRepository(this._prefs);

  final SharedPreferences _prefs;
  static const _key = 'cit_mwm.settings.v1';

  @override
  AppSettings load() {
    final raw = _prefs.getString(_key);
    if (raw == null) return const AppSettings();
    try {
      return AppSettings.fromJson(jsonDecode(raw) as Map<String, Object?>);
    } catch (_) {
      return const AppSettings();
    }
  }

  @override
  Future<void> save(AppSettings settings) => _prefs.setString(_key, jsonEncode(settings.toJson()));
}

@immutable
class ConnectionCheck {
  const ConnectionCheck({
    required this.success,
    required this.latencyMs,
    this.serviceVersion,
    this.sapVersion,
    this.error,
  });

  final bool success;
  final int latencyMs;
  final String? serviceVersion;
  final String? sapVersion;

  /// Why the test failed, e.g. a TLS or network error.
  final String? error;
}

/// Connectivity to SAP Business One Service Layer.
abstract interface class ConnectionRepository {
  Future<ConnectionCheck> test({required String host, required String url, required String sapServer});
}
