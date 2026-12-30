import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/scanner/scan_notice.dart';
import 'package:mwm_app/features/goods_receipt_po/application/grpo_controller.dart';
import 'package:mwm_app/features/stock_transfer/application/transfer_from_request_controller.dart';
import 'package:mwm_app/shared/models/location.dart';
import 'package:mwm_app/shared/models/stock.dart';
import 'package:mwm_app/shared/models/transaction.dart';
import 'package:mwm_app/shared/repositories/service_layer/service_layer_client.dart';
import 'package:mwm_app/shared/state/scan_drafts.dart';
import 'package:mwm_app/shared/transaction/doc_draft.dart';
import 'package:mwm_app/shared/validation/validators.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/paused_docs.dart';

/// GR from Order or Stock Transfer from Picklist, seen from the scanner.
abstract class _Module {
  _Module(this.sap, this.container);
  final Sap sap;
  final ProviderContainer container;

  Future<void> open();
  Future<ScanTone> scan(String code);
  Future<PostingResult> post();

  /// Batch or serial, or the item, and the quantity of each row.
  List<(String, double)> get rows;
  List<LocationRef?> get targets;
  ScanNotice get notice;
  bool get locked;
  LocationRef get destination;
  List<List<ScanProblem>> get problems;
  List<String> get gone;
  Set<int> get unsure;
  void dropGone();
  void settle({required bool inSap});
  void setQty(int index, double qty);
  void clearAll();
  List<ValidationIssue> validate();
  DocDraft? get kept;
}

class _Receipt extends _Module {
  _Receipt(super.sap, super.container);
  GrpoController get _c => container.read(grpoControllerProvider(7).notifier);
  GrpoState get _s => container.read(grpoControllerProvider(7)).requireValue;

  @override
  Future<void> open() async {
    container.listen(grpoControllerProvider(7), (_, _) {});
    await container.read(grpoControllerProvider(7).future);
  }

  @override
  Future<ScanTone> scan(String code) => _c.handleScan(code);
  @override
  Future<PostingResult> post() => _c.post();
  @override
  List<(String, double)> get rows => [
        for (final r in _s.rows)
          (r.draft.batch ?? r.draft.serials.firstOrNull ?? _s.line(r.lineNum).itemCode, r.draft.quantity),
      ];
  @override
  List<LocationRef?> get targets => [for (final r in _s.rows) r.to];
  @override
  ScanNotice get notice => _s.notice!;
  @override
  bool get locked => _s.destinationLocked;
  @override
  LocationRef get destination => _s.destination;
  @override
  List<List<ScanProblem>> get problems => [for (final r in _s.rows) _s.problemsOf(r)];
  @override
  List<String> get gone => [for (final g in _s.gone) g.itemCode];
  @override
  Set<int> get unsure => _s.unsure;
  @override
  void dropGone() => _c.dropGone();
  @override
  void settle({required bool inSap}) => _c.settleUnsure(inSap: inSap);
  @override
  void setQty(int index, double qty) =>
      _c.updateRow(_s.rows[index].id, _s.rows[index].draft.copyWith(quantity: qty));
  @override
  void clearAll() => _c.clearAll();
  @override
  List<ValidationIssue> validate() => _c.validate();
  @override
  DocDraft? get kept => container.read(receiptDraftsProvider)[7];
}

class _Transfer extends _Module {
  _Transfer(super.sap, super.container);
  TransferFromRequestController get _c => container.read(transferFromRequestProvider(7).notifier);
  TfrState get _s => container.read(transferFromRequestProvider(7)).requireValue;

  @override
  Future<void> open() async {
    container.listen(transferFromRequestProvider(7), (_, _) {});
    await container.read(transferFromRequestProvider(7).future);
  }

  @override
  Future<ScanTone> scan(String code) => _c.handleScan(code);
  @override
  Future<PostingResult> post() => _c.post();
  @override
  List<(String, double)> get rows =>
      [for (final r in _s.rows) (r.batch ?? r.serial ?? _s.line(r.lineNum).itemCode, r.quantity)];
  @override
  List<LocationRef?> get targets => [for (final r in _s.rows) r.to];
  @override
  ScanNotice get notice => _s.notice!;
  @override
  bool get locked => _s.destinationLocked;
  @override
  LocationRef get destination => _s.destination;
  @override
  List<List<ScanProblem>> get problems => [for (final r in _s.rows) _s.problemsOf(r)];
  @override
  List<String> get gone => [for (final g in _s.gone) g.itemCode];
  @override
  Set<int> get unsure => _s.unsure;
  @override
  void dropGone() => _c.dropGone();
  @override
  void settle({required bool inSap}) => _c.settleUnsure(inSap: inSap);
  @override
  void setQty(int index, double qty) => _c.setRowQty(_s.rows[index].id, qty);
  @override
  void clearAll() => _c.clearAll();
  @override
  List<ValidationIssue> validate() => _c.validate();
  @override
  DocDraft? get kept => container.read(transferDraftsProvider)[7];
}

/// Stopping halfway and going on later, for both documents that are posted as
/// a whole. FGS bins are the target of both.
void main() {
  for (final (name, create, bin) in <(String, _Module Function(Sap, ProviderContainer), LocationRef)>[
    ('GR from Order', _Receipt.new, const LocationRef('FGS', 'FGS1')),
    ('Stock Transfer from Picklist', _Transfer.new, const LocationRef('FGS', 'FGS1')),
  ]) {
    group(name, () {
      late Sap sap;
      late SharedPreferences prefs;
      late _Module m;

      /// The app is started (again) and the document opened.
      Future<void> start() async {
        final container = ProviderContainer(overrides: sap.overrides(prefs));
        addTearDown(container.dispose);
        m = create(sap, container);
        await m.open();
      }

      setUp(() async {
        sap = Sap();
        SharedPreferences.setMockInitialValues({});
        prefs = await SharedPreferences.getInstance();
        await start();
      });

      /// 3 of batch X1 and 2 of P into the locked bin FGS1.
      Future<void> scanSome() async {
        await m.scan('FGS1');
        expect(await m.scan('K/X1*3'), ScanTone.success);
        expect(await m.scan('P*2'), ScanTone.success);
      }

      /// Posts, and SAP does not answer.
      Future<void> postWithoutAnswer(Reply reply) async {
        sap.reply = reply;
        await expectLater(m.post(), throwsA(isA<SapException>().having((e) => e.failure, 'failure', isNotNull)));
        sap.reply = Reply.ok;
      }

      test('everything is back after the app was closed', () async {
        await scanSome();
        m.setQty(0, 2.5);
        await start();

        expect(m.rows, [('X1', 2.5), ('P', 2)]);
        expect(m.targets, [bin, bin]);
        expect((m.locked, m.destination), (true, bin));
        expect(m.notice.code, NoticeCode.scansRestored);
        expect(m.problems, [isEmpty, isEmpty]);
        expect(m.validate(), isEmpty);

        // Going on is as if there had been no break.
        expect(await m.scan('K/X1'), ScanTone.success);
        expect(m.rows, [('X1', 2.5), ('P', 2), ('X1', 1)]);
        await m.post();
        expect(sap.posted, [
          [('K', 2.5), ('P', 2), ('K', 1)],
        ]);
        expect(m.kept, isNull);
        expect(prefs.getKeys(), isEmpty);
      });

      test('a bin scanned after the break is for the last scan, when none was locked', () async {
        await m.scan('K/X1');
        await start();
        expect(m.locked, isFalse);
        await m.scan('FGS2');
        expect(m.targets, [const LocationRef('FGS', 'FGS2')]);
      });

      test('a locked bin stays with the rows scanned into it: the next one is for the next scans', () async {
        await scanSome();
        await start();
        await m.scan('FGS2');
        await m.scan('P');
        expect(m.targets, [bin, bin, const LocationRef('FGS', 'FGS2')]);
      });

      test('nothing is kept once every row is removed', () async {
        await scanSome();
        expect(m.kept!.rows, hasLength(2));
        m.clearAll();
        expect(m.kept, isNull);
        await start();
        expect(m.rows, isEmpty);
        expect(m.notice.code, NoticeCode.ready);
      });

      test('a pallet is kept as a whole, and is not taken in twice', () async {
        await m.scan('FGS1');
        expect(await m.scan('NVE1'), ScanTone.success);
        final rows = m.rows;
        expect(rows, [('X1', 1), ('P', 1)]);
        await start();
        expect(m.rows, rows);
        expect(await m.scan('NVE1'), ScanTone.warning);
        expect(m.rows, rows);
      });

      test('nothing of a pallet is kept while it is being taken in', () async {
        await m.scan('FGS1');
        // Its second row is more than the order takes.
        sap.open[1] = 0;
        await start();
        final stored = <int>[];
        m.container.listen(
            m is _Receipt ? receiptDraftsProvider : transferDraftsProvider, (_, next) => stored.add(next.length));
        expect(await m.scan('NVE1'), ScanTone.error);
        expect(m.rows, isEmpty);
        expect(stored, isEmpty);
      });

      test('a line SAP has less open of meanwhile is marked, and must be lowered first', () async {
        await scanSome();
        sap.open[0] = 1;
        await start();
        expect(m.notice.code, NoticeCode.scansMisfit);
        expect(m.notice.args['misfits'], '1');
        expect(m.problems, [
          [ScanProblem.overLine],
          <ScanProblem>[],
        ]);
        expect([for (final i in m.validate()) i.code], [IssueCode.exceedsOpen]);
        m.setQty(0, 1);
        expect(m.problems, [isEmpty, isEmpty]);
        expect(m.validate(), isEmpty);
      });

      test('scans of a line that became another item are named before they are dropped', () async {
        await scanSome();
        sap.items[0] = 'S';
        await start();
        expect(m.gone, ['K']);
        expect(m.rows, [('P', 2)]);
        // Closed before they were seen, they are named again.
        await start();
        expect(m.gone, ['K']);
        m.dropGone();
        expect(m.gone, isEmpty);
        await start();
        expect(m.gone, isEmpty);
        expect(m.rows, hasLength(1));
      });

      test('a document SAP refuses keeps its scans, and is sent again', () async {
        await scanSome();
        sap.reply = Reply.refused;
        await expectLater(m.post(), throwsA(isA<SapException>()));
        expect(m.kept!.rows, hasLength(2));
        expect(m.kept!.unanswered, isNull);
        sap.reply = Reply.ok;
        expect((await m.post()).alreadySaved, isFalse);
        expect(sap.posted, hasLength(1));
      });

      group('SAP did not answer', () {
        test('but saved it: posting again sends nothing', () async {
          await scanSome();
          await postWithoutAnswer(Reply.savedSilently);
          expect(m.kept!.unanswered, isNotNull);

          expect((await m.post()).alreadySaved, isTrue);
          expect(sap.posted, hasLength(1));
          expect(m.kept, isNull);
        });

        test('but saved it: after a restart the scans are gone, and that is said', () async {
          await scanSome();
          await postWithoutAnswer(Reply.savedSilently);
          await start();
          expect(m.rows, isEmpty);
          expect(m.notice.code, NoticeCode.scansInSap);
          expect(m.notice.args['saved'], '2');
          expect(m.kept, isNull);
          expect(m.destination.warehouseCode, isNotEmpty);
        });

        test('and did not save it: posting again sends it once', () async {
          await scanSome();
          await postWithoutAnswer(Reply.lost);
          expect(sap.posted, isEmpty);
          await start();
          expect(m.rows, hasLength(2));
          expect(m.kept!.unanswered, isNull);
          expect((await m.post()).alreadySaved, isFalse);
          expect(sap.posted, [
            [('K', 3), ('P', 2)],
          ]);
        });

        test('but saved it: only what was scanned since is sent', () async {
          await scanSome();
          await postWithoutAnswer(Reply.savedSilently);
          await m.scan('P');
          m.setQty(0, 4);
          await m.post();
          expect(sap.posted.last, [('K', 1), ('P', 1)]);
          expect((sap.open[0], sap.open[1]), (6, 2));
        });

        test('and cannot be asked now: nothing is sent, and it is asked next time', () async {
          await scanSome();
          await postWithoutAnswer(Reply.savedSilently);
          sap.offline = true;
          await expectLater(m.post(), throwsA(isA<SapException>()));
          expect(m.rows, hasLength(2));
          sap.offline = false;
          expect((await m.post()).alreadySaved, isTrue);
          expect(sap.posted, hasLength(1));
        });

        test('and somebody changed the line since: the user decides', () async {
          for (final inSap in [true, false]) {
            sap = Sap();
            await prefs.clear();
            await start();
            await scanSome();
            await postWithoutAnswer(Reply.savedSilently);
            sap.open[0] = 5;
            // Posting again finds it out, and sends nothing.
            await expectLater(m.post(), throwsA(isA<SapException>().having((e) => e.message, 'text', unansweredChanged)));
            expect(m.unsure, hasLength(2));
            expect(sap.posted, hasLength(1));
            await start();
            expect(m.unsure, hasLength(2));

            m.settle(inSap: inSap);
            expect(m.unsure, isEmpty);
            expect(m.rows, hasLength(inSap ? 0 : 2));
            await start();
            expect(m.unsure, isEmpty);
            expect(m.rows, hasLength(inSap ? 0 : 2));
          }
        });

        test('and its only lines are gone: there is nothing to ask', () async {
          await m.scan('FGS1');
          await m.scan('K/X1');
          await postWithoutAnswer(Reply.lost);
          sap.items[0] = 'S';
          await start();
          expect(m.gone, ['K']);
          expect(m.unsure, isEmpty);
        });
      });

      test('a draft that cannot be read is left out, not in the way', () async {
        await scanSome();
        final key = prefs.getKeys().single;
        await prefs.setString(key, '{"doc": 7}');
        await start();
        expect(m.rows, isEmpty);
      });
    });
  }

  group('GR from Order', () {
    test('keeps batch, expiry, serials and step of each row', () {
      final row = ReceiptRow(
        id: 4,
        lineNum: 2,
        draft: ReceiptLineDraft(quantity: 5, batch: 'X1', expiry: DateTime(2027, 5, 1), step: 2.5),
        to: const LocationRef('MGS', 'MGS1'),
      );
      final back = ReceiptRow.fromJson(row.toJson());
      expect((back.id, back.lineNum, back.quantity, back.to), (4, 2, 5, const LocationRef('MGS', 'MGS1')));
      expect((back.draft.batch, back.draft.expiry, back.draft.step), ('X1', DateTime(2027, 5, 1), 2.5));
      const serials = ReceiptRow(id: 1, lineNum: 0, draft: ReceiptLineDraft(quantity: 3, serials: ['A', 'B', 'C']));
      expect(ReceiptRow.fromJson(serials.toJson()).draft.serials, ['A', 'B', 'C']);
      // Two of them are in SAP already.
      const sent = ReceiptRow(id: 1, lineNum: 0, draft: ReceiptLineDraft(quantity: 2, serials: ['A', 'C']));
      final left = serials.without(sent)!;
      expect(left.quantity, 1);
      expect(left.draft.serials, ['B']);
      expect(sent.without(serials), isNull);
    });
  });

  group('Stock Transfer from Picklist', () {
    late Sap sap;
    late SharedPreferences prefs;
    late _Transfer m;
    Future<void> start() async {
      final container = ProviderContainer(overrides: sap.overrides(prefs));
      addTearDown(container.dispose);
      m = _Transfer(sap, container);
      await m.open();
    }

    setUp(() async {
      sap = Sap();
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      await start();
      await m.scan('FGS1');
    });

    test('scans SAP does not hold as picked any more are marked, and not posted', () async {
      await m.scan('K/X1*3');
      await m.scan('P*2');
      await m.scan('S#7');
      // Picked again meanwhile: less of X1, P from another bin, another serial.
      sap.picked
        ..[0] = const [
          (bin: 'MGS1', quantity: 2, batch: 'X1', serial: null),
          (bin: 'MGS1', quantity: 8, batch: 'X2', serial: null),
        ]
        ..[1] = const [(bin: 'MGS2', quantity: 5, batch: null, serial: null)]
        ..[2] = const [(bin: 'MGS1', quantity: 1, batch: null, serial: '8')];
      await start();
      expect(m.rows, [('X1', 3), ('P', 2), ('7', 1)]);
      expect(m.problems, everyElement([ScanProblem.notPicked]));
      expect([for (final i in m.validate()) (i.code, i.args['item'], i.args['open'])], [
        (IssueCode.exceedsOpen, 'K · X1', '2'),
        (IssueCode.exceedsOpen, 'P', '0'),
        (IssueCode.exceedsOpen, 'S · 7', '0'),
      ]);
      // Lowered or removed, the rest can go.
      m.setQty(0, 2);
      m._c.removeRow(m._s.rows.last.id);
      m._c.removeRow(m._s.rows.last.id);
      expect(m.validate(), isEmpty);
    });

    test('a transfer SAP saved without answering is known by the request, though all still shows as picked', () async {
      await m.scan('K/X1*3');
      sap.reply = Reply.savedSilently;
      await expectLater(m.post(), throwsA(isA<SapException>()));
      sap.reply = Reply.ok;
      expect(sap.picked[0]!.single.quantity, 10);
      await start();
      expect(m.rows, isEmpty);
      expect(sap.posted, [
        [('K', 3.0)],
      ]);
    });

    test('rows whose bin holds too little by now are marked, and not posted', () async {
      await m.scan('K/X1*3');
      await m.scan('P*2');
      await m.scan('S#7');
      sap.stock['K'] = [
        const StockRecord(itemCode: 'K', warehouseCode: 'MGS', binCode: 'MGS1', quantity: 2, batch: 'X1'),
      ];
      sap.stock['P'] = const [];
      sap.stock['S'] = const [
        StockRecord(itemCode: 'S', warehouseCode: 'MGS', binCode: 'MGS1', quantity: 1, serial: '8'),
      ];
      await start();
      expect(m.problems, [
        [ScanProblem.binShort],
        [ScanProblem.notInBin],
        [ScanProblem.notInBin],
      ]);
      expect(m.notice.args['misfits'], '3');
      expect({for (final i in m.validate()) (i.code, i.args['item'], i.args['available'])}, {
        (IssueCode.insufficientStock, 'K', '2'),
        (IssueCode.insufficientStock, 'P', '0'),
        (IssueCode.insufficientStock, 'S', '0'),
      });
    });

    test('scans on a line transferred in full elsewhere are marked, with the stock still read', () async {
      await m.scan('K/X1*3');
      sap.open[0] = 0;
      await start();
      expect(m.problems, [
        [ScanProblem.overLine],
      ]);
    });
  });
}
