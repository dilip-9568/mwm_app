import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_theme.dart';
import '../device/device_status.dart';
import '../utilities/context_ext.dart';

/// Network and battery indicators, after the status icons of the legacy
/// handheld header. [color] is the foreground for the surface they sit on.
/// Renders nothing until the platform reports a value.
class DeviceStatusIcons extends ConsumerWidget {
  const DeviceStatusIcons({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final p = context.palette;
    final network = ref.watch(networkKindProvider).value;
    final battery = ref.watch(batteryStatusProvider).value;
    if (network == null && battery == null) return const SizedBox.shrink();

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (network != null)
          Tooltip(
            message: switch (network) {
              NetworkKind.wifi => l.networkWifi,
              NetworkKind.mobile => l.networkMobile,
              NetworkKind.ethernet => l.networkEthernet,
              NetworkKind.other => l.networkOther,
              NetworkKind.none => l.networkOffline,
            },
            child: Icon(
              switch (network) {
                NetworkKind.wifi => Icons.wifi_rounded,
                NetworkKind.mobile => Icons.signal_cellular_alt_rounded,
                NetworkKind.ethernet => Icons.settings_ethernet_rounded,
                NetworkKind.other => Icons.public_rounded,
                NetworkKind.none => Icons.wifi_off_rounded,
              },
              size: 17,
              color: network == NetworkKind.none ? p.warning : color,
            ),
          ),
        if (network != null && battery != null) const SizedBox(width: 6),
        if (battery != null)
          Tooltip(
            message: battery.charging ? l.batteryCharging(battery.level) : l.batteryLevel(battery.level),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Lying on its side, terminal to the right, like a device status bar.
                RotatedBox(
                  quarterTurns: 1,
                  child: Icon(_batteryIcon(battery), size: 18, color: battery.low ? p.danger : color),
                ),
                const SizedBox(width: 2),
                Text(
                  '${battery.level}%',
                  style: context.text.labelMedium?.copyWith(
                    color: battery.low ? p.danger : color,
                    fontSize: 11.5,
                    fontFeatures: AppTheme.tabular,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  static IconData _batteryIcon(BatteryStatus b) {
    if (b.charging) return Icons.battery_charging_full_rounded;
    if (b.low) return Icons.battery_alert_rounded;
    if (b.level >= 95) return Icons.battery_full_rounded;
    return const [
      Icons.battery_0_bar_rounded,
      Icons.battery_1_bar_rounded,
      Icons.battery_2_bar_rounded,
      Icons.battery_3_bar_rounded,
      Icons.battery_4_bar_rounded,
      Icons.battery_5_bar_rounded,
      Icons.battery_6_bar_rounded,
    ][(b.level * 7 ~/ 100).clamp(0, 6)];
  }
}
