# MWM Quick Start Guide

## Prerequisites

- Flutter SDK installed
- Android SDK for Honeywell device target
- VS Code with Flutter extension (recommended)

## Running the Application

### 1. Install Dependencies

```bash
cd mwm_app
flutter pub get
```

### 2. Run on Android Device/Emulator

```bash
flutter run
```

Or with specific device:
```bash
flutter run -d <device-id>
```

### 3. Build APK (Android)

```bash
flutter build apk --release
```

## Testing Login

**Demo Credentials:**
- Username: `warehouse1`
- Password: `password123`

Alternative:
- Username: `warehouse2`
- Password: `password456`

### Login Test Sequence

1. App starts → Login screen appears
2. Enter credentials above
3. Tap "Login"
4. Loading spinner shows
5. Navigate to Home menu (success)
6. Tap "Logout" → Confirm → Back to Login screen

### Session Persistence Test

1. Login with credentials
2. Press device back button or close app
3. Reopen app
4. Home screen appears immediately (session was persisted)
5. Close app again
6. Logout → then reopen app
7. Login screen appears (session was cleared)

## Development Commands

```bash
# Analyze code
flutter analyze

# Format code
flutter format lib/

# Run tests (when added)
flutter test

# Build for specific environment
flutter run --dart-define=ENV=production

# Hot reload (while running)
# Press 'r' in terminal, or save file in editor

# Hot restart (while running)
# Press 'R' in terminal
```

## Project Structure Quick Reference

```
lib/
├── core/              # Shared infrastructure (config, routing, storage, API)
├── features/          # Feature modules (auth, home, scanner, warehouse ops)
├── shared/            # Shared utilities (logger, widgets)
└── main.dart          # Entry point
```

## Key Configuration Files

### Environment Setup
**File:** `lib/core/config/app_config.dart`

To change API endpoint:
```dart
// Currently:
apiBaseUrl = 'https://api-dev.sap.example.com';  // development

// Change to:
apiBaseUrl = 'https://api-uat.sap.example.com';  // UAT
apiBaseUrl = 'https://api.sap.example.com';       // Production
```

### Theme Customization
**File:** `lib/core/theme/app_theme.dart`

Colors, fonts, button styles all centralized here.

### Mock Authentication
**File:** `lib/features/auth/data/services/mock_auth_service.dart`

To add more test credentials:
```dart
static const Map<String, String> _mockUsers = {
  'warehouse1': 'password123',
  'warehouse2': 'password456',
  'warehouse3': 'password789',  // Add new
};
```

## IDE Setup (VS Code)

### Extensions
- Flutter (official)
- Dart (official)
- Awesome Flutter Snippets (optional)

### Recommended Settings (.vscode/settings.json)
```json
{
  "[dart]": {
    "editor.formatOnSave": true,
    "editor.codeActionsOnSave": {
      "source.fixAll": true
    }
  }
}
```

### Debug Configuration (.vscode/launch.json)
```json
{
  "version": "0.2.0",
  "configurations": [
    {
      "name": "Flutter",
      "type": "dart",
      "request": "launch",
      "program": "lib/main.dart",
      "cwd": "."
    }
  ]
}
```

## Common Issues

### Issue: "Target of URI doesn't exist"
**Solution:** Run `flutter pub get` to download dependencies

### Issue: "Undefined class" errors
**Solution:** 
1. Run `flutter clean`
2. Run `flutter pub get`
3. Restart IDE

### Issue: App won't run on device
**Solution:**
1. Check device is connected: `flutter devices`
2. Accept any SDK prompts on device
3. Try `flutter run -v` for verbose output

## Next Development Steps

### After Foundation is Working:

1. **Replace Mock Auth with Real SAP**
   - Update `AuthRepository` to call SAP API
   - Remove `MockAuthService`
   - Implement proper error handling

2. **Implement First Warehouse Feature**
   - Example: Goods Receipt
   - Create models, repository, UI
   - Connect to SAP endpoints

3. **Integrate Honeywell Scanner**
   - Implement `ScannerService` for target device
   - Test with actual hardware
   - Integrate into warehouse features

4. **Add Data Persistence**
   - Use `sqflite` for offline data
   - Sync when online

5. **Testing**
   - Write unit tests for repositories
   - Write widget tests for screens
   - Integration tests for workflows

## Documentation

- **Architecture Details:** See `ARCHITECTURE.md`
- **Feature Implementation Guide:** (To be added)
- **SAP API Integration Guide:** (To be added)
- **Honeywell Scanner Integration Guide:** (To be added)

## Support

For issues or questions:
1. Check `ARCHITECTURE.md` for system design
2. Review code comments in `lib/core/`
3. Check `flutter analyze` output for lint issues
4. Run `flutter doctor` for environment issues
