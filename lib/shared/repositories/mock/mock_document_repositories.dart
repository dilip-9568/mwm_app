import '../../../core/mock_data/mock_store.dart';
import '../../../core/utilities/simulated_latency.dart';
import '../../models/documents.dart';
import '../../models/location.dart';
import '../../models/transaction.dart';
import '../document_repositories.dart';

const _postingDelay = 1200;

class MockPurchaseOrderRepository implements PurchaseOrderRepository {
  MockPurchaseOrderRepository(this._s);
  final MockStore _s;

  @override
  Future<List<PurchaseOrder>> openOrders() => simulate(
        () => _s.purchaseOrders.values.where((p) => p.status != PoStatus.received).toList()
          ..sort((a, b) => a.dueDate.compareTo(b.dueDate)),
        ms: 450,
      );

  @override
  Future<PurchaseOrder> order(int docEntry) => simulate(() => _s.purchaseOrders[docEntry]!, ms: 300);

  @override
  Future<PostingResult> postReceipt(int docEntry, LocationRef destination, List<ReceiptLineInput> lines,
          {required String user}) =>
      simulate(() {
        final po = _s.purchaseOrders[docEntry]!;
        final updated = [...po.lines];
        for (final input in lines) {
          final idx = updated.indexWhere((l) => l.lineNum == input.lineNum);
          final line = updated[idx];
          updated[idx] = line.copyWith(receivedQty: line.receivedQty + input.quantity);
          final bin = destination.binCode!;
          if (input.serials.isNotEmpty) {
            for (final serial in input.serials) {
              _s.addStock(line.itemCode, destination.warehouseCode, bin, 1, serial: serial);
            }
          } else {
            _s.addStock(line.itemCode, destination.warehouseCode, bin, input.quantity,
                batch: input.batch, expiry: input.expiry);
          }
        }
        _s.purchaseOrders[docEntry] = po.copyWith(lines: updated);
        return _s.log(SapObject.goodsReceiptPo, _s.nextDocNum(SapObject.goodsReceiptPo),
            [for (final l in lines) l.quantity], po.vendor.name, user);
      }, ms: _postingDelay);
}

class MockPickListRepository implements PickListRepository {
  MockPickListRepository(this._s);
  final MockStore _s;

  @override
  Future<List<PickList>> openPickLists() => simulate(
        () => _s.pickLists.values
            .where((p) => p.status == PickStatus.released || p.status == PickStatus.partiallyPicked)
            .toList()
          ..sort((a, b) {
            final byPriority = a.priority.index.compareTo(b.priority.index);
            return byPriority != 0 ? byPriority : a.absEntry.compareTo(b.absEntry);
          }),
        ms: 420,
      );

  @override
  Future<PickList> pickList(int absEntry) => simulate(() => _s.pickLists[absEntry]!, ms: 280);

  @override
  Future<PostingResult> savePick(int absEntry, List<PickInput> picks, {required String user}) => simulate(() {
        final pl = _s.pickLists[absEntry]!;
        final lines = [
          for (final l in pl.lines)
            () {
              final p = picks.where((p) => p.lineNum == l.lineNum).firstOrNull;
              return p == null ? l : l.copyWith(pickedQty: p.pickedQty, binCode: p.binCode, serials: p.serials);
            }(),
        ];
        _s.pickLists[absEntry] = pl.copyWith(lines: lines);
        return _s.log(SapObject.pickList, absEntry, [for (final p in picks) p.pickedQty], pl.customer.name, user);
      }, ms: _postingDelay);
}

class MockDeliveryRepository implements DeliveryRepository {
  MockDeliveryRepository(this._s);
  final MockStore _s;

  @override
  Future<List<PickList>> deliverable() => simulate(
        () => _s.pickLists.values.where((p) => !p.delivered && p.pickedTotal > 0).toList()
          ..sort((a, b) => b.progress.compareTo(a.progress)),
        ms: 420,
      );

  @override
  Future<PostingResult> postDelivery(int absEntry, {required String user}) => simulate(() {
        final pl = _s.pickLists[absEntry]!;
        for (final l in pl.lines) {
          if (l.pickedQty <= 0) continue;
          if (l.serials.isNotEmpty) {
            for (final serial in l.serials) {
              _s.takeStock(l.itemCode, pl.warehouseCode, null, 1, serial: serial);
            }
          } else {
            _s.takeStock(l.itemCode, pl.warehouseCode, l.binCode, l.pickedQty, batch: l.batch);
          }
        }
        final docNum = _s.nextDocNum(SapObject.delivery);
        _s.pickLists[absEntry] = pl.copyWith(delivered: true, deliveryNum: docNum);
        return _s.log(SapObject.delivery, docNum,
            [for (final l in pl.lines.where((l) => l.pickedQty > 0)) l.pickedQty], pl.customer.name, user);
      }, ms: _postingDelay);
}

class MockTransferRequestRepository implements TransferRequestRepository {
  MockTransferRequestRepository(this._s);
  final MockStore _s;

  @override
  Future<List<TransferRequest>> requests() => simulate(
        () => _s.transferRequests.values.toList()..sort((a, b) => b.docNum.compareTo(a.docNum)),
        ms: 380,
      );

  @override
  Future<TransferRequest> request(int docEntry) => simulate(() => _s.transferRequests[docEntry]!, ms: 260);

  @override
  Future<PostingResult> create(TxDraft draft, {required String user}) => simulate(() {
        final totals = <String, double>{};
        for (final l in draft.lines) {
          totals[l.item.code] = (totals[l.item.code] ?? 0) + l.quantity;
        }
        final from = draft.lines.firstOrNull?.from ?? draft.from!;
        final to = draft.lines.firstOrNull?.to ?? draft.to!;
        final entry = _s.nextDocEntry();
        final docNum = _s.nextDocNum(SapObject.transferRequest);
        final codes = totals.keys.toList();
        _s.transferRequests[entry] = TransferRequest(
          docEntry: entry,
          docNum: docNum,
          fromWarehouse: from.warehouseCode,
          toWarehouse: to.warehouseCode,
          docDate: _s.today,
          dueDate: draft.dueDate ?? _s.today,
          requester: user,
          remarks: draft.remarks,
          createdOnDevice: true,
          lines: [
            for (var i = 0; i < codes.length; i++)
              TransferRequestLine(lineNum: i, itemCode: codes[i], quantity: totals[codes[i]]!),
          ],
        );
        return _s.log(SapObject.transferRequest, docNum, totals.values.toList(),
            '${from.warehouseCode} → ${to.warehouseCode}', user);
      }, ms: _postingDelay);

  @override
  Future<PostingResult> transferFromRequest(int docEntry, String destinationBin, List<RequestTransferInput> lines,
          {required String user}) =>
      simulate(() {
        final req = _s.transferRequests[docEntry]!;
        final updated = [...req.lines];
        for (final input in lines) {
          final idx = updated.indexWhere((l) => l.lineNum == input.lineNum);
          final line = updated[idx];
          final taken = _s.takeStock(line.itemCode, req.fromWarehouse, input.fromBin, input.quantity);
          _s.putStock(taken, req.toWarehouse, destinationBin);
          updated[idx] = line.copyWith(transferredQty: line.transferredQty + input.quantity);
        }
        _s.transferRequests[docEntry] = req.copyWith(lines: updated);
        return _s.log(SapObject.stockTransfer, _s.nextDocNum(SapObject.stockTransfer),
            [for (final l in lines) l.quantity], 'OWTQ ${req.docNum} · ${req.fromWarehouse} → $destinationBin', user);
      }, ms: _postingDelay);
}

class MockCountingRepository implements CountingRepository {
  MockCountingRepository(this._s);
  final MockStore _s;

  @override
  Future<List<InventoryCounting>> countings() => simulate(
        () => _s.countings.values.toList()
          ..sort((a, b) {
            final byStatus = a.completed == b.completed ? 0 : (a.completed ? 1 : -1);
            return byStatus != 0 ? byStatus : b.docNum.compareTo(a.docNum);
          }),
        ms: 380,
      );

  @override
  Future<InventoryCounting> counting(int docEntry) => simulate(() => _s.countings[docEntry]!, ms: 240);

  @override
  Future<void> saveBinCount(int docEntry, String binCode, Map<int, double> counts, List<CountLine> unexpected) =>
      simulate(() {
        final c = _s.countings[docEntry]!;
        var next = c.lines.fold<int>(0, (m, l) => l.lineNum > m ? l.lineNum : m) + 1;
        final lines = [
          for (final l in c.lines)
            if (l.binCode == binCode && counts.containsKey(l.lineNum)) l.copyWith(countedQty: counts[l.lineNum]) else l,
          for (final u in unexpected)
            CountLine(
              lineNum: next++,
              itemCode: u.itemCode,
              binCode: binCode,
              expectedQty: 0,
              countedQty: u.countedQty,
              batch: u.batch,
              unexpected: true,
            ),
        ];
        _s.countings[docEntry] = c.copyWith(lines: lines, countedBins: {...c.countedBins, binCode});
      }, ms: 700);

  @override
  Future<PostingResult> complete(int docEntry, {required String user}) => simulate(() {
        final c = _s.countings[docEntry]!;
        final counted = c.lines.where((l) => l.isCounted).toList();
        for (final l in counted) {
          _s.setStock(l.itemCode, c.warehouseCode, l.binCode, l.countedQty!, batch: l.batch);
        }
        _s.countings[docEntry] = c.copyWith(completed: true);
        return _s.log(SapObject.inventoryCounting, c.docNum, [for (final l in counted) l.countedQty!],
            '${c.warehouseCode} · ${c.title}', user);
      }, ms: _postingDelay);
}

class MockTransactionRepository implements TransactionRepository {
  MockTransactionRepository(this._s);
  final MockStore _s;

  @override
  Future<PostingResult> post(TxDraft draft, {required String user}) => simulate(() {
        for (final l in draft.lines) {
          final from = l.from ?? draft.from;
          final to = l.to ?? draft.to;
          switch (draft.kind) {
            case TxKind.goodsReceipt:
              _s.addStock(l.item.code, to!.warehouseCode, to.binCode!, l.quantity,
                  batch: l.batch, serial: l.serial, expiry: l.expiry);
            case TxKind.goodsIssue:
              _s.takeStock(l.item.code, from!.warehouseCode, from.binCode, l.quantity,
                  batch: l.batch, serial: l.serial);
            case TxKind.stockTransfer:
              final taken = _s.takeStock(l.item.code, from!.warehouseCode, from.binCode, l.quantity,
                  batch: l.batch, serial: l.serial);
              _s.putStock(taken, to!.warehouseCode, to.binCode!);
            case TxKind.transferRequest:
              throw UnsupportedError('Transfer requests are created via TransferRequestRepository');
          }
        }
        final object = draft.kind.sapObject;
        final from = draft.lines.firstOrNull?.from ?? draft.from;
        final to = draft.lines.firstOrNull?.to ?? draft.to;
        final summary = switch (draft.kind) {
          TxKind.goodsReceipt => draft.reference.isNotEmpty ? draft.reference : '→ ${to!.label}',
          TxKind.goodsIssue => draft.reason ?? from!.label,
          _ => '${from!.label} → ${to!.label}',
        };
        return _s.log(object, _s.nextDocNum(object), [for (final l in draft.lines) l.quantity], summary, user);
      }, ms: _postingDelay);
}

class MockActivityRepository implements ActivityRepository {
  MockActivityRepository(this._s);
  final MockStore _s;

  @override
  Future<List<ActivityEntry>> recent({int limit = 50}) =>
      simulate(() => _s.activities.take(limit).toList(), ms: 260);
}
