import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/constants/app_info.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/widgets/brand_logo.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../shared/models/user.dart';
import '../../../shared/state/settings_controller.dart';
import '../../../shared/repositories/auth_repository.dart';
import '../application/login_controller.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _form = GlobalKey<FormState>();
  late final _user = TextEditingController(text: ref.read(settingsProvider).rememberedUser ?? '');
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();
  late bool _remember = ref.read(settingsProvider).rememberedUser != null;
  Company? _company;

  @override
  void dispose() {
    _user.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (!_form.currentState!.validate() || _company == null) return;
    FocusScope.of(context).unfocus();
    final ok = await ref.read(loginControllerProvider.notifier).signIn(
          company: _company!,
          username: _user.text,
          password: _password.text,
          remember: _remember,
        );
    if (!mounted) return;
    if (ok) {
      HapticFeedback.lightImpact();
      // Replaces the "loading cache data" toast for a moment.
      showToast(context, context.l10n.cacheDataLoaded,
          tone: Tone.success, icon: Icons.storage_rounded, duration: const Duration(seconds: 4));
      context.go('/home');
    } else {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      HapticFeedback.heavyImpact();
      _password.clear();
      _passwordFocus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final state = ref.watch(loginControllerProvider);
    final settings = ref.watch(settingsProvider);
    final companies = ref.watch(companiesProvider);
    final busy = state.busy;
    // As the old app did: say that the cache is loading, so nobody starts
    // working before the menu opens.
    ref.listen(loginControllerProvider.select((s) => s.loadingCache), (was, now) {
      if (now && was != true) {
        showToast(context, l.loadingCacheData, icon: Icons.downloading_rounded, duration: const Duration(seconds: 30));
      }
    });

    // The list is re-fetched whenever settings change; keep the selection
    // only while its database is still offered.
    companies.whenData((list) {
      if (list.isEmpty) {
        _company = null;
      } else if (!list.contains(_company)) {
        _company = list.firstWhere((c) => c.dbName == settings.rememberedCompany, orElse: () => list.first);
      }
    });

    final card = AppCard(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Form(
        key: _form,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.signInTitle, style: context.text.headlineSmall),
              const SizedBox(height: 2),
              Text(l.signInSubtitle, style: context.text.bodySmall),
              const SizedBox(height: AppSpace.lg),
              companies.when(
                data: (list) => DropdownButtonFormField<Company>(
                  // initialValue is only read once; a new key re-seeds it
                  // when the offered databases change.
                  key: ValueKey(list.map((c) => c.dbName).join('|')),
                  initialValue: _company,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l.company, prefixIcon: const Icon(Icons.apartment_rounded, size: 20)),
                  items: [
                    for (final c in list)
                      DropdownMenuItem(
                        value: c,
                        child: Text('${c.name} · ${c.dbName}', overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: busy ? null : (c) => setState(() => _company = c),
                ),
                loading: () => const LinearProgressIndicator(),
                error: (_, _) => Text(l.errorTitle),
              ),
              const SizedBox(height: AppSpace.sm),
              TextFormField(
                controller: _user,
                enabled: !busy,
                autofillHints: const [AutofillHints.username],
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(labelText: l.username, prefixIcon: const Icon(Icons.person_rounded, size: 20)),
                validator: (v) => (v == null || v.trim().isEmpty) ? l.fieldRequired : null,
                onChanged: (_) => ref.read(loginControllerProvider.notifier).clearError(),
                onFieldSubmitted: (_) => _passwordFocus.requestFocus(),
              ),
              const SizedBox(height: AppSpace.sm),
              TextFormField(
                controller: _password,
                focusNode: _passwordFocus,
                enabled: !busy,
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(labelText: l.password, prefixIcon: const Icon(Icons.lock_rounded, size: 20)),
                validator: (v) => (v == null || v.isEmpty) ? l.fieldRequired : null,
                onChanged: (_) => ref.read(loginControllerProvider.notifier).clearError(),
                onFieldSubmitted: (_) => _signIn(),
              ),
              AnimatedSize(
                duration: AppDurations.base,
                child: state.error == null
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: const EdgeInsets.only(top: AppSpace.sm),
                        child: InfoBanner(
                          message: switch (state.error!) {
                            AuthError.invalidCredentials => l.invalidCredentials,
                            AuthError.unreachable => l.sapUnreachable(state.message ?? ''),
                            AuthError.server => l.sapLoginFailed(state.message ?? ''),
                          },
                          tone: Tone.danger,
                        ),
                      ),
              ),
              const SizedBox(height: AppSpace.xs),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l.rememberMe, style: context.text.bodyMedium),
                subtitle: Text(l.rememberMeHint, style: context.text.bodySmall),
                value: _remember,
                onChanged: busy ? null : (v) => setState(() => _remember = v),
              ),
              const SizedBox(height: AppSpace.sm),
              FilledButton(
                onPressed: busy ? null : _signIn,
                child: AnimatedSwitcher(
                  duration: AppDurations.fast,
                  child: state.busy
                      ? Row(
                          key: const ValueKey('busy'),
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: p.textTertiary),
                            ),
                            const SizedBox(width: AppSpace.sm),
                            Text(state.loadingCache ? l.loadingCacheData : l.signingIn),
                          ],
                        )
                      : Text(l.signIn, key: const ValueKey('idle')),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    // The header band only wraps the logo row; the card overlaps its lower edge.
    const overlap = 28.0;
    Widget column(Widget child) => Center(
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: child),
        );

    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [p.heroStart, p.heroEnd],
                ),
              ),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpace.md,
                  MediaQuery.paddingOf(context).top + AppSpace.md,
                  AppSpace.md,
                  AppSpace.lg + overlap,
                ),
                child: column(
                  Row(
                    children: [
                      const BrandLogo(size: 44),
                      const SizedBox(width: AppSpace.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(AppInfo.appName, style: context.text.titleMedium?.copyWith(color: Colors.white)),
                            Text('SAP Business One', style: context.text.bodySmall?.copyWith(color: Colors.white60)),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: l.settingsTitle,
                        onPressed: () => context.push('/settings'),
                        icon: const Icon(Icons.settings_rounded, color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Transform.translate(
              offset: const Offset(0, -overlap),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
                child: column(card),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
