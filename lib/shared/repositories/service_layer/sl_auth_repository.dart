import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/app_settings.dart';
import '../../models/user.dart';
import '../auth_repository.dart';
import '../mock/mock_auth_repository.dart';
import '../settings_repository.dart';
import 'service_layer_client.dart';
import 'sl_session.dart';

/// Signs in to SAP Business One Service Layer. Demo access still uses the
/// offline sample data ([MockAuthRepository]).
class SlAuthRepository implements AuthRepository {
  SlAuthRepository(this._ref, this._settings);

  final Ref _ref;
  final AppSettings _settings;
  final _demo = MockAuthRepository();

  /// Service Layer cannot list company databases before login, so they
  /// come from the device settings.
  @override
  Future<List<Company>> companies() async => [
        for (final db in _settings.companyDbs) Company(dbName: db, name: db, country: ''),
      ];

  @override
  Future<Session> signIn({required Company company, required String username, required String password}) async {
    final client = ServiceLayerClient(baseUrl: _settings.serviceUrl, trustSelfSigned: _settings.trustServerCertificate);
    try {
      await client.login(companyDb: company.dbName, user: username.trim(), password: password);
      final results = await Future.wait([
        client.get('UsersService_GetCurrentUser'),
        client.post('CompanyService_GetCompanyInfo', const {}),
        client.post('CompanyService_GetAdminInfo', const {}),
      ]);
      final [user, info, admin] = results;
      final session = Session(
        user: UserProfile(
          userCode: '${user['UserCode'] ?? username}',
          displayName: '${user['UserName'] ?? username}'.trim(),
          role: user['Superuser'] == 'tYES' ? 'Superuser' : 'User',
          defaultWarehouse: '${admin['DefaultWarehouse'] ?? ''}',
          shiftName: '',
          shiftStart: 0,
          shiftEnd: 0,
        ),
        company: Company(
          dbName: company.dbName,
          name: '${info['CompanyName'] ?? company.dbName}',
          country: '${admin['Country'] ?? ''}',
        ),
        startedAt: DateTime.now(),
      );
      _ref.read(slSessionProvider.notifier).start(SlSession(client, companyDb: company.dbName));
      return session;
    } on SapException catch (e) {
      client.close();
      if (e.unreachable) throw AuthException(AuthError.unreachable, e.message);
      if (e.status == 401 && e.message == 'Login failed') throw const AuthException(AuthError.invalidCredentials);
      throw AuthException(AuthError.server, e.message);
    }
  }

  @override
  Future<Session> demoAccess(Company company) async {
    await _ref.read(slSessionProvider.notifier).end();
    final s = await _demo.demoAccess(company);
    return Session(user: s.user, company: s.company, startedAt: s.startedAt, demo: true);
  }

  @override
  Future<void> signOut() => _ref.read(slSessionProvider.notifier).end();
}

/// Connection test against Service Layer (no login needed).
class SlConnectionRepository implements ConnectionRepository {
  SlConnectionRepository(this._trustSelfSigned);
  final bool _trustSelfSigned;

  @override
  Future<ConnectionCheck> test({required String host, required String url, required String sapServer}) async {
    final client = ServiceLayerClient(baseUrl: url.trim(), trustSelfSigned: _trustSelfSigned);
    try {
      final ms = await client.ping();
      return ConnectionCheck(success: true, latencyMs: ms, serviceVersion: 'Service Layer');
    } on SapException catch (e) {
      return ConnectionCheck(success: false, latencyMs: 0, error: e.message);
    } on Object catch (e) {
      return ConnectionCheck(success: false, latencyMs: 0, error: '$e');
    } finally {
      client.close();
    }
  }
}
