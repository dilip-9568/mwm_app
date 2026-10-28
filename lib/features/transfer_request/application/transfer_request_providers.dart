import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/models/documents.dart';
import '../../../shared/repositories/providers.dart';
import '../../../shared/state/data_providers.dart';

final transferRequestsProvider = FutureProvider.autoDispose<List<TransferRequest>>((ref) {
  ref.watch(dataRevisionProvider);
  return ref.watch(transferRequestRepositoryProvider).requests();
});
