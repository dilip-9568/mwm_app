import 'dart:async';
import 'dart:io';

import '../../core/printing/label_drawing.dart';
import '../../core/printing/printer_language.dart';
import '../models/label_printing.dart';

/// Sends item labels to label printers.
abstract interface class LabelPrintRepository {
  /// Prints [copies] of [content] on [printer]. Throws [PrintException].
  Future<PrintJobResult> print(LabelContent content, {required LabelPrinter printer, required int copies});

  /// Throws [PrintException] when [printer] cannot be reached.
  Future<void> check(LabelPrinter printer);
}

enum PrintFailure {
  /// No connection: nothing was printed.
  unreachable,

  /// The connection broke while sending: labels may or may not be printed.
  interrupted,
}

class PrintException implements Exception {
  const PrintException(this.failure, [this.cause]);
  final PrintFailure failure;
  final Object? cause;

  @override
  String toString() => 'PrintException: ${failure.name} ($cause)';
}

/// Prints from the device itself, over the network, to the raw port (9100)
/// that Zebra and SATO printers listen on.
class NetworkLabelPrintRepository implements LabelPrintRepository {
  const NetworkLabelPrintRepository({
    this.connectTimeout = const Duration(seconds: 5),
    this.sendTimeout = const Duration(seconds: 30),
  });

  final Duration connectTimeout;

  /// How long the printer may take to accept a job. One that is paused or
  /// out of labels stops accepting data once its memory is full.
  final Duration sendTimeout;

  /// A SATO printer that is busy with another device accepts a connection
  /// only to close it again; this is how long to watch for that.
  static const _rejectWindow = Duration(milliseconds: 300);
  static const _closeTimeout = Duration(seconds: 2);

  @override
  Future<PrintJobResult> print(LabelContent content, {required LabelPrinter printer, required int copies}) async {
    final bitmap = await LabelDrawing(
      content: content,
      widthMm: printer.widthMm,
      heightMm: printer.heightMm,
      dotsPerMm: printer.dotsPerMm,
    ).toBitmap();
    await _send(printer, encodePrintJob(printer.brand, bitmap, copies));
    return PrintJobResult(printer: printer, copies: copies, submittedAt: DateTime.now());
  }

  @override
  Future<void> check(LabelPrinter printer) async => (await _connect(printer)).destroy();

  Future<Socket> _connect(LabelPrinter printer) async {
    try {
      return await Socket.connect(printer.host, printer.port, timeout: connectTimeout);
    } on Exception catch (e) {
      throw PrintException(PrintFailure.unreachable, e);
    }
  }

  Future<void> _send(LabelPrinter printer, List<int> job) async {
    final socket = await _connect(printer);
    // Status replies are read and dropped: closing a connection with unread
    // data resets it, and the printer may then lose the end of the job.
    final ended = Completer<Object?>();
    void end([Object? error]) {
      if (!ended.isCompleted) ended.complete(error);
    }

    socket.listen((_) {}, onError: end, onDone: end, cancelOnError: true);
    socket.done.ignore();
    try {
      socket.add(job);
      await socket.flush().timeout(sendTimeout);
      await Future.any([ended.future, Future<void>.delayed(_rejectWindow)]);
      if (ended.isCompleted) throw const SocketException('The printer closed the connection.');
      socket.close().ignore();
      final error = await ended.future.timeout(_closeTimeout, onTimeout: () => null);
      if (error != null) throw error;
    } catch (e) {
      throw PrintException(PrintFailure.interrupted, e);
    } finally {
      socket.destroy();
    }
  }
}
