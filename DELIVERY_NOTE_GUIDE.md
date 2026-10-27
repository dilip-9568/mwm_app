# Delivery Note From Picklist - Complete Guide

## Overview

**Delivery Note From Picklist** is the final step in the picking workflow. It converts a completed picklist into an official delivery document.

### Flow Relationship

```
Purchase Order
    ↓
Goods Receipt From Order (Stock increases)
    ↓
Customer Order created
    ↓
Picklist (what to pick)
    ↓
Picking (pick the items)
    ↓
✅ Delivery Note From Picklist (create delivery doc)
    ↓
Delivery to customer (stock leaves warehouse)
```

---

## What It Does

**Delivery Note From Picklist:**
- Takes data from a completed/eligible picklist
- Reviews the picked quantities
- Confirms delivery details
- Creates official delivery document for SAP
- Records what was actually delivered to customer

### Example

**Picklist PL-1001 (after picking complete):**
```
Product A: Picked 10 pcs (from Bin A01)
Product B: Picked 5 pcs (from Bin B02)
```

**Delivery Note created from PL-1001:**
```
DN-2026-002
├─ Picklist: PL-1001
├─ Order: CO-5001
├─ Items:
│  ├─ Product A: 10 pcs
│  └─ Product B: 5 pcs
└─ Status: Ready for delivery
```

---

## Workflow Steps

### Step 1: View Eligible Picklists

**List Page** shows picklists eligible for delivery:
- Must be completed/ready from picking
- Shows picklist number
- Shows customer order reference
- Shows item count
- Status indicates "Ready"

```
DN-2026-001
├─ Picklist: PL-1002
├─ Order: CO-5002
└─ Items: 1

DN-2026-002
├─ Picklist: PL-1001
├─ Order: CO-5001
└─ Items: 2
```

### Step 2: Select Delivery Note

Tap on a delivery note to start review:
- Loads all picked items from picklist
- Shows item count
- Displays delivery note reference
- Shows progress (0-100%)

### Step 3: Review Each Item

For each item in the delivery:

1. **View Item Details:**
   - Product name and barcode
   - Quantity that was picked
   - Bin location it came from
   - Unit of measure

2. **Verify Quantity:**
   - Blue info box shows: "Quantity to deliver: X unit"
   - One step per item: "Confirm Quantity for Delivery"
   - Tap **[Confirm Quantity for Delivery]** button
   - Step turns green with checkmark ✅

### Step 4: Navigate Items

- **[Previous Item]** - Go back (disabled on first item)
- **[Next Item]** - Go forward to next item (only enabled when current item verified)
- Progress bar updates as you move through items

### Step 5: Complete Delivery Note

When on the **last item** and it's verified:
- **[Create Delivery Note]** button appears (green)
- Tap to confirm all items reviewed
- Success message: "Delivery note created successfully!"
- Returns to list

---

## Demo Data Ready

### Demo Delivery Notes

**Delivery Note 1: DN-2026-001**
- Picklist: PL-1002
- Customer Order: CO-5002
- Status: Ready
- Items: 1
  - Product C - Packaging
  - Picked: 20 box
  - From: Bin C03

**Delivery Note 2: DN-2026-002**
- Picklist: PL-1001
- Customer Order: CO-5001
- Status: Ready
- Items: 2
  - Product A - Electronics
    - Picked: 10 pcs
    - From: Bin A01
  - Product B - Components
    - Picked: 5 pcs
    - From: Bin B02

---

## How to Test

### Quick Test (3-5 minutes)

1. **Login:** warehouse1 / password123

2. **Navigate:** Home → [Delivery Note From Picklist]

3. **View List:** See 2 demo delivery notes
   - DN-2026-001 (1 item)
   - DN-2026-002 (2 items)

4. **Select:** Tap "DN-2026-002"
   - Shows: Picklist PL-1001, Order CO-5001
   - Progress: 0%
   - Item 1 of 2: Product A - Electronics

5. **Verify Item 1:**
   - Read: "Quantity to deliver: 10 pcs"
   - Tap: **[Confirm Quantity for Delivery]**
   - Button turns green ✅
   - Progress: 50%

6. **Move to Item 2:**
   - Tap: **[Next Item]**
   - Now shows: Product B - Components

7. **Verify Item 2:**
   - Read: "Quantity to deliver: 5 pcs"
   - Tap: **[Confirm Quantity for Delivery]**
   - Button turns green ✅
   - Progress: 100%

8. **Create Delivery Note:**
   - Tap: **[Create Delivery Note]** (green button)
   - Success message appears
   - Returns to list

---

## Key Differences from Other Workflows

### vs. Picking

| Aspect | Picking | Delivery Note |
|--------|---------|---------------|
| Input | Scan + enter qty | Review only (no scan) |
| Qty Validation | Must exactly match | Confirms picked qty |
| Purpose | Reduce stock | Create delivery doc |
| Steps | 3 steps | 1 review step per item |

### vs. Goods Receipt

| Aspect | Goods Receipt | Delivery Note |
|--------|---|---|
| Stock Movement | INCREASE | No change (already decreased in picking) |
| Quantity Entry | Manual input | Pre-filled from picklist |
| Batch Numbers | Optional field | Not used |
| Bin Selection | Select new bin | Shows source bin (read-only) |

---

## State Management

### Provider Details

**DeliveryNoteProvider:**
```dart
- loadDeliveryNotes()      // Fetch from service
- selectDeliveryNote()     // Begin review
- confirmItemReview()      // Mark item reviewed
- nextItem()               // Go to next item
- previousItem()           // Go to previous
- confirmDeliveryNote()    // Complete workflow

Properties:
- currentItem              // Item being reviewed
- progressPercent          // 0-100%
- isCurrentItemReviewed    // Is step complete?
```

### Data Flow

```
MockDeliveryNoteService (2 demo delivery notes)
    ↓
DeliveryNoteProvider (manages review state)
    ↓
delivery_note_detail_page.dart (review UI)
    ↓
✅ Confirmation
```

---

## UI Components

### List Page
- Shows available delivery notes
- Status chips (blue "Ready")
- Item count
- Tap to select

### Detail Page
- **Header Card:** Delivery note #, picklist, order ref, progress bar
- **Item Info Card:** Product name, barcode, picked qty, bin location
- **Review Card:** Step container with confirmation button
- **Navigation:** Previous/Next buttons
- **Completion:** "Create Delivery Note" button (last item only)

### Visual Feedback

✅ Green checkmark = Item reviewed
🟦 Blue info box = Quantity to deliver
📊 Progress bar = 0% → 100%

---

## Integration with Real SAP

### Current (Mock)
```dart
MockDeliveryNoteService
  → Returns 2 demo delivery notes
  → confirmDeliveryNote() returns success
```

### Future (Real SAP)
```dart
DeliveryNoteService
  → Fetch from: GET /api/delivery-notes/ready
  → Confirm with: POST /api/delivery-notes/{id}/confirm
  → Send to SAP Delivery document
```

**UI Changes Needed:** NONE
- Same providers
- Same pages
- Same workflows
- Only service implementation changes

---

## Complete Workflow: From Order to Delivery

```
CUSTOMER PLACES ORDER (CO-5001)
    ↓
SYSTEM CREATES PICKLIST (PL-1001)
    ├─ Product A: Pick 10 pcs from Bin A01
    └─ Product B: Pick 5 pcs from Bin B02
    ↓
WAREHOUSE WORKER [Starts Picking]
    ├─ Goes to Bin A01
    ├─ Scans Product A barcode: 1111111111111
    ├─ Enters: 10 pcs → Confirmed
    ├─ Goes to Bin B02
    ├─ Scans Product B barcode: 2222222222222
    ├─ Enters: 5 pcs → Confirmed
    └─ [Complete Picklist] ✅
    ↓
PICKING COMPLETE - Stock decreased
    ├─ Product A: Now in picking area (-10 pcs)
    └─ Product B: Now in picking area (-5 pcs)
    ↓
SYSTEM CREATES DELIVERY NOTE (DN-2026-002)
    ├─ From: PL-1001
    ├─ Contains: Product A (10) + Product B (5)
    └─ Status: Ready for delivery
    ↓
WAREHOUSE WORKER [Starts Delivery Note]
    ├─ Selects: DN-2026-002
    ├─ Reviews Item 1: Product A, 10 pcs → [Confirm] ✅
    ├─ Reviews Item 2: Product B, 5 pcs → [Confirm] ✅
    └─ [Create Delivery Note] ✅
    ↓
DELIVERY NOTE CREATED
    └─ Ready to post to SAP
    ↓
SHIPMENT TO CUSTOMER
```

---

## Troubleshooting

### Problem: Delivery note list is empty
**Solution:**
- Make sure there are completed picklists
- Demo data has 2 delivery notes ready
- Tap refresh button

### Problem: "Next Item" button disabled
**Solution:**
- Make sure current item review is complete
- Tap [Confirm Quantity for Delivery] button
- Button should turn green
- Then "Next Item" enables

### Problem: "Create Delivery Note" button not appearing
**Solution:**
- Make sure you're on the LAST item
- Make sure last item is verified (green)
- Button should appear in green at bottom right

---

## Demo Barcodes (Reference)

These are read-only in Delivery Note (not scanned):
```
Product A: 1111111111111
Product B: 2222222222222
Product C: 3333333333333
```

---

## Architecture Pattern

**Same as other workflows:**

```
lib/features/delivery_note/
├── data/
│   ├── models/
│   │   └── delivery_note_model.dart
│   └── services/
│       └── mock_delivery_note_service.dart
└── presentation/
    ├── providers/
    │   └── delivery_note_provider.dart
    └── pages/
        ├── delivery_note_list_page.dart
        └── delivery_note_detail_page.dart
```

Easy to replace mock service with real API when ready.

---

## Quick Reference

**Flow:** List → [Select] → Detail → [Confirm Each Item] → [Create Note]

**Items:** Review picked quantities (no scanning, no input)

**Progress:** 0% (first item) → 50% (middle) → 100% (last item, then confirm)

**Status:** "Ready" (blue chip)

**Next Feature:** Can be used to create Shipment or Invoice in SAP

---

**Delivery Note workflow complete and ready to test! 🚀**
