# Scanner Integration Guide

## Current Implementation (Simulated)

### How Barcode Scanning Works Now

The app simulates a Honeywell warehouse scanner using a **TextInput field** that:
- Accepts manual typing
- Accepts copy-paste (fastest)
- Validates barcodes in real-time
- Provides visual feedback (✅ or ❌)
- Auto-clears on success

### Demo Barcodes

```
COPY-PASTE THESE FOR QUICK TESTING:

Product A:  1111111111111
Product B:  2222222222222  
Product C:  3333333333333
```

---

## Three Ways to Scan (Demo)

### Method 1: Manual Type (Slow)
```
1. Tap barcode text field
2. Type: 1111111111111
3. Wait for validation trigger
4. See checkmark ✅
5. Field auto-clears
```

**Speed:** ~5 seconds per barcode
**Best for:** Testing on desktop/PC

---

### Method 2: Copy-Paste (Fast) ⭐ RECOMMENDED
```
1. Copy target barcode: 1111111111111
2. Tap barcode field
3. Paste: Ctrl+V (Windows) or Cmd+V (Mac)
4. Validation instant
5. Field auto-clears
```

**Speed:** ~1 second per barcode
**Best for:** Quick testing, all devices

**Copy-Paste Steps:**
```
a) Tap [Previous] section to select barcode text
b) Ctrl+C to copy
c) Tap input field
d) Ctrl+V to paste
e) Validation happens automatically
```

---

### Method 3: Simulated Hardware Button (Not Yet Implemented)
```
// This is what we'd add for physical scanner:
void _simulateScan() {
  _controller.text = '1111111111111';
  _validateBarcode();
}

// Future: Replace with real Honeywell SDK
```

---

## Validation Behavior

### ✅ CORRECT BARCODE

**Goods Receipt Workflow:**
```
Text Field: [1111111111111]
Icon: ✅ (Green checkmark)
Message: "Barcode matched!"
Action: Auto-clear field, stay in step 1
```

**Picking Workflow:**
```
Text Field: [1111111111111]
Icon: ✅ (Green checkmark)
Message: "Product matched!"
Action: Auto-clear field, ready for next item
```

---

### ❌ WRONG BARCODE

**Goods Receipt Workflow:**
```
Text Field: [2222222222222]  ← Wrong (should be 1111...)
Icon: ❌ (Red X)
Message: "Barcode does not match this item"
Action: Field stays, user can clear and try again
```

**Picking Workflow:**
```
Text Field: [1111111111111]  ← Wrong product scanned
Icon: ❌ (Red X)
Message: "Wrong product - rescan correct item"
Action: Field stays, user can clear and try again
```

---

## Scanner Field Details

### Text Input Properties

**Goods Receipt / GR from Order:**
```dart
TextField(
  decoration: InputDecoration(
    labelText: 'Scan or enter barcode',
    border: OutlineInputBorder(),
    suffixIcon: _feedback != null
        ? Icon(
            _feedback == 'Valid' 
              ? Icons.check_circle 
              : Icons.error,
            color: _feedback == 'Valid' 
              ? Colors.green 
              : Colors.red,
          )
        : null,
  ),
)
```

**Picking:**
```dart
TextField(
  decoration: InputDecoration(
    labelText: 'Scan product barcode',
    border: OutlineInputBorder(),
    suffixIcon: _feedback != null
        ? Icon(...)
        : null,
  ),
)
```

---

### Real-Time Validation

**Current Logic:**
```dart
onChanged: (value) {
  if (value.isNotEmpty && value == widget.item.barcode) {
    // ✅ MATCH - show success
    setState(() { _feedback = 'Valid'; });
    widget.provider.recordScannedBarcode(value);
    _controller.clear();  // Auto-clear
    
  } else if (value.isNotEmpty && 
             value.length == widget.item.barcode.length) {
    // ❌ ERROR - full length but wrong
    setState(() { _feedback = 'Invalid'; });
  }
  // ⏳ PENDING - wait for full length
}
```

**Validation Triggers:**
- Exact match with item barcode
- Shows ✅ immediately
- Field clears after success
- Ready for next item

---

## Future: Real Honeywell Integration

### Option 1: Android Intent (Recommended)

**How it works:**
```
Honeywell Device
    → Presses scan button
    → Sends barcode via Android Intent
    → Flutter app receives in channel
    → Validation happens
    → Same workflow continues
```

**Implementation:**
```dart
// In native Android code:
// Send barcode when hardware button pressed
eventChannel.send('1111111111111');

// In Flutter:
MethodChannel _channel = MethodChannel('com.mwm/scanner');

@override
void initState() {
  super.initState();
  _channel.setMethodCallHandler((call) {
    if (call.method == 'barcode_received') {
      String barcode = call.arguments;
      _controller.text = barcode;
      _validateBarcode();
    }
    return null;
  });
}
```

---

### Option 2: Honeywell SDK

**How it works:**
```
Honeywell SDK
    ↓
Listener detects scan button press
    ↓
Triggers callback with barcode
    ↓
Flutter receives and processes
    ↓
Same validation as now
```

**Implementation:**
```dart
// Pseudo-code for Honeywell SDK
class ScannerService {
  late HoneyWellScanner _scanner;
  
  void _setupScanner() {
    _scanner.onBarcodeScanned.listen((barcode) {
      _controller.text = barcode;
      _validateBarcode();
    });
  }
}
```

---

## Barcode Format Reference

### Current Demo Barcodes (EAN-13 Format)

```
1111111111111  ← 13 digits (simulated EAN-13)
2222222222222  ← 13 digits
3333333333333  ← 13 digits
```

### Real Barcode Formats (When Using Real Scanner)

**EAN-13 (Most Common in Warehouses):**
```
Format: 13 digits
Example: 5901234123457
Symbol: ║ ║║ ║ ║║║ ║║ ║║║
```

**Code 128 (Logistics):**
```
Format: Variable length
Example: CODE128ABC123XYZ
```

**QR Code:**
```
Format: Can be any data
Example: {JSON or custom data}
```

**UPC-A:**
```
Format: 12 digits
Example: 123456789012
```

---

## Barcode Validation in Each Workflow

### Goods Receipt: Barcode → Item Barcode

```
Step 1: Scan Barcode

Scanned: 1111111111111
Expected: 1111111111111 (from item)

✅ MATCH → "Barcode matched!"
❌ NO MATCH → "Barcode does not match this item"
```

---

### Goods Receipt From Order: Barcode → PO Item Barcode

```
Step 1: Scan Barcode

Scanned: 1111111111111
Expected: 1111111111111 (from PO item)

✅ MATCH → "Barcode matched!"
❌ NO MATCH → "Barcode does not match this item"
```

---

### Picking: Barcode → Picklist Item Barcode

```
Step 2: Scan Product Barcode

Scanned: 1111111111111
Expected: 1111111111111 (from picklist item)

✅ MATCH → "Product matched!"
❌ NO MATCH → "Wrong product - rescan correct item"
```

---

## Testing Barcode Functionality

### Quick Test (30 seconds)

```
1. Launch app, login
2. Go to Goods Receipt
3. Select DOC-2026-001
4. Copy: 1111111111111
5. Tap barcode field
6. Paste: Ctrl+V
7. See ✅ "Barcode matched!"
8. Done ✅
```

### Full Test (2 minutes)

```
1. Test all 3 workflows
2. Test both barcodes in each
3. Try wrong barcode (should show ❌)
4. Try correct after wrong
5. Navigate items and rescan
```

### Error Test (1 minute)

```
1. Enter wrong barcode: 9999999999999
2. See red ❌ icon and error message
3. Clear field and try correct: 1111111111111
4. See green ✅ and success
```

---

## Performance Notes

### Current (Demo)
- Validation: Instant (local comparison)
- Field clear: Immediate
- No network delay
- No backend validation

### Future (With SAP)
- Validation: ~500ms (SAP check)
- Barcode lookup: May check SAP inventory
- SKU validation: Against SAP master data
- Serial number: If tracked in SAP

---

## Troubleshooting Barcode Issues

### Problem: Field not accepting input
**Solution:**
- Tap field to focus (ensure cursor visible)
- Make sure device keyboard is showing
- Try copy-paste instead of typing

### Problem: Validation not triggering
**Solution:**
- Make sure barcode length matches (13 digits)
- Check for spaces or special characters
- Try exact barcode: `1111111111111`

### Problem: Wrong barcode shows no error
**Solution:**
- Wait for full barcode entry (all digits)
- Try entering exactly 13 characters
- Then validation shows ❌

### Problem: Clearing field manually
**Solution:**
- Backspace to clear
- Or tap field and select all, then delete
- Field only auto-clears on success

---

## Scanner State Management

### In Provider (State Tracking)

```dart
// Track scanned barcodes
Map<String, int> _scannedBarcodes = {};

// Check if barcode scanned for this item
bool isBarcodeScanComplete(String itemId) {
  return _scannedBarcodes.containsKey(itemId);
}

// Record scan
void recordScannedBarcode(String barcode) {
  _scannedBarcodes[currentItem.itemId] = 1;
  notifyListeners();  // Update UI
}
```

### In UI (Show Status)

```dart
// Step 1 header shows checkmark when complete
if (provider.scannedBarcodes.containsKey(item.itemId))
  Icon(Icons.check, color: Colors.white),
```

---

## Next Steps

### To Test Now:
1. Use copy-paste method above
2. Try all 3 workflows
3. Test error cases

### To Integrate Real Hardware:
1. Confirm Honeywell device model
2. Decide: Intent-based or SDK-based
3. Add barcode channel handler
4. Test with physical scanner

### To Connect Real SAP:
1. Replace mock barcode validation
2. Add SAP product lookup
3. Validate SKU against master data
4. Track serial numbers if needed

---

## File References

**Scanner UI Implementation:**
- `lib/features/goods_receipt/presentation/pages/goods_receipt_detail_page.dart` - `_ScanBarcodeStep` class
- `lib/features/picking/presentation/pages/picking_detail_page.dart` - `_ScanBarcodeStep` class

**Validation Logic:**
- Search for `onChanged:` in both files above for real-time validation

**Provider Recording:**
- `lib/features/*/presentation/providers/*_provider.dart` - `recordScannedBarcode()` method

---

**Scanner Status: ✅ Demo Simulation Ready | ⏳ Hardware Integration Pending**
