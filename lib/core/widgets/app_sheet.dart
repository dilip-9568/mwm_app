import 'package:flutter/material.dart';

/// Opens a bottom sheet whose content ends above the Android system bar.
///
/// The app draws edge to edge and `useSafeArea` leaves out the bottom side,
/// so on handhelds with ◁ ○ □ buttons (Honeywell) that bar covered the
/// buttons at the end of a sheet. With the keyboard open nothing is added:
/// the keyboard already covers the bar.
Future<T?> showAppSheet<T>(BuildContext context, {required WidgetBuilder builder}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => SafeArea(top: false, child: Builder(builder: builder)),
  );
}
