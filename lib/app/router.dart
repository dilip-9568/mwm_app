import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/utilities/sap_trace.dart';
import '../features/authentication/presentation/login_page.dart';
import '../features/barcode_info/presentation/barcode_info_page.dart';
import '../features/dashboard/presentation/activity_page.dart';
import '../features/dashboard/presentation/dashboard_page.dart';
import '../features/delivery/presentation/delivery_list_page.dart';
import '../features/delivery/presentation/delivery_page.dart';
import '../features/goods_issue/presentation/goods_issue_page.dart';
import '../features/goods_receipt/presentation/goods_receipt_page.dart';
import '../features/goods_receipt_po/presentation/po_list_page.dart';
import '../features/label_print/presentation/label_print_page.dart';
import '../features/label_print/presentation/label_printer_page.dart';
import '../features/goods_receipt_po/presentation/po_receipt_page.dart';
import '../features/picking/presentation/pick_list_page.dart';
import '../features/picking/presentation/picking_page.dart';
import '../features/settings/presentation/server_settings_page.dart';
import '../features/splash/splash_page.dart';
import '../features/stock_info/presentation/stock_detail_page.dart';
import '../features/stock_info/presentation/stock_list_page.dart';
import '../features/stock_take/presentation/bin_count_page.dart';
import '../features/stock_take/presentation/counting_bins_page.dart';
import '../features/stock_take/presentation/counting_list_page.dart';
import '../features/stock_transfer/presentation/stock_transfer_page.dart';
import '../features/stock_transfer/presentation/transfer_from_request_list_page.dart';
import '../features/stock_transfer/presentation/transfer_from_request_page.dart';
import '../features/transfer_request/presentation/new_transfer_request_page.dart';
import '../features/transfer_request/presentation/transfer_request_list_page.dart';
import '../shared/state/session_controller.dart';
import 'theme/tokens.dart';

const _publicRoutes = {'/', '/setup', '/login', '/settings'};

Page<void> _fade(GoRouterState state, Widget child) => CustomTransitionPage<void>(
      key: state.pageKey,
      child: child,
      transitionDuration: AppDurations.slow,
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut), child: child),
    );

int _int(GoRouterState s, String name) => int.parse(s.pathParameters[name]!);

final routerProvider = Provider<GoRouter>((ref) {
  final signedIn = ValueNotifier<bool>(ref.read(sessionProvider) != null);
  ref.listen(sessionProvider, (_, next) => signedIn.value = next != null);
  ref.onDispose(signedIn.dispose);

  final router = GoRouter(
    initialLocation: '/',
    refreshListenable: signedIn,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      if (!signedIn.value && !_publicRoutes.contains(loc)) return '/login';
      if (signedIn.value && loc == '/login') return '/home';
      return null;
    },
    routes: [
      GoRoute(path: '/', pageBuilder: (_, s) => _fade(s, const SplashPage())),
      GoRoute(path: '/setup', pageBuilder: (_, s) => _fade(s, const ServerSettingsPage(onboarding: true))),
      GoRoute(path: '/settings', builder: (_, _) => const ServerSettingsPage()),
      GoRoute(path: '/login', pageBuilder: (_, s) => _fade(s, const LoginPage())),
      GoRoute(
        path: '/home',
        pageBuilder: (_, s) => _fade(s, const DashboardPage()),
        routes: [GoRoute(path: 'activity', builder: (_, _) => const ActivityPage())],
      ),
      GoRoute(path: '/goods-receipt', builder: (_, _) => const GoodsReceiptPage()),
      GoRoute(
        path: '/goods-receipt-po',
        builder: (_, _) => const PoListPage(),
        routes: [GoRoute(path: ':docEntry', builder: (_, s) => PoReceiptPage(docEntry: _int(s, 'docEntry')))],
      ),
      GoRoute(
        path: '/picking',
        builder: (_, _) => const PickListPage(),
        routes: [GoRoute(path: ':absEntry', builder: (_, s) => PickingPage(absEntry: _int(s, 'absEntry')))],
      ),
      GoRoute(
        path: '/delivery',
        builder: (_, _) => const DeliveryListPage(),
        routes: [GoRoute(path: ':absEntry', builder: (_, s) => DeliveryPage(absEntry: _int(s, 'absEntry')))],
      ),
      GoRoute(path: '/goods-issue', builder: (_, _) => const GoodsIssuePage()),
      GoRoute(path: '/stock-transfer', builder: (_, _) => const StockTransferPage()),
      GoRoute(
        path: '/transfer-request',
        builder: (_, _) => const TransferRequestListPage(),
        routes: [GoRoute(path: 'new', builder: (_, _) => const NewTransferRequestPage())],
      ),
      GoRoute(
        path: '/transfer-from-request',
        builder: (_, _) => const TransferFromRequestListPage(),
        routes: [
          GoRoute(path: ':docEntry', builder: (_, s) => TransferFromRequestPage(docEntry: _int(s, 'docEntry'))),
        ],
      ),
      GoRoute(
        path: '/stock-take',
        builder: (_, _) => const CountingListPage(),
        routes: [
          GoRoute(
            path: ':docEntry',
            builder: (_, s) => CountingBinsPage(docEntry: _int(s, 'docEntry')),
            routes: [
              GoRoute(
                path: 'bin/:bin',
                builder: (_, s) => BinCountPage(
                  docEntry: _int(s, 'docEntry'),
                  binCode: s.pathParameters['bin']!,
                  binScanned: s.uri.queryParameters['scanned'] == '1',
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/barcode-info',
        builder: (_, s) => BarcodeInfoPage(initialCode: s.uri.queryParameters['code']),
      ),
      GoRoute(
        path: '/stock-info',
        builder: (_, _) => const StockListPage(),
        routes: [
          GoRoute(path: ':itemCode', builder: (_, s) => StockDetailPage(itemCode: s.pathParameters['itemCode']!)),
        ],
      ),
      GoRoute(
        path: '/label-print',
        builder: (_, _) => const LabelPrintPage(),
        routes: [
          GoRoute(path: 'printer', builder: (_, s) => LabelPrinterPage(printerId: s.uri.queryParameters['id'])),
        ],
      ),
    ],
  );
  // Every screen change goes to the diagnostic trace, and tags what follows.
  void track() {
    final location = router.routerDelegate.currentConfiguration.uri.toString();
    if (location.isEmpty || location == SapTrace.screen) return;
    SapTrace.screen = location;
    SapTrace.event('SCREEN', location);
  }

  router.routerDelegate.addListener(track);
  ref.onDispose(() => router.routerDelegate.removeListener(track));
  return router;
});
