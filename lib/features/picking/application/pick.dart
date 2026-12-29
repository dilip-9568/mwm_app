import 'package:flutter/foundation.dart';

import '../../../shared/models/documents.dart';

/// One scan (or one quantity typed on a line), its own row as in the old
/// app: changing or removing it never touches what another scan picked.
@immutable
class Pick {
  const Pick({
    required this.id,
    required this.lineNum,
    required this.bin,
    required this.quantity,
    this.batch,
    this.serial,
    this.step = 1,
    this.waiting = false,
    this.saved = false,
  });

  /// A row kept on the device ([toJson]).
  Pick.fromJson(this.id, Map<String, Object?> j)
      : lineNum = j['line'] as int,
        bin = j['bin'] as String,
        quantity = (j['qty'] as num).toDouble(),
        batch = j['batch'] as String?,
        serial = j['serial'] as String?,
        step = (j['step'] as num).toDouble(),
        waiting = j['waiting'] as bool,
        saved = false;

  Map<String, Object?> toJson() => {
        'line': lineNum,
        'bin': bin,
        'qty': quantity,
        'batch': batch,
        'serial': serial,
        'step': step,
        'waiting': waiting,
      };

  final int id;
  final int lineNum;
  final String bin;
  final double quantity;
  final String? batch;
  final String? serial;

  /// What +/− adds or takes away: the scanned label's quantity (a 2.5 kg
  /// tin steps by 2.5), else 1.
  final double step;

  /// Picked with the lock off before a bin was scanned: it sits on the
  /// default bin until the picker scans or chooses the bin it really
  /// came from, which then takes it.
  final bool waiting;

  /// Already on the pick list in SAP when it was opened. As in the old app it
  /// counts for what the line still needs but is not listed with the scans,
  /// and it can't be lowered or removed here: a save only adds to it.
  final bool saved;

  /// The row as SAP would hold it.
  SavedPick get inSap => (bin: bin, quantity: quantity, batch: batch, serial: serial);

  /// As named when the picker is asked about it.
  ({String itemCode, String place, double quantity}) named(String itemCode) => (
        itemCode: itemCode,
        place: [bin, ?batch, ?serial].where((v) => v.isNotEmpty).join(' · '),
        quantity: quantity,
      );

  Pick withId(int id) => Pick(
        id: id,
        lineNum: lineNum,
        bin: bin,
        quantity: quantity,
        batch: batch,
        serial: serial,
        step: step,
        waiting: waiting,
        saved: saved,
      );

  Pick copyWith({String? bin, double? quantity, bool? waiting}) => Pick(
        id: id,
        lineNum: lineNum,
        bin: bin ?? this.bin,
        quantity: quantity ?? this.quantity,
        batch: batch,
        serial: serial,
        step: step,
        waiting: waiting ?? this.waiting,
        saved: saved,
      );
}
