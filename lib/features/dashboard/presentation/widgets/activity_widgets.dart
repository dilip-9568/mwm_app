import 'dart:math';

import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../app/theme/tokens.dart';
import '../../../../core/utilities/context_ext.dart';
import '../../../../core/utilities/formatters.dart';
import '../../../../core/utilities/labels.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../core/widgets/surfaces.dart';
import '../../../../shared/models/documents.dart';

Tone toneFor(SapObject o) => switch (o) {
      SapObject.goodsReceipt || SapObject.goodsReceiptPo || SapObject.purchaseOrder => Tone.success,
      SapObject.goodsIssue || SapObject.delivery => Tone.warning,
      SapObject.pickList || SapObject.salesOrder || SapObject.reserveInvoice => Tone.accent,
      SapObject.stockTransfer || SapObject.transferRequest => Tone.info,
      SapObject.inventoryCounting => Tone.neutral,
    };

class ActivityRow extends StatelessWidget {
  const ActivityRow({super.key, required this.entry});
  final ActivityEntry entry;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Row(
        children: [
          IconTile(icon: entry.object.icon, tone: toneFor(entry.object), size: 38),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        entry.object.label(l),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleSmall,
                      ),
                    ),
                    const SizedBox(width: 6),
                    SapDocChip(object: entry.object, docNum: entry.docNum),
                  ],
                ),
                const SizedBox(height: 1),
                Text(
                  '${entry.summary} · ${entry.user}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.xs),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                Fmt.qty(entry.quantity),
                style: context.text.titleSmall?.copyWith(fontFeatures: AppTheme.tabular),
              ),
              Text(Fmt.relative(entry.timestamp, l), style: context.text.bodySmall?.copyWith(fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Bar chart of postings per hour over the last [hours] hours.
class ActivityChart extends StatelessWidget {
  const ActivityChart({super.key, required this.entries, this.hours = 8});
  final List<ActivityEntry> entries;
  final int hours;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day, now.hour).subtract(Duration(hours: hours - 1));
    final buckets = List<int>.filled(hours, 0);
    for (final e in entries) {
      final idx = e.timestamp.difference(start).inHours;
      if (e.timestamp.isAfter(start) && idx >= 0 && idx < hours) buckets[idx]++;
    }
    final total = buckets.fold<int>(0, (a, b) => a + b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text('$total', style: context.text.headlineMedium?.copyWith(fontFeatures: AppTheme.tabular)),
            const SizedBox(width: AppSpace.xs),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  context.l10n.postingsLastHours(hours),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.sm),
        SizedBox(
          height: 84,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (_, t, _) => CustomPaint(
              size: Size.infinite,
              painter: _BarsPainter(
                values: buckets,
                t: t,
                color: p.accent,
                track: p.surfaceAlt,
                labelColor: p.textTertiary,
                labels: [for (var i = 0; i < hours; i++) start.add(Duration(hours: i)).hour.toString().padLeft(2, '0')],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({
    required this.values,
    required this.t,
    required this.color,
    required this.track,
    required this.labelColor,
    required this.labels,
  });

  final List<int> values;
  final double t;
  final Color color;
  final Color track;
  final Color labelColor;
  final List<String> labels;

  @override
  void paint(Canvas canvas, Size size) {
    const labelH = 16.0;
    final chartH = size.height - labelH;
    final maxV = max(1, values.fold<int>(0, max));
    final slot = size.width / values.length;
    final barW = min(22.0, slot * 0.56);
    for (var i = 0; i < values.length; i++) {
      final x = slot * i + (slot - barW) / 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, 0, barW, chartH), const Radius.circular(5)),
        Paint()..color = track,
      );
      final h = chartH * (values[i] / maxV) * t;
      if (h > 0) {
        final isLast = i == values.length - 1;
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(x, chartH - h, barW, h), const Radius.circular(5)),
          Paint()..color = isLast ? color : color.withValues(alpha: 0.55),
        );
      }
      final tp = TextPainter(
        text: TextSpan(text: labels[i], style: TextStyle(fontSize: 10, color: labelColor, fontFamily: 'Inter')),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(slot * i + (slot - tp.width) / 2, chartH + 3));
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.t != t || old.values != values || old.color != color;
}
