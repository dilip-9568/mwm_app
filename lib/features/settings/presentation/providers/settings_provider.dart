import 'package:flutter/foundation.dart';

class SettingsProvider extends ChangeNotifier {
  String _displayName = 'Warehouse Worker';
  String _warehouse = 'Warehouse A';
  bool _notificationsEnabled = true;
  String _appVersion = '1.0.0';

  String get displayName => _displayName;
  String get warehouse => _warehouse;
  bool get notificationsEnabled => _notificationsEnabled;
  String get appVersion => _appVersion;

  void setDisplayName(String name) {
    _displayName = name;
    notifyListeners();
  }

  void setWarehouse(String wh) {
    _warehouse = wh;
    notifyListeners();
  }

  void setNotificationsEnabled(bool enabled) {
    _notificationsEnabled = enabled;
    notifyListeners();
  }
}
