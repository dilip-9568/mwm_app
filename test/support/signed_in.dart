import 'package:mwm_app/shared/models/documents.dart';
import 'package:mwm_app/shared/models/user.dart';
import 'package:mwm_app/shared/state/session_controller.dart';

/// The session of a user who may not post [denied].
Session signedIn(Set<SapObject> denied) => Session(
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
    );

/// Stands in for the session controller with [signedIn].
class SignedIn extends SessionController {
  SignedIn(this.denied);
  final Set<SapObject> denied;

  @override
  Session build() => signedIn(denied);
}
