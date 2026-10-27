import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/config/app_config.dart';
import 'core/routing/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/presentation/providers/auth_provider.dart';
import 'features/goods_receipt/presentation/providers/goods_receipt_provider.dart';
import 'features/goods_receipt_order/presentation/providers/goods_receipt_order_provider.dart';
import 'features/picking/presentation/providers/picking_provider.dart';
import 'features/delivery_note/presentation/providers/delivery_note_provider.dart';
import 'features/stock_transfer/presentation/providers/stock_transfer_provider.dart';
import 'features/stock_transfer_request/presentation/providers/stock_transfer_request_provider.dart';
import 'features/stock_transfer_from_picklist/presentation/providers/transfer_picklist_provider.dart';
import 'features/stock_take/presentation/providers/stock_take_provider.dart';
import 'features/barcode_info/presentation/providers/barcode_provider.dart';
import 'features/stock_data/presentation/providers/stock_data_provider.dart';
import 'features/settings/presentation/providers/settings_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppConfig.initialize();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => GoodsReceiptProvider()),
        ChangeNotifierProvider(create: (_) => GoodsReceiptOrderProvider()),
        ChangeNotifierProvider(create: (_) => PickingProvider()),
        ChangeNotifierProvider(create: (_) => DeliveryNoteProvider()),
        ChangeNotifierProvider(create: (_) => StockTransferProvider()),
        ChangeNotifierProvider(create: (_) => StockTransferRequestProvider()),
        ChangeNotifierProvider(create: (_) => TransferPicklistProvider()),
        ChangeNotifierProvider(create: (_) => StockTakeProvider()),
        ChangeNotifierProvider(create: (_) => BarcodeProvider()),
        ChangeNotifierProvider(create: (_) => StockDataProvider()),
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MWM - Mobile Warehouse Management',
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.light,
      home: Consumer<AuthProvider>(
        builder: (context, authProvider, _) {
          if (authProvider.isLoading) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          return const AppRouter();
        },
      ),
      debugShowCheckedModeBanner: false,
    );
  }
}
