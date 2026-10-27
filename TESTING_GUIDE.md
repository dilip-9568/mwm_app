# MWM Testing Guide - Three Warehouse Workflows

## Quick Start: How to Test the App

### 1. LOGIN
```
Username: warehouse1
Password: password123
```
(Alternative: warehouse2 / password456)

After login → You see **Warehouse Menu** with 12 operation buttons.

---

## THREE WORKING WORKFLOWS - DETAILED TEST STEPS

### ✅ WORKFLOW #1: GOODS RECEIPT (Generic Receiving)

**What it does:** Receive items from a vendor/supplier and put them into warehouse bins.

**Demo Data Available:**
- Receipt: DOC-2026-001 (2 items)
- Receipt: DOC-2026-002 (1 item - already completed)

#### Step-by-Step Test:

1. **Tap "Goods Receipt" button** on home menu
   - See list of 2 receipts
   - DOC-2026-001 = Orange "Open" chip (ready to receive)
   - DOC-2026-002 = Green "Completed" chip (already done)

2. **Tap "DOC-2026-001"** to start receiving
   - See progress bar at 0%
   - Item 1 of 2: Product A - Electronics
   - Barcode: 1111111111111

3. **Step 1: SCAN PRODUCT BARCODE**
   - Blue text field: "Scan or enter barcode"
   - Type or paste: `1111111111111`
   - ✅ Green checkmark appears = "Barcode matched!"
   - Text field clears automatically

4. **Step 2: ENTER RECEIVED QUANTITY**
   - Field shows "Ordered: 100 pcs"
   - Enter: `100` (matches expected)
   - Green text shows "Difference: 0" ✅
   - **OR** enter `95` → Orange text shows "Difference: -5" (warning)

5. **Step 3: BATCH/LOT NUMBER (Optional)**
   - Can leave blank or enter: `BATCH-2026-09-14`
   - Not required to proceed

6. **Step 4: SELECT WAREHOUSE BIN**
   - Dropdown menu with options: A01, A02, B01, B02, C01, C02, D01, D02
   - Select: `A01`
   - ✅ Step 4 card turns GREEN with checkmark

7. **Item 1 Complete!**
   - Progress bar now at 50%
   - All 4 step cards show green
   - **Tap "Next Item"** button

8. **Item 2 of 2: Product B - Components**
   - Barcode: 2222222222222
   - Ordered: 50 pcs
   - **Repeat steps 1-4** with Item 2
   - Try barcode: `2222222222222`

9. **Item 2 Complete!**
   - Progress bar at 100%
   - **Tap "Confirm Receipt"** button (green at bottom right)

10. **Success!**
    - Green popup: "Order received successfully!"
    - Returns to receipt list
    - DOC-2026-001 now shows completed ✅

---

### ✅ WORKFLOW #2: GOODS RECEIPT FROM ORDER (Purchase Order Based)

**What it does:** Receive items from a purchase order. Similar to Goods Receipt but starts from PO list.

**Demo Data Available:**
- PO-1001: Supplier A (2 items - pending)
- PO-1002: Supplier B (1 item - completed)

#### Step-by-Step Test:

1. **Tap "Goods Receipt From Order"** button on home menu
   - See list of 2 purchase orders
   - PO-1001 = Orange "Open" chip
   - PO-1002 = Green "Completed" chip

2. **Tap "PO-1001"** to start receiving
   - Header shows: "PO-1001" from "Supplier A"
   - Progress bar at 0%
   - Item 1 of 2: Product A - Electronics
   - Barcode: 1111111111111
   - Ordered: 100 pcs

3. **Same 4-Step Workflow as Goods Receipt:**
   - **Step 1:** Scan barcode `1111111111111` ✅
   - **Step 2:** Enter qty `100` (compares with ordered quantity)
   - **Step 3:** Enter batch (optional)
   - **Step 4:** Select bin (e.g., B01)

4. **Move to Item 2:**
   - Progress: 50%
   - Product B - Components
   - Barcode: 2222222222222
   - Ordered: 50 pcs

5. **Complete Item 2:**
   - Scan `2222222222222`
   - Enter qty `50`
   - Select bin (e.g., B02)

6. **Confirm:**
   - Progress: 100%
   - **Tap "Confirm Receipt"**
   - Green success message
   - PO-1001 now marked completed

**Key Difference from Workflow #1:**
- Starts from Purchase Order (supplier/order reference)
- Validates barcodes against PO items
- Compares received vs ordered quantities

---

### ✅ WORKFLOW #3: PICKING (Customer Order Fulfillment)

**What it does:** Pick items from warehouse bins for a customer order. Decreases stock.

**Demo Data Available:**
- PL-1001: Customer Order CO-5001 (2 items - pending)
- PL-1002: Customer Order CO-5002 (1 item - completed)

#### Step-by-Step Test:

1. **Tap "Picking"** button on home menu
   - See list of 2 picklists
   - PL-1001 = Orange "Open" chip (0% complete)
   - PL-1002 = Green chip (100% complete) - CANNOT EDIT

2. **Tap "PL-1001"** to start picking
   - Header: "PL-1001" for "Order: CO-5001"
   - Progress: 0%
   - Item 1 of 2: Product A - Electronics

3. **Step 1: GO TO BIN LOCATION** (Shows where item is stored)
   - Bin: A01 (display only)
   - Message: "Navigate to this location in the warehouse"
   - ✅ Auto-complete (not a step you input)

4. **Step 2: SCAN PRODUCT BARCODE**
   - Text field: "Scan product barcode"
   - Type: `1111111111111`
   - ✅ Green checkmark = "Product matched!"

5. **Step 3: ENTER PICKED QUANTITY**
   - Field: "Picked Quantity"
   - Required: 10 pcs
   - Enter: `10` (exact match required)
   - Green text: "Complete" ✅

6. **Item 1 Complete!**
   - Progress: 50%
   - All 3 steps green
   - **Tap "Next Item"**

7. **Item 2 of 2: Product B - Components**
   - Barcode: 2222222222222
   - Required: 5 pcs
   - Bin: B02
   - **Repeat steps 2-3** with Item 2

8. **Item 2 Complete!**
   - Progress: 100%
   - **Tap "Complete Picklist"** (green button)

9. **Success!**
   - Green popup: "Picklist completed successfully!"
   - Returns to picklist list
   - PL-1001 now shows 100% complete

**Key Differences from Goods Receipt:**
- ✅ Bin location shown at START (navigation hint)
- ❌ NO batch/lot number step
- ✅ Quantity must EXACTLY match required (no flexibility)
- ✅ Only 3 steps (vs 4 in receiving workflows)

---

## SCANNER DETAILS - How It Currently Works

### Simulated Scanner (Development Mode)

**Current Implementation:**
- Uses TextInput field (type or paste barcodes)
- Real-time validation against item barcode
- Simulates Honeywell scanner behavior

**Demo Barcodes for Testing:**
| Product | Barcode |
|---------|---------|
| Product A | 1111111111111 |
| Product B | 2222222222222 |
| Product C | 3333333333333 |

### How to Use Scanner (Simulated)

**Method 1: Type Manually**
```
1. Tap the barcode text field
2. Type the barcode slowly: 1111111111111
3. Wait for validation to trigger
```

**Method 2: Copy-Paste (Fastest)**
```
1. Tap the barcode text field
2. Paste from clipboard: Ctrl+V (Windows) or Cmd+V (Mac)
3. Validation happens automatically
4. Field clears after success
```

**Method 3: Real Hardware (Future)**
```
When integrated with Honeywell device:
1. Tap the barcode field
2. Press physical scan button on device
3. Device sends barcode via Intent (Android)
4. Field auto-populates and validates
5. Automatically moves to next step
```

### Validation Feedback

**✅ CORRECT BARCODE:**
- Green checkmark icon appears
- Text: "Barcode matched!" (Goods Receipt)
- Text: "Product matched!" (Picking)
- Field auto-clears and ready for next item

**❌ WRONG BARCODE:**
- Red error icon appears
- Text: "Barcode does not match this item" (Goods Receipt)
- Text: "Wrong product - rescan correct item" (Picking)
- Field stays, user can try again

**⏳ PARTIAL ENTRY:**
- No feedback until full barcode length entered
- Allows user to type slower

---

## TESTING CHECKLIST

### Basic Flow
- [ ] Login with warehouse1 / password123
- [ ] See home menu with 12 buttons
- [ ] 3 buttons are active (others show "Coming Soon")
- [ ] Click each of 3 active buttons navigates correctly

### Goods Receipt Workflow
- [ ] List shows 2 receipts (Open + Completed)
- [ ] Tap Open receipt enters detail page
- [ ] Step 1: Scan barcode 1111111111111 → checkmark
- [ ] Step 2: Enter qty 100 → green "Difference: 0"
- [ ] Step 3: Optional batch field works
- [ ] Step 4: Dropdown bin selection works
- [ ] All 4 steps show green
- [ ] "Next Item" enabled only when all steps complete
- [ ] Item 2 has different barcode (2222222222222)
- [ ] Progress bar reaches 100%
- [ ] "Confirm Receipt" button at 100%
- [ ] Success message appears
- [ ] Returns to list

### Goods Receipt From Order Workflow
- [ ] Same as Goods Receipt
- [ ] But starts from Purchase Order list
- [ ] Validates against ordered quantities (not generic)

### Picking Workflow
- [ ] List shows 2 picklists
- [ ] Tap Open picklist enters detail page
- [ ] Step 1: Bin location displayed (not input)
- [ ] Step 2: Scan barcode 1111111111111
- [ ] Step 3: Enter qty 10 (must match exactly)
- [ ] Enter qty 9 → orange "Incomplete" warning
- [ ] Enter qty 10 → green "Complete"
- [ ] Only 3 steps (no batch field)
- [ ] "Next Item" enabled when steps complete
- [ ] Item 2 barcode is 2222222222222
- [ ] Progress reaches 100%
- [ ] "Complete Picklist" button appears
- [ ] Success message and return to list

### Navigation & State
- [ ] "Previous Item" button appears (except on first item)
- [ ] Previous button disabled on first item
- [ ] Next button disabled until current item complete
- [ ] Back navigation (device back button) returns to list
- [ ] Progress bar updates accurately

### Error Handling
- [ ] Wrong barcode shows error message
- [ ] Can retry after error
- [ ] Quantity comparison shows difference
- [ ] Empty fields don't break navigation
- [ ] Bin dropdown has all 8 options (A01-D02)

---

## CONNECTING TO REAL SAP (When Ready)

### Current Architecture (Demo)
```
MockGoodsReceiptService (2 demo receipts)
    ↓
GoodsReceiptProvider (ChangeNotifier)
    ↓
goods_receipt_detail_page.dart (UI)
```

### To Connect Real SAP (No UI Changes)
```
RealGoodsReceiptService (SAP API calls)
    ↓
GoodsReceiptProvider (SAME - no changes)
    ↓
goods_receipt_detail_page.dart (SAME - no changes)
```

**File to modify:**
- `lib/features/goods_receipt/data/services/mock_goods_receipt_service.dart`

**Change:**
```dart
// Before:
class MockGoodsReceiptService {
  Future<List<GoodsReceipt>> getReceipts() async {
    return [...]; // Mock data
  }
}

// After:
class GoodsReceiptService {
  Future<List<GoodsReceipt>> getReceipts() async {
    final response = await _apiClient.get('/api/goods-receipt/open');
    return response.map((json) => GoodsReceipt.fromJson(json)).toList();
  }
}
```

**That's it!** All workflows, navigation, UI stay exactly the same.

---

## TROUBLESHOOTING

### App won't start
- Clear build: `flutter clean`
- Get deps: `flutter pub get`
- Run: `flutter run -d emulator-5556`

### Barcode field not accepting input
- Tap the text field first
- Make sure cursor is visible
- Try copy-paste: Ctrl+V
- Clear field with backspace if needed

### "Next Item" button disabled
- Check that Step 1 (barcode) has green checkmark
- Check that Step 2 (quantity) has a value
- Check that Step 4 (bin) has a selection
- All 4 must be green before "Next" enables

### Quantity comparison not showing
- Enter a number in the quantity field
- Comparison appears automatically
- "Difference: 0" = matches expected
- "Difference: -5" = 5 less than expected

### Can't confirm workflow
- Make sure you're on LAST item (Item 2 of 2)
- Make sure all steps are green
- Button should say "Confirm Receipt" or "Complete Picklist"
- If still says "Next Item", move to last item first

### Progress bar not updating
- Progress updates when you move to next item
- Calculated as: (current_item_index / total_items) * 100
- First item = 0%, last item = 50% (or 100% when complete)

---

## DEMO DATA REFERENCE

### Goods Receipt Workflow
| Receipt | Item | Product | Barcode | Qty | Unit |
|---------|------|---------|---------|-----|------|
| DOC-2026-001 | 1 | Product A - Electronics | 1111111111111 | 100 | pcs |
| DOC-2026-001 | 2 | Product B - Components | 2222222222222 | 50 | pcs |
| DOC-2026-002 | 1 | Product C - Packaging | 3333333333333 | 200 | box |

### Goods Receipt From Order
| PO | Item | Product | Barcode | Ordered | Unit |
|----|------|---------|---------|---------|------|
| PO-1001 | 1 | Product A - Electronics | 1111111111111 | 100 | pcs |
| PO-1001 | 2 | Product B - Components | 2222222222222 | 50 | pcs |
| PO-1002 | 1 | Product C - Packaging | 3333333333333 | 200 | box |

### Picking
| Picklist | Item | Product | Barcode | Required | Bin | Unit |
|----------|------|---------|---------|----------|-----|------|
| PL-1001 | 1 | Product A - Electronics | 1111111111111 | 10 | A01 | pcs |
| PL-1001 | 2 | Product B - Components | 2222222222222 | 5 | B02 | pcs |
| PL-1002 | 1 | Product C - Packaging | 3333333333333 | 20 | C03 | box |

---

## NEXT: REAL SCANNER INTEGRATION

When connecting Honeywell device:

1. **Android Intent Approach:**
   - Device sends barcode via Intent
   - Flutter receives in ScannerService
   - Validation same as now (just faster)

2. **SDK Approach:**
   - Use Honeywell Symbol API
   - Integrate with plugin
   - Auto-focus on barcode field
   - Hands-free scanning

3. **API Client Setup:**
   - Real SAP endpoint configuration
   - Authentication token injection
   - Mock service replaced with real API calls
   - Same UI, real data

---

## QUICK REFERENCE: DEMO BARCODES

**Copy-paste these for quick testing:**

```
Product A:  1111111111111
Product B:  2222222222222
Product C:  3333333333333
```

**Quantity Reference:**
- Goods Receipt 1, Item 1: Enter 100
- Goods Receipt 1, Item 2: Enter 50
- Picking, Item 1: Enter 10
- Picking, Item 2: Enter 5

---

**Ready to test? Start with Goods Receipt workflow above! 🚀**
