import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/shared/models/documents.dart';
import 'package:mwm_app/shared/models/transaction.dart';
import 'package:mwm_app/shared/repositories/service_layer/local_activity_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

PostingResult _posting(int docNum) => PostingResult(
      object: SapObject.goodsReceipt,
      docNum: docNum,
      postedAt: DateTime(2026, 12, 21),
      lineCount: 1,
      quantity: 1,
      summary: 'MGS',
    );

void main() {
  test('each user sees only their own postings; the device log keeps all', () async {
    // An entry saved before user codes were recorded, by "manager".
    SharedPreferences.setMockInitialValues({
      'cit_mwm.activity.v1.SBODEMO': jsonEncode([
        {'id': 'old', 'obj': 59, 'doc': 1, 'ts': '2026-12-20T10:00:00.000', 'lines': 1, 'qty': 1.0,
          'summary': 'old', 'user': 'manager'},
      ]),
    });
    final prefs = await SharedPreferences.getInstance();
    LocalActivityRepository as(String code, String name) =>
        LocalActivityRepository(prefs, companyDb: 'SBODEMO', userCode: code, userName: name);

    await as('manager', 'manager').record(_posting(2), 'manager');
    await as('mwmtest', 'mwmtest').record(_posting(3), 'mwmtest');

    expect([for (final e in await as('manager', 'manager').recent()) e.docNum], [2, 1]);
    // User codes match whatever case the user typed at sign-in.
    expect([for (final e in await as('MWMTEST', 'MWMTEST').recent()) e.docNum], [3]);
    expect([for (final e in await as('mwmtest', 'mwmtest').deviceLog()) e.docNum], [3, 2, 1]);
  });
}
