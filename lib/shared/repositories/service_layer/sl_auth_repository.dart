import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/app_settings.dart';
import '../../models/user.dart';
import '../auth_repository.dart';
import '../settings_repository.dart';
import 'service_layer_client.dart';
import 'sl_queries.dart';
import 'sl_session.dart';

typedef _Profile = ({
  String userCode,
  String userName,
  bool superuser,
  String companyName,
  String country,
  String defaultWarehouse,
});

/// Signs in to SAP Business One Service Layer.
class SlAuthRepository implements AuthRepository {
  SlAuthRepository(this._ref, this._settings);

  final Ref _ref;
  final AppSettings _settings;

  /// Service Layer cannot list company databases before login, so they
  /// come from the device settings.
  @override
  Future<List<Company>> companies() async => [
        for (final db in _settings.companyDbs) Company(dbName: db, name: db, country: ''),
      ];

  @override
  Future<Session> signIn({
    required Company company,
    required String username,
    required String password,
    void Function()? onLoadingCache,
  }) async {
    final client = ServiceLayerClient(baseUrl: _settings.serviceUrl, trustSelfSigned: _settings.trustServerCertificate);
    try {
      await client.login(companyDb: company.dbName, user: username.trim(), password: password);
      // Lets an authorized user create the app's saved queries, so users
      // without "Modify SQL Queries in Service Layer" find them in place.
      await client.ensureQueries(SlQueries.all);
      // Users keep "Disable DI API Permission Check" at No Authorization, so
      // that Service Layer applies their SAP authorizations (e.g. who may
      // post a Goods Receipt). Reads the user may not do are skipped.
      final profile = await _profile(client, username.trim());
      // Read while the login button shows progress, so the menu opens ready.
      onLoadingCache?.call();
      final sl = await SlSession.open(client, companyDb: company.dbName);
      final session = Session(
        user: UserProfile(
          userCode: profile.userCode,
          displayName: profile.userName,
          role: profile.superuser ? 'Superuser' : 'User',
          defaultWarehouse: profile.defaultWarehouse,
          shiftName: '',
          shiftStart: 0,
          shiftEnd: 0,
        ),
        company: Company(
          dbName: company.dbName,
          name: profile.companyName.isEmpty ? company.dbName : profile.companyName,
          country: profile.country,
        ),
        startedAt: DateTime.now(),
      );
      _ref.read(slSessionProvider.notifier).start(sl);
      return session;
    } on SapException catch (e) {
      client.close();
      if (e.unreachable) throw AuthException(AuthError.unreachable, e.message);
      if (e.status == 401 && e.message == 'Login failed') throw const AuthException(AuthError.invalidCredentials);
      throw AuthException(AuthError.server, e.message);
    }
  }

  /// The signed-in user's details, each read only when SAP allows it.
  ///
  /// Checked on 10.0 FP 2111 with a user without authorizations:
  /// `UsersService_GetCurrentUser` is refused (-6006) unless the user may
  /// read Users, and so are `Users` and `EmployeesInfo` (-3000); saved
  /// queries may not read OUSR at all. Such a user is shown by user name.
  /// Company Details and General Settings are open to every user.
  static Future<_Profile> _profile(ServiceLayerClient client, String username) async {
    final [user, info, admin] = await Future.wait([
      _optional(() => client.get('UsersService_GetCurrentUser')),
      _optional(() => client.post('CompanyService_GetCompanyInfo', const {})),
      _optional(() => client.post('CompanyService_GetAdminInfo', const {})),
    ]);
    String text(Object? v) => v == null ? '' : '$v'.trim();
    String first(List<Object?> values) => values.map(text).firstWhere((s) => s.isNotEmpty, orElse: () => '');
    return (
      userCode: first([user['UserCode'], username]),
      userName: first([user['UserName'], username]),
      superuser: user['Superuser'] == 'tYES',
      companyName: text(info['CompanyName']),
      country: text(admin['Country']),
      defaultWarehouse: text(admin['DefaultWarehouse']),
    );
  }

  /// [read]'s reply, or an empty object when SAP refuses it (e.g. missing
  /// authorization). An unreachable server still fails the sign-in.
  static Future<Json> _optional(Future<Json> Function() read) async {
    try {
      return await read();
    } on SapException catch (e) {
      if (e.unreachable) rethrow;
      return const {};
    }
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
