import '../../../core/mock_data/seed_data.dart';
import '../../../core/utilities/simulated_latency.dart';
import '../../models/user.dart';
import '../auth_repository.dart';

/// Offline demo authentication. No credentials leave the device.
class MockAuthRepository implements AuthRepository {
  @override
  Future<List<Company>> companies() => simulate(() => seedCompanies, ms: 200);

  @override
  Future<Session> signIn({required Company company, required String username, required String password}) =>
      simulate(() {
        for (final u in seedUsers) {
          if (u.username == username.trim().toLowerCase() && u.password == password) {
            return Session(user: u.profile, company: company, startedAt: DateTime.now());
          }
        }
        throw const AuthException(AuthError.invalidCredentials);
      }, ms: 900);

  @override
  Future<Session> demoAccess(Company company) => simulate(
        () => Session(user: seedUsers.first.profile, company: company, startedAt: DateTime.now()),
        ms: 700,
      );

  @override
  Future<void> signOut() => simulate(() {}, ms: 150);
}
