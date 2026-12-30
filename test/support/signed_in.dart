import 'package:mwm_app/shared/models/documents.dart';
import 'package:mwm_app/shared/models/user.dart';
import 'package:mwm_app/shared/state/session_controller.dart';

/// The session of a user who may not post [denied], nor read stock without
/// [canReadStock].
Session signedIn(Set<SapObject> denied, {bool canReadStock = true}) => Session(
      user: const UserProfile(
        userCode: 'whs1',
        displayName: 'whs1',
        role: 'User',
        defaultWarehouse: 'MGS',
        shiftName: '',
        shiftStart: 0,
        shiftEnd: 0,
      ),
      company: const Company(dbName: 'SBODEMO', name: 'SBODEMO', country: 'GB'),
      startedAt: DateTime(2026),
      deniedPostings: denied,
      canReadStock: canReadStock,
    );

/// Stands in for the session controller with [signedIn].
class SignedIn extends SessionController {
  SignedIn(this.denied, {this.canReadStock = true});
  final Set<SapObject> denied;
  final bool canReadStock;

  @override
  Session build() => signedIn(denied, canReadStock: canReadStock);
}
