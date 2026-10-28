import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import '../../shared/models/documents.dart';

/// Locale-aware formatting. Uses `Intl.defaultLocale`, which the app sets
/// whenever the UI language changes.
abstract final class Fmt {
  static String qty(num v) => NumberFormat('#,##0.###').format(v);

  static String compact(num v) => NumberFormat.compact().format(v);

  static String date(DateTime d) => DateFormat.yMMMd().format(d);

  static String shortDate(DateTime d) => DateFormat.MMMd().format(d);

  static String time(DateTime d) => DateFormat.Hm().format(d);

  static String dateTime(DateTime d) => '${DateFormat.yMMMd().format(d)} · ${DateFormat.Hm().format(d)}';

  static String longDate(DateTime d) => DateFormat.MMMMEEEEd().format(d);

  static String money(num v) => NumberFormat.currency(symbol: '€', decimalDigits: 2).format(v);

  static String percent(double v) => '${(v * 100).round()}%';

  static String minutesAsTime(int minutes) =>
      '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

  static String doc(SapObject o, int docNum) => '${o.table} $docNum';

  static String relative(DateTime t, AppLocalizations l) {
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return l.justNow;
    if (diff.inMinutes < 60) return l.minutesAgo(diff.inMinutes);
    if (diff.inHours < 24) return l.hoursAgo(diff.inHours);
    return date(t);
  }

  /// "today", "tomorrow", "in 3 days", "2 days overdue".
  static String due(DateTime due, AppLocalizations l) {
    final now = DateTime.now();
    final days = DateTime(due.year, due.month, due.day).difference(DateTime(now.year, now.month, now.day)).inDays;
    if (days == 0) return l.dueToday;
    if (days == 1) return l.dueTomorrow;
    if (days > 1) return l.dueInDays(days);
    return l.overdueDays(-days);
  }
}
