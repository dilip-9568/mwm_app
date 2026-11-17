import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/mock_data/mock_store.dart';
import 'auth_repository.dart';
import 'document_repositories.dart';
import 'inventory_repository.dart';
import 'label_print_repository.dart';
import 'mock/mock_auth_repository.dart';
import 'mock/mock_document_repositories.dart';
import 'mock/mock_inventory_repository.dart';
import 'mock/mock_label_print_repository.dart';
import 'mock/simulated_connection_repository.dart';
import 'settings_repository.dart';

// ============================================================================
// Data layer injection point.
//
// Every screen depends only on the repository interfaces below. To connect
// the real CIT_EWS service later, implement the interfaces (e.g.
// `EwsPurchaseOrderRepository`) and return them here, or override the
// providers in `ProviderScope(overrides: [...])`. No widget changes needed.
// ============================================================================

/// Shared in-memory demo database. Remove once all repositories are real.
final mockStoreProvider = Provider<MockStore>((ref) => MockStore());

/// Item identifiers whose GS1 container (AI 91) is not part of the item
/// code. The legacy app loads this at login (`Info_GetIdentifiersNoContainer`);
/// here it comes from the mock store.
final noContainerPrefixesProvider = Provider<List<String>>((ref) => ref.watch(mockStoreProvider).noContainerPrefixes);

final settingsRepositoryProvider =
    Provider<SettingsRepository>((ref) => PrefsSettingsRepository(ref.watch(sharedPreferencesProvider)));

final connectionRepositoryProvider = Provider<ConnectionRepository>((ref) => SimulatedConnectionRepository());

final authRepositoryProvider = Provider<AuthRepository>((ref) => MockAuthRepository());

final inventoryRepositoryProvider =
    Provider<InventoryRepository>((ref) => MockInventoryRepository(ref.watch(mockStoreProvider)));

final labelPrintRepositoryProvider = Provider<LabelPrintRepository>((ref) => MockLabelPrintRepository());

final purchaseOrderRepositoryProvider =
    Provider<PurchaseOrderRepository>((ref) => MockPurchaseOrderRepository(ref.watch(mockStoreProvider)));

final pickListRepositoryProvider =
    Provider<PickListRepository>((ref) => MockPickListRepository(ref.watch(mockStoreProvider)));

final deliveryRepositoryProvider =
    Provider<DeliveryRepository>((ref) => MockDeliveryRepository(ref.watch(mockStoreProvider)));

final transferRequestRepositoryProvider =
    Provider<TransferRequestRepository>((ref) => MockTransferRequestRepository(ref.watch(mockStoreProvider)));

final countingRepositoryProvider =
    Provider<CountingRepository>((ref) => MockCountingRepository(ref.watch(mockStoreProvider)));

final transactionRepositoryProvider =
    Provider<TransactionRepository>((ref) => MockTransactionRepository(ref.watch(mockStoreProvider)));

final activityRepositoryProvider =
    Provider<ActivityRepository>((ref) => MockActivityRepository(ref.watch(mockStoreProvider)));
