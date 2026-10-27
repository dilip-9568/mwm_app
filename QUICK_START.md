# MWM App - Quick Start (2 Minutes)

## Login
```
User: warehouse1
Pass: password123
```

---

## Three Workflows Ready to Test

### 1. GOODS RECEIPT
**[Home] → [Goods Receipt] → Select DOC-2026-001**

4-step workflow per item:
1. Scan: `1111111111111` (or `2222222222222` for item 2)
2. Qty: `100` (or `50` for item 2)
3. Batch: optional
4. Bin: select any (A01-D02)

→ Tap "Confirm Receipt" when done

---

### 2. GOODS RECEIPT FROM ORDER  
**[Home] → [GR from Order] → Select PO-1001**

Same 4-step workflow, but from Purchase Order:
1. Scan: `1111111111111` → `2222222222222`
2. Qty: `100` → `50`
3. Batch: optional
4. Bin: select any

→ Tap "Confirm Receipt" when done

---

### 3. PICKING
**[Home] → [Picking] → Select PL-1001**

Only 3 steps per item:
1. Go to Bin: A01 (shown, not input)
2. Scan: `1111111111111` → `2222222222222`
3. Qty: `10` → `5` (must match exactly)

→ Tap "Complete Picklist" when done

---

## Demo Barcodes
```
Product A: 1111111111111
Product B: 2222222222222
Product C: 3333333333333
```

---

## Demo Quantities
| Workflow | Item | Qty |
|----------|------|-----|
| Goods Receipt 1 | 1 | 100 |
| Goods Receipt 1 | 2 | 50 |
| Picking | 1 | 10 |
| Picking | 2 | 5 |

---

## How to Scan

**Option 1: Type** (slow)
- Tap field, type barcode slowly

**Option 2: Paste** (fastest) ⭐
- Copy barcode above
- Tap field
- Paste: Ctrl+V (or Cmd+V on Mac)
- Auto-validates

**Option 3: Device** (future)
- When integrated with Honeywell device
- Just press hardware scan button

---

## Navigation Buttons

✅ After each item: **[Next Item]** (or back with **[Previous]**)
✅ Last item: **[Confirm Receipt]** or **[Complete Picklist]**

---

## Status Indicators

🟢 **Green** = Step complete
🟠 **Orange** = Item pending
🟢 **Green** = Receipt/picklist done
📊 **Progress bar** = 0% → 100%

---

## What's Happening Behind the Scenes

1. **Mock Service** provides demo data
2. **Provider** manages state (which item, what data)
3. **UI Pages** show workflow steps
4. **Barcode Validation** checks against item
5. **Quantity Tracking** compares with expected/required

When ready to connect SAP:
- Replace mock service with real API
- Keep everything else the same (providers, pages, UI)
- Same workflows, real data

---

## All Three Workflows Work The Same Way

```
List Page (select item)
    ↓
Detail Page (work 3-4 steps)
    ↓
Next Item / Previous Item (navigate)
    ↓
Confirm / Complete (finish)
    ↓
Success! (return to list)
```

---

**Need more details?** See `TESTING_GUIDE.md` for full step-by-step instructions.
