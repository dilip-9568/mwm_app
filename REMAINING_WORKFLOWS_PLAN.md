# Remaining Workflows - Architecture & Implementation Plan

## Overview

5 workflows are complete and active. 7 more can be built using the established architecture.

---

## WORKFLOW #6: STOCK TRANSFER REQUEST

### Purpose
Create a **request** for stock to be moved (not the actual movement). Request stays pending until approved.

### Key Difference from Stock Transfer
| Aspect | Stock Transfer | Transfer Request |
|--------|---|---|
| Execution | Immediate | Pending until approved |
| Stock Change | Happens now | Doesn't happen yet |
| Demo Behavior | Stock moves instantly | Request waits for approval |
| Purpose | Actual warehouse move | Request for move |

### Architecture Needed

**File Structure:**
```
lib/features/stock_transfer_request/
├── data/
│   ├── models/
│   │   └── stock_transfer_request_model.dart ✓ CREATED
│   └── services/
│       └── mock_stock_transfer_request_service.dart (needed)
├── presentation/
│   ├── providers/
│   │   └── stock_transfer_request_provider.dart (needed)
│   └── pages/
│       ├── stock_transfer_request_list_page.dart (needed)
│       └── stock_transfer_request_detail_page.dart (needed)
```

### Files to Create (4)

**1. Service** (mock_stock_transfer_request_service.dart)
```dart
- getPendingRequests() → Return 3-4 demo pending requests
- getRequestById(String) → Get single request
- createTransferRequest(product, qty, fromBin, toBin) → Create new request
- approveRequest(requestId) → Change status to Approved
- rejectRequest(requestId) → Change status to Rejected
```

**2. Provider** (stock_transfer_request_provider.dart)
```dart
- Step 1: selectProduct()
- Step 2: setQuantity()
- Step 3: selectSourceBin()
- Step 4: selectDestinationBin()
- Step 5: review()
- submitRequest() → Create pending request
- loadRequests()
- approveRequest() / rejectRequest()
```

**3. List Page** (stock_transfer_request_list_page.dart)
```
- Show pending requests (blue)
- Show approved requests (yellow)
- Show rejected requests (red)
- Show completed requests (green)
- Ability to approve/reject from list
- Ability to create new request
```

**4. Detail Page** (stock_transfer_request_detail_page.dart)
```
- 5-step form (same as Stock Transfer)
- Step 1: Select product
- Step 2: Enter quantity
- Step 3: Select source bin
- Step 4: Select destination bin
- Step 5: Review & submit
- Success: "Request submitted" (doesn't move stock)
```

### Demo Data

```
STR-001: Product A, 20 pcs, A01→B05, Status: Pending
STR-002: Product B, 15 pcs, B01→C01, Status: Approved
STR-003: Product C, 50 box, C02→D01, Status: Pending
STR-004: Product A, 30 pcs, A02→B02, Status: Rejected
```

### Validation

- Same as Stock Transfer, but **doesn't check available stock** (just requests)
- Can request to transfer more than available
- Quantity just recorded as requested

### Key Behavior

✅ Request created as "Pending"
✅ Stock does NOT move
✅ User can create multiple requests
✅ Supervisor can approve/reject later
✅ On approve, real Stock Transfer can happen

---

## WORKFLOW #7: STOCK TRANSFER FROM PICKLIST

### Purpose
Use a **pre-created transfer picklist** to move stock instead of manually entering details.

### Key Difference from Stock Transfer
| Aspect | Stock Transfer | Transfer From Picklist |
|--------|---|---|
| Source | Manual selection | Pre-defined in picklist |
| Quantity | Manual entry | Pre-defined in picklist |
| Destination | Manual selection | Pre-defined in picklist |
| Purpose | Ad-hoc moves | Planned distribution |

### Real-World Example

**Scenario:** Head office sends daily distribution schedule
```
PICKLIST TP-2026-001 (Daily Distribution)
├─ Product A: 20 pcs, A01 → B05
├─ Product B: 15 pcs, B01 → C01
└─ Product C: 50 box, C02 → D01

Warehouse worker:
- Scans/confirms each step
- Doesn't need to think about where/what/how much
- Just follows the picklist
```

### Architecture Needed

**File Structure:**
```
lib/features/stock_transfer_from_picklist/
├── data/
│   ├── models/
│   │   └── transfer_picklist_model.dart (needed)
│   └── services/
│       └── mock_transfer_picklist_service.dart (needed)
├── presentation/
│   ├── providers/
│   │   └── transfer_picklist_provider.dart (needed)
│   └── pages/
│       ├── transfer_picklist_list_page.dart (needed)
│       └── transfer_picklist_detail_page.dart (needed)
```

### Files to Create (4)

**1. Model** (transfer_picklist_model.dart)
```dart
class TransferPicklistItem {
  final String itemId;
  final String productName;
  final String barcode;
  final int quantity;
  final String unit;
  final String sourceBin;
  final String destinationBin;
  final String status; // Pending, In Progress, Completed
}

class TransferPicklist {
  final String picklistId;
  final String picklistNumber;
  final DateTime createdDate;
  final List<TransferPicklistItem> items;
  final String status; // Open, In Progress, Completed
  final double progressPercent;
}
```

**2. Service** (mock_transfer_picklist_service.dart)
```dart
- getActivePicklists() → Return 2-3 demo picklists
- getPicklistById(String) → Get picklist with items
- confirmTransfer(picklistId, itemId, actualQty) → Move stock & update picklist
- completePicklist(picklistId) → Mark all as done
```

**3. Provider** (transfer_picklist_provider.dart)
```dart
- loadPicklists()
- selectPicklist()
- currentItem → Current transfer item from picklist
- nextItem() / previousItem()
- confirmItemTransfer() → Validate & move stock
- completePicklist()
- Properties: sourceBin, destinationBin, requiredQty (pre-filled)
```

**4. Detail Page** (transfer_picklist_detail_page.dart)
```
- Show picklist info (TP-2026-001, status, items)
- Item-by-item processing (similar to Picking):
  1. Show: Source bin (info only)
  2. Show: Destination bin (info only)
  3. Show: Required quantity
  4. Scan/confirm product barcode
  5. Enter actual quantity (can differ from required)
  6. [Confirm Transfer] button
- Progress bar (0% → 100%)
- Previous/Next item navigation
- Success: "Picklist complete!"
```

### Demo Data

```
TP-2026-001: (Open, 0% complete)
├─ Product A: 20 pcs, A01→B05
└─ Product B: 15 pcs, B01→C01

TP-2026-002: (Completed, 100% complete)
└─ Product C: 50 box, C02→D01
```

### Workflow Steps

1. **List Page:** Show available picklists
2. **Select:** Tap picklist to start
3. **Item 1:** Confirm first transfer (scan barcode, enter qty)
4. **Item 2:** Confirm second transfer
5. **More:** Continue for all items
6. **Complete:** Mark picklist done
7. **Result:** Stock actually moved between bins

### Key Behavior

✅ Bins, quantity, product pre-filled (not manual)
✅ Worker can scan to confirm
✅ Worker can enter actual vs. required qty
✅ Stock ACTUALLY moves (like Stock Transfer)
✅ Picklist marked complete when all items done

---

## REMAINING WORKFLOWS (Brief Overview)

### WORKFLOW #8: STOCK TAKE (Physical Inventory Count)
- Select bin
- Scan each product barcode
- Enter physical count
- Compare with system qty
- Record variance
- Demo: Show 3-4 bins with discrepancies

### WORKFLOW #9: BARCODE INFO (Product Lookup)
- Scan/enter barcode
- Show: Product name, description, unit price, reorder level
- Show: Current stock across all bins
- Show: Last received date, supplier

### WORKFLOW #10: STOCK DATA (Inventory Dashboard)
- Show total stock per product
- Show stock distribution across bins
- Show low-stock items
- Show items near expiry (if tracked)
- Search/filter by product

### WORKFLOW #11: SETTINGS (User Preferences)
- Display name
- Warehouse location selection
- Theme (light/dark)
- Notification preferences
- Logout

### WORKFLOW #12: OTHERS (Custom/Future)
- Can be added as needed

---

## Implementation Roadmap

### Phase 4 (Next 20-30 hours)

**Workflows 6-7 (Stock Transfer Request & From Picklist):**
- Estimated: 8-10 hours
- Files: 8 total (4 each)
- Pattern: Established (can replicate)
- Complexity: Medium-High

**Workflows 8-10 (Stock Take, Barcode Info, Stock Data):**
- Estimated: 10-12 hours
- Pattern: Established
- Complexity: Low-Medium

**Workflow 11 (Settings):**
- Estimated: 2-3 hours
- Pattern: Simple CRUD
- Complexity: Low

### Phase 5 (When Ready)

**SAP Integration:**
- Replace all Mock services with real APIs
- No UI changes needed
- Same workflows, real data

**Honeywell Hardware:**
- Real scanner integration
- Replace simulated scanner

---

## Key Architecture Points

### Why Workflows 6-7 Are Important

**Stock Transfer Request:**
- Separates request from execution
- Allows approval workflow
- Real warehouse process

**Stock Transfer From Picklist:**
- Automation (no manual entry)
- Faster workflow
- Reduces errors (pre-filled data)

### How They Work Together

```
REQUEST WORKFLOW:
Worker creates → Request is Pending → Supervisor approves → Can execute transfer

PICKLIST WORKFLOW:
System creates → Worker confirms items → Stock moves automatically → Done
```

### Stock Movement

```
Stock Transfer: A01 (50) → B05 (0) = Immediate
Transfer Request: Create request, stock stays at A01 (50)
Transfer Picklist: A01 (50) → B05 (0) = Confirmed per item
```

---

## Testing Strategy

### Stock Transfer Request Test (5 min)
1. Create new request
2. Select Product A, 20 pcs
3. From A01 → To B05
4. Review & submit
5. See "Request created - Status: Pending"
6. Verify stock didn't move

### Stock Transfer From Picklist Test (5 min)
1. Open TP-2026-001
2. Item 1: Confirm Product A transfer
3. Item 2: Confirm Product B transfer
4. See "Picklist complete!"
5. Verify stock actually moved

---

## Summary

| Workflow | Status | Files | Complexity | Purpose |
|----------|---|---|---|---|
| #1 Goods Receipt | ✅ Active | 5 | Medium | Receive generic stock |
| #2 GR from Order | ✅ Active | 5 | Medium | Receive ordered stock |
| #3 Picking | ✅ Active | 5 | Medium | Pick for customer |
| #4 Delivery Note | ✅ Active | 5 | Low | Create delivery doc |
| #5 Stock Transfer | ✅ Active | 5 | High | Move stock now |
| #6 Transfer Request | ⏳ Planned | 4 | Medium | Request move (pending) |
| #7 Transfer Picklist | ⏳ Planned | 4 | High | Move from plan |
| #8 Stock Take | ⏳ Planned | 5 | Medium | Count inventory |
| #9 Barcode Info | ⏳ Planned | 3 | Low | Product lookup |
| #10 Stock Data | ⏳ Planned | 3 | Low | Inventory view |
| #11 Settings | ⏳ Planned | 2 | Low | User preferences |
| #12+ Others | ⏳ Planned | ? | ? | Custom workflows |

---

**Ready to build workflows 6-7 when you want to continue! 🚀**
