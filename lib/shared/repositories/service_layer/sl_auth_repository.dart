import 'dart:convert';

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
      final denied = profile.superuser ? const <SapObject>{} : await deniedPostings(client);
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

  /// Documents whose test document says nothing about the user's right to
  /// add them (see [refuses]): a test change of an existing one is asked
  /// too.
  static const _askedByChange = {SapObject.goodsReceipt, SapObject.goodsIssue};

  /// Whether SAP's answer [e] to a test document or test change means the
  /// user may not post: only -6006 ("Modifying this object is not
  /// permitted") and -3000 ("does not have permission to use this object")
  /// do. A test Goods Receipt/Issue never gets those: SAP answers -1
  /// "Failed to initialize object data" when the user lacks some other
  /// right, and otherwise that the document has no items, even to a user
  /// with No Authorisation on it (SBODEMO, 2026-12-21).
  static bool refuses(SapException? e) => e != null && (e.code == -6006 || e.code == -3000);

  /// The documents the signed-in user may not post, found three ways
  /// (nothing is saved):
  /// - a read of the document type that SAP refuses (-3000): the user has
  ///   No Authorisation on it. Needed because Service Layer does not always
  ///   refuse the posting itself: on SBODEMO (2026-12-21) it refused reading
  ///   Goods Receipts to a user with No Authorisation on them but accepted a
  ///   Goods Receipt from that user;
  /// - a test document SAP refuses ([ServiceLayerClient.probeAdd],
  ///   [refuses]), e.g. a Stock Transfer for a Read Only user;
  /// - for a Goods Receipt/Issue, a test change of an existing one that SAP
  ///   refuses ([_testChanges]), meant for Read Only users.
  /// If the check itself fails, nothing is hidden.
  static Future<Set<SapObject>> deniedPostings(ServiceLayerClient client) async {
    final objects = postingEntities.keys.toList();
    try {
      final reads = await client.batchGetAllowed([for (final o in objects) ('${postingEntities[o]}/\$count', null)]);
      final adds = await client.probeAdd([for (final o in objects) postingEntities[o]!]);
      final denied = {
        for (final (i, o) in objects.indexed)
          if (reads[i] == null || refuses(adds[i])) o,
      };
      final changes = await _testChanges(client, _askedByChange.difference(denied));
      denied.addAll([for (final MapEntry(key: o, value: c) in changes.entries) if (c.refused) o]);
      for (final (i, o) in objects.indexed) {
        final change = changes[o];
        SapTrace.event('PERMS', '${postingEntities[o]} ${denied.contains(o) ? 'denied' : 'allowed'} '
            '(read ${reads[i] == null ? 'refused' : 'OK'}; test post ${_answer(adds[i])}'
            '${change == null ? '' : '; test change ${change.answer}'})');
      }
      return denied;
    } on SapException catch (e) {
      // Lost connection: sign-in fails as it would on the next read.
      if (e.failure != null) rethrow;
      SapTrace.event('PERMS', 'check failed, nothing hidden: ${SapTrace.oneLine(e.message)}');
      return const {};
    }
  }

  /// SAP's answer to a test change ([ServiceLayerClient.probeUpdate]) of the
  /// newest document of each of [objects]. A company without such a document
  /// has nothing to test with, and a check that fails says nothing: neither
  /// refuses the user, so the other checks still count.
  static Future<Map<SapObject, ({bool refused, String answer})>> _testChanges(
      ServiceLayerClient client, Set<SapObject> objects) async {
    if (objects.isEmpty) return const {};
    try {
      final newest = await client.batchGetAllowed([
        for (final o in objects)
          (postingEntities[o]!, {r'$select': 'DocEntry,Comments', r'$orderby': 'DocEntry desc', r'$top': '1'}),
      ]);
      final documents = <SapObject, (String, int, String)>{};
      for (final (i, o) in objects.indexed) {
        final reply = newest[i];
        final rows = reply == null ? null : (jsonDecode(reply) as Json)['value'] as List?;
        if (rows?.firstOrNull case {'DocEntry': final int docEntry} && final Map<String, Object?> doc) {
          documents[o] = (postingEntities[o]!, docEntry, '${doc['Comments'] ?? ''}');
        }
      }
      final answers = documents.isEmpty
          ? const <SapException?>[]
          : await client.probeUpdate(documents.values.toList());
      return {
        for (final o in objects) o: (refused: false, answer: 'skipped, no document to test with'),
        for (final (i, o) in documents.keys.indexed) o: (refused: refuses(answers[i]), answer: _answer(answers[i])),
      };
    } on SapException catch (e) {
      if (e.failure != null) rethrow;
      return {for (final o in objects) o: (refused: false, answer: 'failed, ${_answer(e)}')};
    } on FormatException catch (e) {
      return {for (final o in objects) o: (refused: false, answer: 'failed, ${SapTrace.oneLine(e.message)}')};
    }
  }

  static String _answer(SapException? e) =>
      e == null ? 'passed' : 'SAP ${e.code}: ${SapTrace.oneLine(e.message)}';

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
