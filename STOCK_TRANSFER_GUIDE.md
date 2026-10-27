# Stock Transfer - Complete Guide

## Overview

**Stock Transfer** moves existing inventory from one warehouse bin to another bin. It does NOT create or destroy stock—only relocates it.

### Key Difference from Other Workflows

| Workflow | Creates Stock? | Destroys Stock? | Changes Stock Location? |
|----------|---|---|---|
| Goods Receipt | ✅ YES | ❌ NO | ✅ (into bins) |
| Picking | ❌ NO | ✅ YES | ✅ (from bins) |
| Stock Transfer | ❌ NO | ❌ NO | ✅ YES |

---

## What It Does

Takes inventory from one bin location and moves it to another bin location **within the same warehouse**.

### Example

**Before:**
```
Bin A01: Product A = 50 pcs
Bin B05: Product A = 0 pcs
Total: 50 pcs
```

**Worker transfers 20 pcs from A01 to B05:**
```
Action: Move 20 pcs from A01 → B05
```

**After:**
```
Bin A01: Product A = 30 pcs
Bin B05: Product A = 20 pcs
Total: Still 50 pcs ✓
```

---

## Workflow Steps (5 Steps Total)

### Step 1: SELECT SOURCE BIN
- Shows all bins with available stock
- Click to select the bin you're taking stock FROM
- Example: Select "A01" (has 50 pcs)

### Step 2: SELECT PRODUCT
- Shows all products currently in selected source bin
- Click to select which product to transfer
- Example: Select "Product A - Electronics"

### Step 3: ENTER TRANSFER QUANTITY
- Shows maximum available in source bin (50 pcs)
- Enter how many units to move (e.g., 20)
- Shows remaining after transfer (30 pcs)
- **Validation:** Can't transfer more than available

### Step 4: SELECT DESTINATION BIN
- Shows all 8 warehouse bins (A01-D02)
- **Restriction:** Can't transfer to same bin
- Click to select where stock goes TO
- Example: Select "B05"

### Step 5: REVIEW & CONFIRM
- Shows summary of entire transfer
- Confirms source and destination
- Shows quantity being transferred
- Tap **[Confirm Transfer]** to complete

---

## Demo Data

### Current Warehouse Stock Distribution

**Product A (1111111111111):**
```
A01: 50 pcs ← Available to transfer
A02: 30 pcs ← Available to transfer
B01: 0 pcs
B02: 20 pcs ← Available to transfer
C01: 0 pcs
C02: 40 pcs ← Available to transfer
D01: 0 pcs
D02: 0 pcs
Total: 140 pcs
```

**Product B (2222222222222):**
```
A01: 0 pcs
A02: 15 pcs ← Available to transfer
B01: 25 pcs ← Available to transfer
B02: 0 pcs
C01: 35 pcs ← Available to transfer
C02: 0 pcs
D01: 20 pcs ← Available to transfer
D02: 0 pcs
Total: 95 pcs
```

**Product C (3333333333333):**
```
A01-D01: 0 pcs
C02: 100 pcs ← Available to transfer
D02: 0 pcs
Total: 100 pcs
```

---

## How to Test

### Quick Test (5 minutes)

1. **Login:** warehouse1 / password123

2. **Navigate:** Home → [Stock Transfer]

3. **Step 1 - Select Source Bin:**
   - See 6 bins with stock available
   - Click: **A01** (has 50 pcs of Product A + others)
   - Progress: 20%

4. **Step 2 - Select Product:**
   - See products in A01
   - Click: **Product A - Electronics** (50 pcs)
   - Progress: 40%

5. **Step 3 - Enter Quantity:**
   - Max available: **50 pcs**
   - Enter: **20** pcs
   - Shows remaining: **30 pcs**
   - Tap: **[Next]**
   - Progress: 60%

6. **Step 4 - Select Destination Bin:**
   - See 7 available bins (not A01)
   - Click: **B05**
   - Progress: 80%

7. **Step 5 - Review:**
   - Shows summary:
     ```
     Product: Product A - Electronics
     Source Bin: A01
     Available: 50 pcs
     Quantity: 20 pcs
     Destination Bin: B05
     After transfer: 30 will remain in source
     ```
   - Tap: **[Confirm Transfer]**
   - Progress: 100%

8. **Success Screen:**
   - ✅ "Transfer Complete!"
   - Shows: "20 pcs A01 → B05"
   - Tap: **[New Transfer]** to do another

**Total Test Time:** 5 minutes

---

## Advanced Usage

### Transfer Scenarios

**Scenario 1: Consolidate Stock**
```
Move all stock from one bin to another:
- From: A02 (30 pcs Product A)
- To: A01 (consolidate with 50 pcs)
- Result: A01 = 80, A02 = 0
```

**Scenario 2: Prepare for Picking**
```
Move high-demand items to easily accessible bin:
- From: B02 (20 pcs Product A)
- To: A01 (near picking area)
- Result: A01 ready for picking
```

**Scenario 3: Rebalance Inventory**
```
Even out stock across bins:
- From: C02 (40 pcs Product A)
- To: B01 (empty)
- Result: Better distributed for picking
```

---

## Understanding the Demo Data

The demo uses **actual stock tracking**. When you transfer:
1. The source bin quantity **decreases**
2. The destination bin quantity **increases**
3. Total warehouse stock **stays the same**
4. Changes persist for next transfer (realistic!)

### Why This Matters

Unlike other workflows that use demo data:
- **Goods Receipt:** Adds stock (simulated, doesn't persist)
- **Picking:** Removes stock (simulated, doesn't persist)
- **Stock Transfer:** ACTUALLY MOVES stock between bins (persists!)

So if you transfer 20 pcs from A01 to B05:
- Second transfer sees A01 with 30 pcs (not 50)
- B05 now shows 20 pcs
- Realistic warehouse behavior

---

## Validation Rules

The app prevents invalid transfers:

| Rule | What Happens |
|------|---|
| **Transfer more than available** | Error: "Invalid quantity. Available: X" |
| **Transfer to same bin** | Error: "Destination must be different" |
| **No source bin selected** | Next button disabled |
| **No product selected** | Next button disabled |
| **Quantity = 0** | Error shown |
| **Quantity not a number** | Field rejected |

---

## State Management

### Provider Details

**StockTransferProvider:**
```dart
// Navigation
currentStep              // 0-4 (Step 1-5)
stepTitle               // "Select Source Bin", etc.
nextStep()              // Go to next step (validates)
previousStep()          // Go back
canProceedToNextStep    // Can click Next?

// Data Entry
selectSourceBin(bin)    // Step 1
selectProduct(barcode)  // Step 2
setTransferQuantity(qty) // Step 3 (with validation)
selectDestinationBin(bin) // Step 4

// Execution
confirmTransfer()       // Step 5 - Do the transfer
resetTransfer()         // Start over

// Status
selectedSourceBin       // Chosen bin
selectedProductBarcode  // Chosen product
transferQuantity        // Amount to move
selectedDestinationBin  // Target bin
error                   // Error message
isLoading               // Processing?
transferComplete        // Did it succeed?
```

### Data Flow

```
Load Available Stock (all bins with qty > 0)
    ↓
User selects source bin
    ↓
Load products in that bin
    ↓
User selects product
    ↓
User enters quantity (with validation)
    ↓
User selects destination bin
    ↓
Review summary
    ↓
Confirm transfer
    ↓
Update mock warehouse stock
    ↓
Show success screen
```

---

## Architecture Pattern

```
lib/features/stock_transfer/
├── data/
│   ├── models/
│   │   └── stock_transfer_model.dart
│   │       • BinStock (bin + quantity)
│   │       • StockTransferItem (history)
│   │       • WarehouseStock (product across bins)
│   └── services/
│       └── mock_stock_transfer_service.dart
│           • getAvailableStock() - Bins with qty > 0
│           • getProductStock(barcode) - Stock distribution
│           • transferStock() - Move stock between bins
│           • getRecentTransfers() - History
└── presentation/
    ├── providers/
    │   └── stock_transfer_provider.dart
    │       • 5-step workflow state management
    │       • Validation logic
    │       • Transfer execution
    └── pages/
        └── stock_transfer_page.dart
            • All 5 steps in one comprehensive page
            • Grid selection for bins
            • Quantity input with validation
            • Review summary
            • Success confirmation
```

---

## When to Use Stock Transfer

**Use Stock Transfer when:**
- ✅ Moving stock from one bin to another
- ✅ Reorganizing warehouse layout
- ✅ Consolidating low-stock bins
- ✅ Preparing high-demand items for picking
- ✅ Rebalancing inventory distribution

**Don't use Stock Transfer for:**
- ❌ Receiving new stock (use Goods Receipt)
- ❌ Sending stock to customers (use Picking)
- ❌ Creating delivery documents (use Delivery Note)
- ❌ Counting physical inventory (use Stock Take)

---

## Integration with Real SAP

### Current (Mock)
```dart
MockStockTransferService
  → In-memory bin stock tracking
  → transferStock() updates demo data
  → Changes persist within session
```

### Future (Real SAP)
```dart
StockTransferService
  → GET /api/warehouse/stock - Get current stock
  → GET /api/warehouse/stock/{barcode} - Product stock
  → POST /api/warehouse/transfer - Execute transfer
  → Updates SAP inventory in real-time
```

**UI Changes Needed:** NONE
- Same provider logic
- Same page workflow
- Same 5-step process
- Only service implementation changes

---

## Edge Cases Handled

### 1. Bins with 0 Stock
- Not shown in "Select Source" step
- Can't transfer from empty bins
- Only bins with qty > 0 appear

### 2. Transfer Exceeding Available
- Validation prevents over-transfer
- Error message: "Available: X"
- User must enter valid quantity

### 3. Same Source & Destination
- Validation prevents same-bin transfer
- Error: "Destination must be different"
- Must select different bin

### 4. No Stock in Destination
- OK to transfer to empty bins
- Destination can be any bin (except source)
- After transfer, destination will show quantity

### 5. Product Availability
- Only shows products that exist in selected bin
- After changing source bin, product list updates
- If no products in bin, error shown

---

## Demo Barcode Reference

```
Product A: 1111111111111  (140 total pcs)
Product B: 2222222222222  (95 total pcs)
Product C: 3333333333333  (100 total box)
```

---

## Troubleshooting

### Problem: "Next" button disabled at Step 1
**Solution:** Click a bin to select it. Must have qty > 0.

### Problem: "Next" button disabled at Step 2
**Solution:** Click a product. Only products in source bin shown.

### Problem: Error "Invalid quantity"
**Solution:** 
- Enter a number
- Can't exceed available (shown in blue box)
- Must be > 0

### Problem: "Next" button disabled at Step 3
**Solution:** 
- Enter valid quantity
- Can't transfer more than available
- Must be between 1 and max

### Problem: Can't select same bin at Step 4
**Solution:** That's correct! Destination must be different.

### Problem: Transfer failed at confirmation
**Solution:** Stock may have changed (another worker transferred same product).

---

## Performance Characteristics

```
Load Available Stock:  ~1 second (demo delay)
Select Source Bin:     Instant
Select Product:        <100ms (update products list)
Enter Quantity:        Instant (validation)
Select Destination:    Instant
Confirm Transfer:      ~1 second (execute)
```

---

## Success Indicators

After successful transfer, you'll see:
- ✅ Green checkmark icon
- ✅ "Transfer Complete!" message
- ✅ Summary showing: "20 pcs A01 → B05"
- ✅ [New Transfer] button to do another

---

## Complete Workflow Example

```
SCENARIO: Warehouse rebalancing after picking

BEFORE:
  A01: 50 pcs Product A
  B01: 0 pcs
  
NEED: Move 30 pcs from A01 to B01 (consolidation)

STEPS:
  1. Home → [Stock Transfer]
  2. Step 1: Click "A01" (Select source)
  3. Step 2: Click "Product A" (Select product)
  4. Step 3: Enter "30" (Quantity to move)
  5. Step 4: Click "B01" (Select destination)
  6. Step 5: Review shows:
     - A01: 50 → 20 remaining
     - B01: 0 → 30 transferred
  7. [Confirm Transfer] ✅
  
AFTER:
  A01: 20 pcs Product A
  B01: 30 pcs Product A
  Total: Still 50 pcs ✓
  
Result: Inventory rebalanced!
```

---

## Features Implemented

✅ **5-Step Workflow** - Guided process with validation
✅ **Real Stock Tracking** - Changes persist within session
✅ **Bin Selection Grid** - Visual bin picker
✅ **Product Filtering** - Only shows products in source bin
✅ **Quantity Validation** - Can't transfer more than available
✅ **Destination Restriction** - Can't transfer to same bin
✅ **Progress Indicator** - Shows 20% → 40% → 60% → 80% → 100%
✅ **Error Handling** - Clear error messages for invalid inputs
✅ **Success Screen** - Confirmation with summary
✅ **New Transfer** - Quick start next transfer
✅ **Navigation** - Previous/Next buttons throughout

---

## Next Steps

### Immediate:
- Test Stock Transfer workflow (5 min)
- Try different products
- Observe stock persistence

### Short-term:
- Stock Take (physical count)
- Barcode Info (product lookup)
- Stock Data (inventory view)

### When Ready:
- Replace mock service with real SAP API
- Connect to live warehouse database
- Real-time stock updates

---

**Stock Transfer workflow complete and ready to test! 🚀**
