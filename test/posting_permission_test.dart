import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/app/modules.dart';
import 'package:mwm_app/app/theme/app_theme.dart';
import 'package:mwm_app/core/scanner/scan_feedback.dart';
import 'package:mwm_app/core/widgets/posting.dart';
import 'package:mwm_app/l10n/app_localizations.dart';
import 'package:mwm_app/shared/models/documents.dart';
import 'package:mwm_app/shared/models/transaction.dart';
import 'package:mwm_app/shared/repositories/service_layer/sl_auth_repository.dart';
import 'package:mwm_app/shared/state/session_controller.dart';

import 'support/signed_in.dart';

/// What a user may not post is stopped in every module, not only in the
/// one it was reported for.
void main() {
  final posting = [for (final m in AppModule.values) if (m.object != null) m];

  test('sign-in asks SAP about the document of every module that posts', () {
    expect(SlAuthRepository.postingEntities.keys.toSet(), {for (final m in posting) m.object});
  });

  for (final m in posting) {
    test('${m.name}: hidden from a user who may not post it, shown to others', () {
      expect(m.allowed(signedIn({m.object!})), isFalse);
      expect(m.allowed(signedIn({for (final o in SapObject.values) if (o != m.object) o})), isTrue);
    });
  }

  for (final object in SlAuthRepository.postingEntities.keys) {
    for (final denied in [true, false]) {
      testWidgets('${object.name}: ${denied ? 'nothing is sent to SAP without the right' : 'posted with the right'}',
          (tester) async {
        var posts = 0;
        await tester.pumpWidget(ProviderScope(
          overrides: [
            scanFeedbackProvider.overrideWithValue(const ScanFeedback(haptics: false, sound: false)),
            sessionProvider.overrideWith(() => SignedIn(denied ? {object} : const {})),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => showTransactionReview(
                  context,
                  TransactionReviewPage(
                    title: 'Review',
                    object: object,
                    issues: const [],
                    lines: const [],
                    postLabel: 'Save',
                    onPost: () async {
                      posts++;
                      return PostingResult(
                          object: object, docNum: 7, postedAt: DateTime(2026), lineCount: 1, quantity: 1);
                    },
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ));
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save').last);
        await tester.pumpAndSettle();

        expect(posts, denied ? 0 : 1);
        expect(find.text('No permission in SAP'), denied ? findsOneWidget : findsNothing);
        await tester.pump(const Duration(seconds: 6));
        await tester.pumpAndSettle();
      });
    }
  }
}
