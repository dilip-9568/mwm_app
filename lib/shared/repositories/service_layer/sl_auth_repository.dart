import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utilities/sap_trace.dart';
import '../../models/app_settings.dart';
import '../../models/documents.dart';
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
      // A superuser may post everything; for others SAP says which documents
      // they may add, so the menus they may not use are hidden.
      final denied = profile.superuser ? const <SapObject>{} : await deniedPostings(client, profile.userCode);
      final canReadStock = profile.superuser || await mayRunQueries(client);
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
        deniedPostings: denied,
        canReadStock: canReadStock,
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

  /// Service Layer entity of each document a menu posts.
  static const postingEntities = {
    SapObject.goodsReceipt: 'InventoryGenEntries',
    SapObject.goodsReceiptPo: 'PurchaseDeliveryNotes',
    SapObject.pickList: 'PickLists',
    SapObject.delivery: 'DeliveryNotes',
    SapObject.goodsIssue: 'InventoryGenExits',
    SapObject.stockTransfer: 'StockTransfers',
    SapObject.transferRequest: 'InventoryTransferRequests',
    SapObject.inventoryCounting: 'InventoryCountings',
  };

  /// SAP's permission ID (Permissions List in the SDK help) of the documents
  /// Service Layer adds whatever the user's authorization is. For the other
  /// documents SAP itself refuses a user who may not add them.
  static const permissionIds = {
    SapObject.goodsReceipt: 93,
    SapObject.goodsIssue: 94,
  };

  /// Whether SAP's answer [e] to the test document means the user may not
  /// add it: only -6006 ("Modifying this object is not permitted") and
  /// -3000 ("does not have permission to use this object") do. SAP answers
  /// a test Goods Receipt/Issue with -1 "Failed to initialize object data"
  /// whatever the user's rights (seen on SBODEMO 2026-12-21 for a user with
  /// Full Authorisation, empty or with a line), so -1 says nothing and the
  /// menu stays.
  static bool refusesAdd(SapException? e) => e != null && (e.code == -6006 || e.code == -3000);

  /// The documents the signed-in user [userCode] may not post, found three
  /// ways (nothing is saved):
  /// - the authorization itself for [permissionIds]: Read Only or No
  ///   Authorisation. Needed because Service Layer answers the two checks
  ///   below for a Read Only user on Goods Receipt or Goods Issue as for one
  ///   with Full Authorisation (SBODEMO, 2026-12-30);
  /// - a read of the document type that SAP refuses (-3000): the user has
  ///   No Authorisation on it. Needed because Service Layer does not always
  ///   refuse the posting itself: on SBODEMO (2026-12-21) it refused reading
  ///   Goods Receipts to a user with No Authorisation on them but accepted a
  ///   Goods Receipt from that user;
  /// - a test document SAP refuses ([ServiceLayerClient.probeAdd],
  ///   [refusesAdd]), e.g. a Stock Transfer for a Read Only user.
  ///
  /// What SAP does not answer hides nothing.
  static Future<Set<SapObject>> deniedPostings(ServiceLayerClient client, String userCode) async {
    final objects = postingEntities.keys.toList();
    final rights = {for (final e in permissionIds.entries) e.key: await _right(client, userCode, e.value)};
    // 2 = Read Only, 3 = No Authorisation.
    final denied = {for (final e in rights.entries) if (e.value == 2 || e.value == 3) e.key};
    try {
      final reads = await client.batchGetAllowed([for (final o in objects) ('${postingEntities[o]}/\$count', null)]);
      final adds = await client.probeAdd([for (final o in objects) postingEntities[o]!]);
      for (final (i, o) in objects.indexed) {
        final entity = postingEntities[o]!;
        final e = adds[i];
        final readRefused = reads[i] == null;
        if (readRefused || refusesAdd(e)) denied.add(o);
        SapTrace.event('PERMS', '$entity ${denied.contains(o) ? 'denied' : 'allowed'} '
            '(read ${readRefused ? 'refused' : 'OK'}; '
            'test post ${e == null ? 'passed' : 'SAP ${e.code}: ${SapTrace.oneLine(e.message)}'}'
            '${permissionIds.containsKey(o) ? '; right ${rights[o] ?? 'unknown'}' : ''})');
      }
      return denied;
    } on SapException catch (e) {
      // Lost connection: sign-in fails as it would on the next read.
      if (e.failure != null) rethrow;
      SapTrace.event('PERMS', 'check failed, denied by right only: ${[for (final o in denied) o.name]} '
          '(${SapTrace.oneLine(e.message)})');
      return denied;
    }
  }

  /// [ServiceLayerClient.systemPermission], or null when SAP does not tell:
  /// the other checks of [deniedPostings] then decide alone.
  static Future<int?> _right(ServiceLayerClient client, String userCode, int permissionId) async {
    try {
      return await client.systemPermission(userCode, permissionId);
    } on SapException catch (e) {
      if (e.failure != null) rethrow;
      SapTrace.event('PERMS', 'right $permissionId unknown (SAP ${e.code}: ${SapTrace.oneLine(e.message)})');
      return null;
    }
  }

  /// Whether SAP lets the user run the app's saved queries (authorization
  /// "Service Layer SQL Query"): runs one that matches no warehouse.
  /// Without it SAP answers -6006 naming an unrelated object ("- Pick List").
  static Future<bool> mayRunQueries(ServiceLayerClient client) async {
    try {
      await client.sql(SlQueries.onHand, const {'whs': '~'});
      SapTrace.event('PERMS', 'saved queries allowed');
      return true;
    } on SapException catch (e) {
      if (e.failure != null) rethrow;
      SapTrace.event('PERMS', 'saved queries ${e.notPermitted ? 'denied' : 'unknown'} '
          '(SAP ${e.code}: ${SapTrace.oneLine(e.message)})');
      return !e.notPermitted;
    }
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
