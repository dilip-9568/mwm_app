# CIT Mobile Warehouse (CIT_MWM)

Android warehouse app for SAP Business One, built with Flutter.

The app talks directly to the **SAP Business One Service Layer** (REST/OData). The server URL and
the company databases offered at login are set in Settings; the default company is `SBODEMO`.
There is no offline or demo mode: every screen shows live SAP data and every posting creates a
real SAP document.

| | |
|---|---|
| Package ID | `com.hubergroup.mwm` |
| Platform | Android 11+ (`minSdk 30`) |
| Stack | Flutter 3.47 · Riverpod 3 · GoRouter 18 · Material 3 (custom design system) |
| Languages | English, German, Hungarian |

## Run

```bash
flutter pub get
flutter run                 # device or emulator
flutter test                # unit tests (live Service Layer tests need MWM_SL_* env vars)
flutter build apk --debug   # build/app/outputs/flutter-apk/app-debug.apk
```

## Using the app

- **Sign in:** choose the company, then sign in with a SAP Business One user. Only the user name
  and company are remembered, never the password.
- **Scanning:** every workflow has a scan panel. On Honeywell handhelds the yellow side keys (or
  **F2**) fire the built-in scanner; there is no on-screen Scan button, as in the old app. On phones
  the **Scan** button opens the camera. You can also type a code and press Enter; keyboard-wedge
  scanners work the same way.
- **Function keys:** F1 location/bin · F2 scan · F3 review/save · Del remove line (only while the
  scan field is empty) · Tab next line. The same actions appear as on-screen key caps.
- **Info mode:** the *Info* toggle in the scan panel shows what a code is without adding lines.

The parser accepts AIM identifiers (`]C1`, `]d2`, `]Q3`, `]e0`), bracketed AIs, raw GS separators,
and the prefix, suffix and FNC1 replacement configured in Settings.

## Architecture

```
lib/
  app/            app.dart, router.dart (GoRouter + auth guard), modules.dart, theme/ (tokens, palette, theme)
  core/
    constants/    app metadata
    scanner/      barcode_parser.dart (GS1), scanner_service.dart (abstraction), scan_feedback.dart
    utilities/    formatters, localized labels, message mapping, context extensions
    widgets/      design-system components (scan panel, location locks, quantity keypad,
                  line tiles, review/success pages, skeletons, badges…)
  features/       one folder per module: application/ (Riverpod controllers) + presentation/ (pages)
  shared/
    models/       widget-free domain models mirroring SAP B1 objects (OPDN, OIGN, OIGE, ODLN, OWTR, OWTQ, OINC, OPKL)
    repositories/ repository interfaces, service_layer/ implementations, providers.dart (injection point)
    state/        app-wide state: settings, session, data revision, cached master data
    transaction/  scan-driven engine shared by Goods Receipt, Goods Issue, Stock Transfer and Transfer Request
    validation/   pure validation rules returning issue codes (localized in the UI)
  l10n/           app_en.arb (template), app_de.arb, app_hu.arb
```

- **UI → controller → repository interface.** Widgets never call Service Layer directly.
  Controllers hold workflow state and business rules; the repositories in
  `shared/repositories/service_layer/` map them to Service Layer entities and saved queries.
- **Validation is separate from the UI.** `shared/validation/validators.dart` returns
  `ValidationIssue` codes. Scan handlers return `ScanNotice` codes. `core/utilities/message_text.dart`
  maps both to localized text.

## SAP Business One Service Layer

`shared/repositories/providers.dart` wires every repository interface to its Service Layer
implementation for the signed-in session (`slSessionProvider`). Label printing does not go through
SAP, see below.

## Label printing

The handheld sends labels straight to the printer over the network (raw port 9100), without a print
server. Printers are set up on each device under Label Printing → Printer: make, address, warehouse,
label size and resolution.

- Zebra printers (Hubergroup UK: ZD230) get ZPL, SATO printers (the other sites) get SBPL; see
  `core/printing/printer_language.dart`.
- The label is drawn once (`core/printing/label_drawing.dart`) and sent as an image, so it looks the
  same on every model. The preview is the same drawing.
- The printer needs a network connection. A ZD230 has only USB as standard; Ethernet or Wi-Fi is
  fitted at the factory.

## Live test

The live test (`test/service_layer_live_test.dart`) runs against a real company and finds its own
fixtures there:

```bash
MWM_SL_URL=https://host:50000/b1s/v1 MWM_SL_DB=SBODEMO MWM_SL_USER=manager MWM_SL_PASSWORD=... \
  flutter test test/service_layer_live_test.dart
```

`MWM_SL_WRITE=1` also posts documents; use it only on a test company.

**Scanner hardware:** Honeywell is the only supported handheld. `HardwareScannerService`
(lib/core/scanner/scanner_service.dart) talks to
android/app/src/main/kotlin/com/hubergroup/mwm/HardwareScanner.kt, which claims the Honeywell scan
service and receives decodes as broadcast intents (GS1 separators kept). It is picked automatically
when the Honeywell service is installed, or forced in Settings. Keyboard-wedge input works through
the focused scan field on any other device.

## Notes

- Models are hand-written immutable classes. Freezed and json_serializable were not added because
  there is no JSON I/O in this phase. Add `fromJson`/`toJson` together with the real repositories.
- Fonts (Inter, OFL) are bundled in `assets/fonts`, so the app never downloads anything at runtime.
- The older markdown files in the repository root (`ARCHITECTURE.md`, `PHASE_3_COMPLETE.md`, …)
  describe the previous Provider-based prototype. That prototype was replaced and is still
  available in git history (commit `94518d2`).
