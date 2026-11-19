import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/models/user.dart';
import '../../../shared/repositories/auth_repository.dart';
import '../../../shared/repositories/providers.dart';
import '../../../shared/state/session_controller.dart';
import '../../../shared/state/settings_controller.dart';

@immutable
class LoginState {
  const LoginState({this.busy = false, this.demoBusy = false, this.error, this.message});
  final bool busy;
  final bool demoBusy;
  final AuthError? error;

  /// SAP's error text for [AuthError.server] / [AuthError.unreachable].
  final String? message;
}

class LoginController extends Notifier<LoginState> {
  @override
  LoginState build() => const LoginState();

  Future<bool> signIn({
    required Company company,
    required String username,
    required String password,
    required bool remember,
  }) async {
    state = const LoginState(busy: true);
    try {
      final session = await ref
          .read(authRepositoryProvider)
          .signIn(company: company, username: username, password: password);
      await _remember(remember, username, company);
      ref.read(sessionProvider.notifier).start(session);
      state = const LoginState();
      return true;
    } on AuthException catch (e) {
      state = LoginState(error: e.error, message: e.message);
      return false;
    }
  }

  Future<bool> demoAccess(Company company) async {
    state = const LoginState(demoBusy: true);
    final session = await ref.read(authRepositoryProvider).demoAccess(company);
    ref.read(sessionProvider.notifier).start(session);
    state = const LoginState();
    return true;
  }

  void clearError() {
    if (state.error != null) state = const LoginState();
  }

  /// Only the user name and company are remembered; never the password.
  Future<void> _remember(bool remember, String username, Company company) {
    final settings = ref.read(settingsProvider);
    final next = remember
        ? settings.copyWith(rememberedUser: username.trim(), rememberedCompany: company.dbName)
        : settings.copyWith(clearRemembered: true);
    return ref.read(settingsProvider.notifier).update(next);
  }
}

final loginControllerProvider = NotifierProvider.autoDispose<LoginController, LoginState>(LoginController.new);

final companiesProvider = FutureProvider<List<Company>>((ref) => ref.watch(authRepositoryProvider).companies());
