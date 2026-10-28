# CIT Mobile Warehouse (CIT_MWM)

Android warehouse app for SAP Business One, built with Flutter.

**Current phase: UI-first.** Every screen and workflow is fully interactive. They all run on a seeded,
in-memory demo dataset. There are **no network calls, no backend, and no SAP integration** in
this build. Connectivity tests and postings are simulated, and the UI labels them that way.

| | |
|---|---|R
| Package ID | `com.collin_it.cit_mwm` |
| Platform | Android 11+ (`minSdk 30`) |
| Stack | Flutter 3.47 · Riverpod 3 · GoRouter 18 · Material 3 (custom design system) |
| Languages | English, German, Hungarian |

## Run

```bash
flutter pub get
flutter run                 # device or emulator
flutter test                # unit, widget and route-tour tests
flutter build apk --debug   # build/app/outputs/flutter-apk/app-debug.apk
```

## Demo guide

- **Sign in:** use **Use demo access**, or `demo` / `demo` (also `anagy` / `demo`). Any other
  password shows the authentication error state. Only the user name and company are remembered,
  never the password.
- **Scanning:** every workflow has a scan panel. The **Scan** button (or **F2**) feeds the next
  context-aware demo barcode into the simulated scanner. The ▾ menu lists every sample code.
  You can also type a code and press Enter; keyboard-wedge scanners work the same way.
- **Function keys:** F1 location/bin · F2 scan · F3 review/save · Del remove line (only while the
  scan field is empty) · Tab next line. The same actions appear as on-screen key caps.
- **Info mode:** the *Info* toggle in the scan panel shows what a code is without adding lines.
- **Simulated server failure:** in Settings, enter a host containing `offline` or `fail` and
  run *Test connection*.

### Sample barcodes

| Scenario | Example |
|---|---|
| Item EAN-13 | `4012345000016` (FAS-1001) |
| GS1-128 with batch and count | `]C1` `01 04012345000054` `30 12` ‹GS› `10 B2410-017` |
| GS1-128 with serial | `(01)04012345000108(21)SN-HYD3010-0007` |
| SSCC / NVE pallet | `]C100340123450000000017` |
| Bin | `01-B-02-03` |
| Warehouse | `02` |
| Serial label | `SN-ELE4005-0012` |

The parser accepts AIM identifiers (`]C1`, `]d2`, `]Q3`, `]e0`), bracketed AIs, raw GS separators,
and the prefix, suffix and FNC1 replacement configured in Settings.

## Architecture

```
lib/
  app/            app.dart, router.dart (GoRouter + auth guard), modules.dart, theme/ (tokens, palette, theme)
  core/
    constants/    app metadata
    mock_data/    seed_data.dart, mock_store.dart (shared demo DB), demo_barcodes.dart
    scanner/      barcode_parser.dart (GS1), scanner_service.dart (abstraction), scan_feedback.dart
    utilities/    formatters, localized labels, message mapping, context extensions
    widgets/      design-system components (scan panel, location locks, quantity keypad,
                  line tiles, review/success pages, skeletons, badges…)
  features/       one folder per module: application/ (Riverpod controllers) + presentation/ (pages)
  shared/
    models/       widget-free domain models mirroring SAP B1 objects (OPDN, OIGN, OIGE, ODLN, OWTR, OWTQ, OINC, OPKL)
    repositories/ repository interfaces, mock/ implementations, providers.dart (injection point)
    state/        app-wide state: settings, session, data revision, cached master data
    transaction/  scan-driven engine shared by Goods Receipt, Goods Issue, Stock Transfer and Transfer Request
    validation/   pure validation rules returning issue codes (localized in the UI)
  l10n/           app_en.arb (template), app_de.arb, app_hu.arb
```

- **UI → controller → repository interface.** Widgets never touch mock data directly.
  Controllers hold workflow state and business rules. Repositories return `Future`s with a small
  simulated latency, so loading skeletons and busy states behave like they will with a real API.
- **One shared demo dataset.** `MockStore` is seeded deterministically: 90+ items, 4 warehouses
  with bins, batches, serials, pallets, purchase orders, pick lists, transfer requests and counts.
  Postings mutate it, so a goods receipt shows up immediately in Stock Information and on the
  dashboard.
- **Validation is separate from the UI.** `shared/validation/validators.dart` returns
  `ValidationIssue` codes. Scan handlers return `ScanNotice` codes. `core/utilities/message_text.dart`
  maps both to localized text.

## Connecting the real CIT_EWS service later

1. Implement the interfaces in `shared/repositories/` (for example `EwsPurchaseOrderRepository implements PurchaseOrderRepository`).
2. Return them from `shared/repositories/providers.dart`, or override the providers in `ProviderScope`.
3. Remove `mockStoreProvider` and `core/mock_data/` once nothing references them.

| Interface | Endpoints (MWM_API_Requirements.pdf) |
|---|---|
| `AuthRepository` | `POST /api/auth/login`, `/logout` |
| `InventoryRepository` | `/api/warehouses`, `/api/products`, `/api/products/search`, `/api/products/{barcode}/stock`, `/api/warehouse/stock`, `/api/barcodes/{barcode}`, `/api/warehouse/stock-summary` |
| `PurchaseOrderRepository` | `/api/purchase-orders`, `POST /api/purchase-orders/{id}/goods-receipt` |
| `PickListRepository` | `/api/picklists`, `POST /api/picklists/{id}/confirm` |
| `DeliveryRepository` | `/api/delivery-notes/ready`, `POST /api/delivery-notes/{id}/confirm` |
| `TransferRequestRepository` | `/api/transfer-requests`, `POST /api/transfer-requests`, `/api/transfer-picklists/...` |
| `CountingRepository` | `/api/stock-takes`, `.../items/{id}/count`, `.../complete` |
| `TransactionRepository` | goods receipt (OIGN), goods issue (OIGE), `POST /api/warehouse/transfer` |
| `ConnectionRepository` | service health check (not yet in the API list) |

Confirm requests already carry line quantities, batches and serials, which resolves the
"quantities are not sent on confirm" gap listed in section 4 of the API document.

**Scanner hardware:** implement `ScannerService` (for example a Honeywell or Zebra DataWedge
broadcast receiver over a platform channel) and override `scannerServiceProvider`. Keyboard-wedge
input already works through the focused scan field. Honeywell and Zebra integrations are
**not implemented or tested**; Settings marks them as *Planned*.

## Notes

- Models are hand-written immutable classes. Freezed and json_serializable were not added because
  there is no JSON I/O in this phase. Add `fromJson`/`toJson` together with the real repositories.
- Fonts (Inter, OFL) are bundled in `assets/fonts`, so the app never downloads anything at runtime.
- The older markdown files in the repository root (`ARCHITECTURE.md`, `PHASE_3_COMPLETE.md`, …)
  describe the previous Provider-based prototype. That prototype was replaced and is still
  available in git history (commit `94518d2`).
