class AppConfig {
  static const String appName = 'MWM';
  static const String appVersion = '1.0.0';

  static late String apiBaseUrl;
  static late String environment;

  static Future<void> initialize() async {
    environment = const String.fromEnvironment('ENV', defaultValue: 'development');

    switch (environment) {
      case 'production':
        apiBaseUrl = 'https://api.sap.example.com';
        break;
      case 'uat':
        apiBaseUrl = 'https://api-uat.sap.example.com';
        break;
      case 'development':
      default:
        apiBaseUrl = 'https://api-dev.sap.example.com';
    }
  }

  static bool get isDevelopment => environment == 'development';
  static bool get isProduction => environment == 'production';
  static bool get isUAT => environment == 'uat';
}
