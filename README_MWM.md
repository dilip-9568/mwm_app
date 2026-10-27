# MWM - Mobile Warehouse Management

A professional Flutter application for warehouse management on Honeywell Android rugged devices.

**Status:** ✅ Phase 1 Foundation Complete

## Quick Start

### Install & Run
```bash
cd mwm_app
flutter pub get
flutter run
```

### Test Login
- Username: `warehouse1`
- Password: `password123`

## What's Included

### ✅ Phase 1 - Foundation (Complete)

- **Authentication** - Login, session persistence, secure storage, logout
- **Session Management** - Token storage, validation, restoration on startup
- **Protected Routing** - Automatic navigation based on authentication state
- **Professional UI** - Material Design 3, warehouse-friendly layout
- **API Client** - HTTP client ready for SAP integration (not yet connected)
- **Home Menu** - 12 placeholder buttons for warehouse operations
- **Scanner Abstraction** - Ready for Honeywell integration (not yet implemented)
- **Structured Logging** - Ready for production debugging
- **Environment Config** - Dev/UAT/Production support

## Project Structure

```
lib/
├── core/                    # Shared infrastructure
│   ├── config/             # Environment & API setup
│   ├── routing/            # Protected navigation
│   ├── storage/            # Session storage
│   ├── network/            # API client
│   └── theme/              # UI theme
│
├── features/               # Feature modules (independent)
│   ├── auth/              # Login, session, logout
│   ├── home/              # Main menu
│   ├── scanner/           # Barcode scanning abstraction
│   └── [11 more modules]  # Warehouse operations (placeholder)
│
└── shared/                # Shared utilities
    ├── services/          # Logger
    ├── widgets/           # Reusable UI components
    └── models/            # Shared data models
```

## How It Works

### Login Flow
```
App Start
  ↓ Check for valid session
  ├─ Session valid → Show Home screen
  └─ No session → Show Login screen
      ↓
      User enters credentials
      ↓
      Mock authentication (dev only)
      ↓
      Save session → Navigate to Home
      ↓
      User can logout → Clear session → Back to Login
```

### Key Features

| Feature | Status | Notes |
|---------|--------|-------|
| App startup & config | ✅ | Environment-aware configuration |
| Session storage | ✅ | Secure local storage, expiry validation |
| Login/Logout | ✅ | Mock auth for dev, real SAP API later |
| Protected routing | ✅ | Auth-based screen navigation |
| Professional UI | ✅ | Material Design 3, warehouse-optimized |
| API client | ✅ | HTTP foundation, not yet connected to SAP |
| Scanner support | ✅ | Abstraction only, Honeywell integration pending |
| Logging | ✅ | Structured logging ready for production |

## What's NOT Included (Phase 2+)

- Real SAP backend connection
- Honeywell scanner integration
- Warehouse operations (Goods Receipt, Picking, Stock Transfer, etc.)
- Offline support / local database
- Advanced forms & validation
- Notifications

## Documentation

| Document | Purpose |
|----------|---------|
| **README_MWM.md** | This file - overview & quick start |
| **ARCHITECTURE.md** | Detailed system design, patterns, flow diagrams |
| **QUICKSTART.md** | Setup, running, troubleshooting, IDE config |
| **PROJECT_SUMMARY.md** | Complete file listing, how each component works |
| **IMPLEMENTATION_CHECKLIST.md** | Phases 2-10 tasks, success criteria |

## Next Steps

### Phase 2: SAP Integration
1. Replace MockAuthService with real SAP login
2. Implement token validation & refresh
3. Configure real API endpoints

### Phase 3: First Feature (Goods Receipt Recommended)
1. Create data models for goods receipt
2. Implement SAP repository
3. Build receipt screen
4. Test end-to-end

### Phase 4: Honeywell Scanner
1. Confirm device model & OS version
2. Determine integration method (Intent/SDK/API)
3. Implement HoneywellScannerService
4. Integrate into warehouse features

### Phase 5+: Additional Features
- Picking
- Stock Transfer
- Stock Take
- Barcode Info
- Stock Data
- Settings

## Development

### Code Quality
```bash
flutter analyze          # Check for issues
flutter format lib/      # Format code
```

### Testing
```bash
flutter test            # Run unit tests (when added)
```

### Building
```bash
flutter build apk --release   # Build for Honeywell device
```

## Architecture Principles

1. **Clean Architecture** - Clear separation of presentation, domain, and data layers
2. **Feature-Based** - Each warehouse operation is a self-contained module
3. **Dependency Injection** - Provider pattern for easy testing & maintenance
4. **Scalability** - Features can be developed independently in parallel
5. **Testability** - Business logic separated from UI
6. **Maintainability** - Clear structure, single responsibility per folder

## Security

✅ Session tokens stored securely
✅ Authorization headers added to all API requests
✅ Error handling for unauthorized access
✅ Session expiry validation
✅ Logout clears all sensitive data

⚠️ **Production Note:** The hardcoded demo credentials will be replaced with real SAP authentication.

## Technology Stack

- **Framework:** Flutter 3.13+
- **Language:** Dart (null-safe)
- **State Management:** Provider
- **Storage:** shared_preferences
- **HTTP Client:** http
- **Logging:** logger
- **Target:** Android (Honeywell rugged devices)

## Demo Credentials

For development/testing:
- **warehouse1** / password123
- **warehouse2** / password456

⚠️ Development only. Will be replaced with real SAP credentials.

## Support

### Troubleshooting
1. App won't start? Run `flutter clean && flutter pub get`
2. Compilation errors? Check `flutter analyze` output
3. Session not persisting? Check SecureStorage implementation
4. Wrong API endpoint? Check `core/config/app_config.dart`

### Questions
- Architecture details → See `ARCHITECTURE.md`
- Getting started → See `QUICKSTART.md`
- File details → See `PROJECT_SUMMARY.md`
- Implementation plan → See `IMPLEMENTATION_CHECKLIST.md`

## Project Statistics

- **Total Dart Files:** 17
- **Lines of Code:** ~1,500
- **Documentation Lines:** ~1,500
- **Code Analysis:** ✅ No issues
- **Null Safety:** ✅ Enabled
- **Dependencies:** 6 production, 3 development

---

**Ready to start warehouse operations implementation?** See `IMPLEMENTATION_CHECKLIST.md` for Phase 2 tasks.
