import 'dart:async';

import 'package:battery_plus/battery_plus.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Battery charge of the handheld, shown in the header.
@immutable
class BatteryStatus {
  const BatteryStatus(this.level, {this.charging = false});

  /// 0–100.
  final int level;
  final bool charging;

  bool get low => level <= 15 && !charging;
}

/// How the handheld currently reaches the network.
enum NetworkKind { wifi, mobile, ethernet, other, none }

/// Live battery status. The plugin has no level stream, so the level is
/// re-read on every charger event and once a minute.
///
/// Tests override this provider: platform plugins do not run in widget tests.
final batteryStatusProvider = StreamProvider<BatteryStatus>((ref) {
  final battery = Battery();
  final controller = StreamController<BatteryStatus>();

  Future<void> refresh() async {
    try {
      final level = await battery.batteryLevel;
      final state = await battery.batteryState;
      if (controller.isClosed) return;
      controller.add(BatteryStatus(level, charging: state == BatteryState.charging || state == BatteryState.full));
    } catch (e, st) {
      if (!controller.isClosed) controller.addError(e, st);
    }
  }

  final sub = battery.onBatteryStateChanged.listen((_) => refresh(), onError: (Object _) {});
  final timer = Timer.periodic(const Duration(minutes: 1), (_) => refresh());
  refresh();
  ref.onDispose(() {
    sub.cancel();
    timer.cancel();
    controller.close();
  });
  return controller.stream;
});

/// Live network type, updated whenever connectivity changes.
///
/// Tests override this provider: platform plugins do not run in widget tests.
final networkKindProvider = StreamProvider<NetworkKind>((ref) async* {
  final connectivity = Connectivity();
  yield _kind(await connectivity.checkConnectivity());
  yield* connectivity.onConnectivityChanged.map(_kind);
});

NetworkKind _kind(List<ConnectivityResult> results) {
  if (results.contains(ConnectivityResult.wifi)) return NetworkKind.wifi;
  if (results.contains(ConnectivityResult.ethernet)) return NetworkKind.ethernet;
  if (results.contains(ConnectivityResult.mobile)) return NetworkKind.mobile;
  if (results.isEmpty || results.every((r) => r == ConnectivityResult.none)) return NetworkKind.none;
  return NetworkKind.other;
}
