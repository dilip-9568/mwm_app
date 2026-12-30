import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/session_controller.dart';
import '../state/settings_controller.dart';
import 'auth_repository.dart';
import 'dashboard_repository.dart';
import 'document_repositories.dart';
import 'inventory_repository.dart';
import 'label_print_repository.dart';
import 'service_layer/local_activity_repository.dart';
import 'service_layer/service_layer_client.dart';
import 'service_layer/sl_auth_repository.dart';
import 'service_layer/sl_document_repositories.dart';
import 'service_layer/sl_inventory_repository.dart';
import 'service_layer/sl_session.dart';
import 'settings_repository.dart';

// ============================================================================
// Data layer injection point.
//
// Every screen depends only on the repository interfaces below; they are
// backed by the signed-in SAP Business One Service Layer session
// ([slSessionProvider]). Reading one while signed out is an error, which
// data providers surface as an error state.
// ============================================================================

SlSession _live(Ref ref) =>
    ref.watch(slSessionProvider) ?? (throw const SapException('Not signed in to SAP Business One.'));

final settingsRepositoryProvider =
    Provider<SettingsRepository>((ref) => PrefsSettingsRepository(ref.watch(sharedPreferencesProvider)));

final connectionRepositoryProvider = Provider<ConnectionRepository>(
  (ref) => SlConnectionRepository(ref.watch(settingsProvider.select((s) => s.trustServerCertificate))),
);

final authRepositoryProvider = Provider<AuthRepository>((ref) => SlAuthRepository(ref, ref.watch(settingsProvider)));

final _slInventoryProvider = Provider<SlInventoryRepository>((ref) => SlInventoryRepository(_live(ref)));

final _activityLogProvider = Provider<LocalActivityRepository>((ref) {
  final user = ref.watch(sessionProvider)?.user;
  return LocalActivityRepository(
    ref.watch(sharedPreferencesProvider),
    companyDb: _live(ref).companyDb,
    userCode: user?.userCode ?? '',
    userName: user?.displayName ?? '',
  );
});

T _sl<T>(Ref ref, T Function(SlSession s, LocalActivityRepository a, SlInventoryRepository i) create) =>
    create(_live(ref), ref.watch(_activityLogProvider), ref.watch(_slInventoryProvider));

final inventoryRepositoryProvider = Provider<InventoryRepository>((ref) => ref.watch(_slInventoryProvider));

/// Labels go from the device straight to the printer, not through SAP.
final labelPrintRepositoryProvider = Provider<LabelPrintRepository>((ref) => const NetworkLabelPrintRepository());

final purchaseOrderRepositoryProvider =
    Provider<PurchaseOrderRepository>((ref) => _sl(ref, SlPurchaseOrderRepository.new));

final pickListRepositoryProvider = Provider<PickListRepository>((ref) => _sl(ref, SlPickListRepository.new));

final deliveryRepositoryProvider = Provider<DeliveryRepository>((ref) => _sl(ref, SlDeliveryRepository.new));

final pickedTransferRepositoryProvider =
    Provider<PickedTransferRepository>((ref) => _sl(ref, SlPickedTransferRepository.new));

final transferRequestRepositoryProvider =
    Provider<TransferRequestRepository>((ref) => _sl(ref, SlTransferRequestRepository.new));

final countingRepositoryProvider = Provider<CountingRepository>((ref) => _sl(ref, SlCountingRepository.new));

final transactionRepositoryProvider =
    Provider<TransactionRepository>((ref) => _sl(ref, SlTransactionRepository.new));

final dashboardRepositoryProvider =
    Provider<DashboardRepository>((ref) => SlDashboardRepository(_live(ref), ref.watch(_slInventoryProvider)));

final activityRepositoryProvider = Provider<ActivityRepository>((ref) => ref.watch(_activityLogProvider));
