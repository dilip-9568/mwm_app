# MWM (Mobile Warehouse Management) - Architecture

## Project Overview

MWM is a Flutter-based mobile warehouse management application designed for Honeywell Android rugged warehouse devices. It connects to SAP Business One through a backend API to provide warehouse workers with tools for receiving goods, picking, stock transfers, and cycle counting.

## Current Phase: Foundation

This is Phase 1: Application Foundation. The following have been implemented:

- ✅ Application startup with session restoration
- ✅ Login screen with mock authentication
- ✅ Session persistence in secure local storage
- ✅ Protected routing (authenticated/unauthenticated states)
- ✅ Home/Main menu with placeholder buttons
- ✅ Logout functionality
- ✅ Professional theme and UI structure
- ✅ API client foundation (not yet connected to SAP)
- ✅ Scanner service abstraction (not yet implemented)

## Folder Structure

```
lib/
├── core/                          # Core application infrastructure
│   ├── config/
│   │   └── app_config.dart       # Environment and API configuration
│   ├── routing/
│   │   └── app_router.dart       # Navigation routing logic
│   ├── theme/
│   │   └── app_theme.dart        # Material design theme
│   ├── storage/
│   │   └── secure_storage.dart   # Session storage abstraction
│   └── network/
│       └── api_client.dart       # HTTP API client with auth headers
│
├── features/                      # Feature modules (independent, reusable)
│   ├── auth/                      # Authentication feature
│   │   ├── data/
│   │   │   ├── models/           # Data models (SessionModel)
│   │   │   ├── repositories/     # Repository pattern (AuthRepository)
│   │   │   └── services/         # Service layer (MockAuthService)
│   │   ├── domain/
│   │   │   └── models/           # Domain models (AuthResult)
│   │   └── presentation/
│   │       ├── pages/            # UI screens (LoginPage)
│   │       └── providers/        # State management (AuthProvider)
│   │
│   ├── home/                      # Home/Menu feature
│   │   └── presentation/
│   │       └── pages/            # Home screen with menu buttons
│   │
│   ├── scanner/                   # Scanner abstraction (placeholder)
│   │   └── domain/
│   │       └── services/         # ScannerService interface
│   │
│   ├── goods_receipt/            # Placeholder
│   ├── goods_receipt_order/      # Placeholder
│   ├── picking/                  # Placeholder
│   ├── delivery_note/            # Placeholder
│   ├── stock_transfer/           # Placeholder
│   ├── stock_transfer_request/   # Placeholder
│   ├── stock_transfer_picklist/  # Placeholder
│   ├── stock_take/               # Placeholder
│   ├── barcode_info/             # Placeholder
│   ├── stock_data/               # Placeholder
│   └── settings/                 # Placeholder
│
└── shared/                        # Shared utilities across features
    ├── services/
    │   └── logger_service.dart   # Logging service
    ├── widgets/                  # Reusable UI components
    ├── models/                   # Shared data models
    └── constants/                # App-wide constants

```

## Architecture Patterns

### 1. Feature-Based Architecture

Each warehouse operation (Goods Receipt, Picking, etc.) is a self-contained feature module with its own:
- **data**: Repositories, services, models
- **domain**: Business logic, entities
- **presentation**: UI, state management

### 2. Clean Architecture Layers

```
Presentation Layer (UI)
    ↓ (depends on)
Domain Layer (Business Logic)
    ↓ (depends on)
Data Layer (Repositories, APIs, Storage)
```

### 3. State Management: Provider Pattern

- `AuthProvider`: Manages authentication state globally
- Uses `ChangeNotifier` for reactive updates
- Integrated with `MultiProvider` for dependency injection

### 4. Secure Session Management

**How it works:**

1. App starts → `main()` calls `AppConfig.initialize()` and `SecureStorage.initialize()`
2. `AuthProvider` checks for valid session using `restoreSession()`
3. If valid session exists → user is logged in, navigate to Home
4. If no session → show Login screen
5. On login → `AuthRepository.login()` calls `MockAuthService` → session saved to `SecureStorage`
6. On logout → `SecureStorage.clearSession()` → navigate to Login

**Files Involved:**
- `core/storage/secure_storage.dart` - Persists tokens/sessions
- `features/auth/data/repositories/auth_repository.dart` - Orchestrates login/logout
- `features/auth/presentation/providers/auth_provider.dart` - State management

### 5. API Architecture (Foundation Only)

**Current state:** API client is ready but not connected to SAP.

**Files:**
- `core/config/app_config.dart` - Configures API base URL per environment
- `core/network/api_client.dart` - HTTP client with automatic Authorization header injection

**To connect to SAP later:**
1. Replace `MockAuthService.login()` with real SAP API call via `ApiClient`
2. Replace hardcoded mock data with real warehouse operation endpoints
3. Update `app_config.dart` with actual SAP API URLs

**Example future implementation:**
```dart
// Currently in MockAuthService:
final response = await _mockAuthService.login(username, password);

// Will become:
final response = await _apiClient.post(
  '/api/auth/login',
  {'username': username, 'password': password},
);
```

### 6. Scanner Abstraction (Foundation Only)

**Files:** `features/scanner/domain/services/scanner_service.dart`

The `ScannerService` is an abstract interface ready for Honeywell integration.

**Currently:** `MockScannerService` for development

**To integrate Honeywell scanner later:**
1. Confirm Honeywell device model and Android version
2. Determine integration method:
   - Intent-based wedge (scan sends keyboard event)
   - SDK integration
   - Device API
3. Implement `ScannerService` for the specific Honeywell model
4. Inject into features that need barcode scanning (e.g., Picking, Barcode Info)

**Example future usage:**
```dart
class PickingProvider extends ChangeNotifier {
  final ScannerService scannerService;

  PickingProvider(this.scannerService);

  Future<void> startPicking() async {
    await scannerService.initialize();
    await scannerService.startListening((barcode) {
      // Handle scanned barcode
    });
  }
}
```

## Login Flow

```
┌─────────────────────────────────────────────┐
│ App Startup (main.dart)                     │
│ - Initialize AppConfig                      │
│ - Initialize SecureStorage                  │
│ - Create AuthProvider                       │
└────────────────┬────────────────────────────┘
                 │
                 ↓
     ┌───────────────────────┐
     │ AuthProvider ctor     │
     │ _initializeSession()  │
     └────────┬──────────────┘
              │
              ↓
     ┌────────────────────────────────────┐
     │ Check SecureStorage for valid      │
     │ session token                      │
     └────────┬─────────────┬─────────────┘
              │             │
      Token   │             │  No Token
      Valid   │             │
              ↓             ↓
        ┌──────────┐   ┌──────────┐
        │ Home     │   │ Login    │
        │ Screen   │   │ Screen   │
        └──────────┘   └────┬─────┘
                             │
                    User enters credentials
                             │
                             ↓
                  ┌──────────────────────┐
                  │ AuthRepository.      │
                  │ login()              │
                  └──────────┬───────────┘
                             │
                    Calls MockAuthService
                             │
                             ↓
                  ┌──────────────────────┐
        ┌─────────│ Validate credentials │
        │         │ (hardcoded mock)     │
        │         └──────────┬───────────┘
        │                    │
        │        ┌───────────┴────────────┐
        │        │                        │
   Invalid    Valid                    Success
        │        │                        │
        │        ↓                        ↓
        │    Exception         ┌──────────────────────┐
        │              │       │ Save session to      │
        │              │       │ SecureStorage        │
        │              │       │ Return AuthResult()  │
        │              │       └──────────┬───────────┘
        │              │                  │
        │              └──────────┬───────┘
        │                         │
        └─────────────┬───────────┘
                      │
                      ↓
            ┌──────────────────┐
            │ AuthProvider     │
            │ isAuthenticated=T│
            │ notifyListeners()│
            └──────────┬───────┘
                       │
                       ↓
            ┌──────────────────┐
            │ AppRouter        │
            │ Navigate to Home │
            └──────────────────┘
```

## Demo Credentials (Mock Authentication)

For testing login with mock data:

| Username     | Password   |
|--------------|------------|
| warehouse1   | password123|
| warehouse2   | password456|

⚠️ **These are development-only hardcoded values in `MockAuthService`**

## Environment Configuration

**File:** `core/config/app_config.dart`

Currently configured for development. Will support:
- `development` - Local/dev environment
- `uat` - User Acceptance Testing
- `production` - Production environment

**API URLs are set in `AppConfig.initialize()`** - no hardcoded URLs in the app.

## Theme & UI

- **File:** `core/theme/app_theme.dart`
- Professional Material Design 3 theme
- Warehouse-friendly: large touch targets, clear text
- Light and dark mode support
- Color scheme designed for rugged device screens

## Logging

- **File:** `shared/services/logger_service.dart`
- Uses `logger` package for structured logging
- Easy to filter and export logs
- Ready for production use

## Next Steps (Phase 2+)

1. **SAP Backend Integration**
   - Replace MockAuthService with real SAP login endpoint
   - Implement authentication endpoints for each warehouse operation
   - Add error handling for SAP API failures

2. **Honeywell Scanner Integration**
   - Implement concrete `ScannerService` for target Honeywell device
   - Test with actual scanner hardware
   - Integrate barcode scanning into Picking and Barcode Info features

3. **First Warehouse Operation**
   - Implement Goods Receipt workflow
   - Create data models, repositories, screens
   - Connect to SAP API endpoints

4. **Additional Features**
   - Complete remaining warehouse operations
   - Add offline support
   - Implement user preferences/settings

## Key Files Overview

| File | Purpose |
|------|---------|
| `main.dart` | App entry point, Provider setup |
| `core/config/app_config.dart` | Environment & API configuration |
| `core/routing/app_router.dart` | Navigation routing |
| `core/theme/app_theme.dart` | UI theme & colors |
| `core/storage/secure_storage.dart` | Session persistence |
| `core/network/api_client.dart` | HTTP client with auth |
| `features/auth/presentation/providers/auth_provider.dart` | Auth state management |
| `features/auth/data/repositories/auth_repository.dart` | Auth business logic |
| `features/auth/data/services/mock_auth_service.dart` | Mock login (dev only) |
| `features/home/presentation/pages/home_page.dart` | Main menu screen |
| `features/scanner/domain/services/scanner_service.dart` | Scanner abstraction |

## Testing the Current Foundation

1. **Login Flow:**
   - Start app → Login screen appears
   - Enter warehouse1 / password123
   - Navigate to Home menu
   - Restart app → Home screen appears immediately (session restored)
   - Logout → Returns to Login screen

2. **Error Handling:**
   - Try invalid credentials → Error message shown
   - Try wrong password → Handled gracefully

3. **Code Quality:**
   - Run `flutter analyze` → No issues
   - All null safety rules enforced
   - Clean architecture separation maintained
