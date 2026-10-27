import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../goods_receipt/presentation/pages/goods_receipt_list_page.dart';
import '../../../goods_receipt_order/presentation/pages/goods_receipt_order_list_page.dart';
import '../../../picking/presentation/pages/picking_list_page.dart';
import '../../../delivery_note/presentation/pages/delivery_note_list_page.dart';
import '../../../stock_transfer/presentation/pages/stock_transfer_page.dart';
import '../../../stock_transfer_request/presentation/pages/stock_transfer_request_list_page.dart';
import '../../../stock_transfer_from_picklist/presentation/pages/transfer_picklist_list_page.dart';
import '../../../stock_take/presentation/pages/stock_take_list_page.dart';
import '../../../barcode_info/presentation/pages/barcode_info_page.dart';
import '../../../stock_data/presentation/pages/stock_data_page.dart';
import '../../../settings/presentation/pages/settings_page.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Warehouse Menu'),
        elevation: 2,
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Center(
              child: Consumer<AuthProvider>(
                builder: (context, authProvider, _) {
                  return Text(
                    authProvider.username ?? 'User',
                    style: const TextStyle(color: Colors.white),
                  );
                },
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Warehouse Operations',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 24),
            GridView.count(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _MenuButton(
                  label: 'Goods Receipt',
                  icon: Icons.assignment_return,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const GoodsReceiptListPage(),
                    ),
                  ),
                ),
                _MenuButton(
                  label: 'Goods Receipt\nFrom Order',
                  icon: Icons.receipt,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const GoodsReceiptOrderListPage(),
                    ),
                  ),
                ),
                _MenuButton(
                  label: 'Picking',
                  icon: Icons.shopping_basket,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const PickingListPage(),
                    ),
                  ),
                ),
                _MenuButton(
                  label: 'Delivery Note\nFrom Picklist',
                  icon: Icons.local_shipping,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const DeliveryNoteListPage(),
                    ),
                  ),
                ),
                _MenuButton(
                  label: 'Stock Transfer',
                  icon: Icons.swap_horiz,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const StockTransferPage(),
                    ),
                  ),
                ),
                _MenuButton(
                  label: 'Stock Transfer\nRequest',
                  icon: Icons.assignment,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const StockTransferRequestListPage(),
                    ),
                  ),
                ),
                _MenuButton(
                  label: 'Stock Transfer\nFrom Picklist',
                  icon: Icons.compare_arrows,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const TransferPicklistListPage(),
                    ),
                  ),
                ),
                _MenuButton(
                  label: 'Stock Take',
                  icon: Icons.inventory_2,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const StockTakeListPage(),
                    ),
                  ),
                ),
                _MenuButton(
                  label: 'Barcode Info',
                  icon: Icons.qr_code_2,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const BarcodeInfoPage(),
                    ),
                  ),
                ),
                _MenuButton(
                  label: 'Stock Data',
                  icon: Icons.data_usage,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const StockDataPage(),
                    ),
                  ),
                ),
                _MenuButton(
                  label: 'Settings',
                  icon: Icons.settings,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const SettingsPage(),
                    ),
                  ),
                ),
                _MenuButton(
                  label: 'Logout',
                  icon: Icons.logout,
                  isLogout: true,
                  onTap: () => _handleLogout(context),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _handleLogout(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              context.read<AuthProvider>().logout();
              Navigator.of(context).pop();
            },
            child: const Text('Logout'),
          ),
        ],
      ),
    );
  }
}

class _MenuButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool isLogout;

  const _MenuButton({
    required this.label,
    required this.icon,
    required this.onTap,
    this.isLogout = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(
              color: isLogout
                  ? Theme.of(context).colorScheme.error
                  : Theme.of(context).colorScheme.primary,
              width: 2,
            ),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 48,
                color: isLogout
                    ? Theme.of(context).colorScheme.error
                    : Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 12),
              Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: isLogout
                          ? Theme.of(context).colorScheme.error
                          : Theme.of(context).colorScheme.primary,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
