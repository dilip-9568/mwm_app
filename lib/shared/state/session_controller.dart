import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/user.dart';
import '../repositories/providers.dart';

/// The signed-in session, or null when signed out.
class SessionController extends Notifier<Session?> {
  @override
  Session? build() => null;

  void start(Session session) => state = session;

  Future<void> signOut() async {
    await ref.read(authRepositoryProvider).signOut();
    state = null;
  }
}

final sessionProvider = NotifierProvider<SessionController, Session?>(SessionController.new);

/// Display name for activity logs and postings.
final currentUserNameProvider = Provider<String>(
  (ref) => ref.watch(sessionProvider)?.user.displayName ?? 'Demo user',
);
