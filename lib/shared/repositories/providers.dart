import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/mock_data/mock_store.dart';
import '../state/settings_controller.dart';
import 'auth_repository.dart';
import 'dashboard_repository.dart';
import 'document_repositories.dart';
import 'inventory_repository.dart';
import 'label_print_repository.dart';
import 'mock/mock_document_repositories.dart';
import 'mock/mock_inventory_repository.dart';
import 'mock/mock_label_print_repository.dart';
import 'service_layer/local_activity_repository.dart';
import 'service_layer/sl_auth_repository.dart';
import 'service_layer/sl_document_repositories.dart';
import 'service_layer/sl_inventory_repository.dart';
import 'service_layer/sl_session.dart';
import 'settings_repository.dart';

// ============================================================================
// Data layer injection point.
//
// Every screen depends only on the repository interfaces below. A signed-in
// SAP session ([slSessionProvider] not null) gets the Service Layer
// implementations; demo access keeps the offline mock store. No widget
// knows which one it talks to.
// ============================================================================

/// Shared in-memory demo database for demo access.
final mockStoreProvider = Provider<MockStore>((ref) => MockStore());

/// The live Service Layer session, or null for demo mode / signed out.
final _live = Provider<SlSession?>((ref) => ref.watch(slSessionProvider));

/// Item identifiers whose GS1 container (AI 91) is not part of the item
/// code. The legacy app loads this at login (`Info_GetIdentifiersNoContainer`);
/// here it comes from the mock store.
final noContainerPrefixesProvider = Provider<List<String>>((ref) => ref.watch(mockStoreProvider).noContainerPrefixes);

final settingsRepositoryProvider =
    Provider<SettingsRepository>((ref) => PrefsSettingsRepository(ref.watch(sharedPreferencesProvider)));

final connectionRepositoryProvider = Provider<ConnectionRepository>(
  (ref) => SlConnectionRepository(ref.watch(settingsProvider.select((s) => s.trustServerCertificate))),
);

final authRepositoryProvider = Provider<AuthRepository>((ref) => SlAuthRepository(ref, ref.watch(settingsProvider)));

final _slInventoryProvider = Provider<SlInventoryRepository?>((ref) {
  final s = ref.watch(_live);
  return s == null ? null : SlInventoryRepository(s);
});

final _activityLogProvider = Provider<LocalActivityRepository?>((ref) {
  final s = ref.watch(_live);
  return s == null ? null : LocalActivityRepository(ref.watch(sharedPreferencesProvider), companyDb: s.companyDb);
});

T _either<T>(Ref ref, T Function(SlSession s, LocalActivityRepository a, SlInventoryRepository i) live, T Function() demo) {
  final s = ref.watch(_live);
  if (s == null) return demo();
  return live(s, ref.watch(_activityLogProvider)!, ref.watch(_slInventoryProvider)!);
}

final inventoryRepositoryProvider = Provider<InventoryRepository>(
  (ref) => ref.watch(_slInventoryProvider) ?? MockInventoryRepository(ref.watch(mockStoreProvider)),
);

final labelPrintRepositoryProvider = Provider<LabelPrintRepository>((ref) => MockLabelPrintRepository());

final purchaseOrderRepositoryProvider = Provider<PurchaseOrderRepository>((ref) =>
    _either(ref, SlPurchaseOrderRepository.new, () => MockPurchaseOrderRepository(ref.watch(mockStoreProvider))));

final pickListRepositoryProvider = Provider<PickListRepository>(
    (ref) => _either(ref, SlPickListRepository.new, () => MockPickListRepository(ref.watch(mockStoreProvider))));

final deliveryRepositoryProvider = Provider<DeliveryRepository>(
    (ref) => _either(ref, SlDeliveryRepository.new, () => MockDeliveryRepository(ref.watch(mockStoreProvider))));

final transferRequestRepositoryProvider = Provider<TransferRequestRepository>((ref) =>
    _either(ref, SlTransferRequestRepository.new, () => MockTransferRequestRepository(ref.watch(mockStoreProvider))));

final countingRepositoryProvider = Provider<CountingRepository>(
    (ref) => _either(ref, SlCountingRepository.new, () => MockCountingRepository(ref.watch(mockStoreProvider))));

final transactionRepositoryProvider = Provider<TransactionRepository>(
    (ref) => _either(ref, SlTransactionRepository.new, () => MockTransactionRepository(ref.watch(mockStoreProvider))));

final dashboardRepositoryProvider = Provider<DashboardRepository>((ref) {
  final s = ref.watch(_live);
  if (s != null) return SlDashboardRepository(s, ref.watch(_slInventoryProvider)!);
  return ListDashboardRepository(
    orders: ref.watch(purchaseOrderRepositoryProvider),
    pickLists: ref.watch(pickListRepositoryProvider),
    deliveries: ref.watch(deliveryRepositoryProvider),
    requests: ref.watch(transferRequestRepositoryProvider),
    countings: ref.watch(countingRepositoryProvider),
    inventory: ref.watch(inventoryRepositoryProvider),
  );
});

final activityRepositoryProvider = Provider<ActivityRepository>(
  (ref) => ref.watch(_activityLogProvider) ?? MockActivityRepository(ref.watch(mockStoreProvider)),
);

/// True while signed in to SAP (not demo access). Screens use it only to
/// hide "simulated" notices.
final liveDataProvider = Provider<bool>((ref) => ref.watch(_live) != null);
