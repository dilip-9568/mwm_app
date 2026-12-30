import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/app/theme/app_theme.dart';
import 'package:mwm_app/features/dashboard/application/dashboard_providers.dart';
import 'package:mwm_app/features/dashboard/presentation/dashboard_page.dart';
import 'package:mwm_app/features/dashboard/presentation/widgets/activity_widgets.dart';
import 'package:mwm_app/l10n/app_localizations.dart';
import 'package:mwm_app/shared/models/documents.dart';
import 'package:mwm_app/shared/repositories/settings_repository.dart';
import 'package:mwm_app/shared/state/session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/signed_in.dart';

void main() {
  testWidgets('the last activity scrolls clear of the Android buttons', (tester) async {
    // 360x600 dp with 48 dp of ◁ ○ □ over the app, as on a Honeywell.
    tester.view.physicalSize = const Size(720, 1200);
    tester.view.devicePixelRatio = 2;
    tester.view.padding = tester.view.viewPadding = const FakeViewPadding(top: 48, bottom: 96);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        sessionProvider.overrideWith(() => SignedIn(const {})),
        dashboardStatsProvider.overrideWith((_) async => const DashboardStats(
              openOrders: 1,
              ordersDueToday: 0,
              openPickLists: 1,
              highPriorityPicks: 0,
              deliverable: 0,
              openCounts: 0,
              lowStockCount: 0,
            )),
        recentActivityProvider.overrideWith((_) async => [
              for (var n = 1; n <= 5; n++)
                ActivityEntry(
                  id: '$n',
                  object: SapObject.goodsReceipt,
                  docNum: n,
                  timestamp: DateTime.now(),
                  lineCount: 1,
                  quantity: 1,
                  summary: 'Activity $n',
                  user: 'whs1',
                ),
            ]),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const DashboardPage(),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
    await tester.fling(find.byType(CustomScrollView), const Offset(0, -5000), 5000);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final last = find.ancestor(of: find.textContaining('Activity 5'), matching: find.byType(ActivityRow));
    expect(tester.getRect(last).bottom, lessThanOrEqualTo(600 - 48));
  });
}
