import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/constants/app_info.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/widgets/brand_logo.dart';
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
  bool _obscure = true;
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
      context.go('/home');
    } else {
      HapticFeedback.heavyImpact();
      _password.clear();
      _passwordFocus.requestFocus();
    }
  }

  Future<void> _demo() async {
    if (_company == null) return;
    final ok = await ref.read(loginControllerProvider.notifier).demoAccess(_company!);
    if (ok && mounted) context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final state = ref.watch(loginControllerProvider);
    final settings = ref.watch(settingsProvider);
    final companies = ref.watch(companiesProvider);
    final busy = state.busy || state.demoBusy;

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
                obscureText: _obscure,
                autofillHints: const [AutofillHints.password],
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: l.password,
                  prefixIcon: const Icon(Icons.lock_rounded, size: 20),
                  suffixIcon: IconButton(
                    tooltip: _obscure ? l.showPassword : l.hidePassword,
                    icon: Icon(_obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded, size: 20),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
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
                            Text(l.signingIn),
                          ],
                        )
                      : Text(l.signIn, key: const ValueKey('idle')),
                ),
              ),
              const SizedBox(height: AppSpace.md),
              Row(
                children: [
                  const Expanded(child: Divider()),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
                    child: Text(l.or, style: context.text.bodySmall),
                  ),
                  const Expanded(child: Divider()),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              OutlinedButton(
                onPressed: busy ? null : _demo,
                child: state.demoBusy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.play_circle_outline_rounded, size: 20),
                          const SizedBox(width: AppSpace.xs),
                          Text(l.demoAccess),
                          const SizedBox(width: AppSpace.xs),
                          const DemoBadge(),
                        ],
                      ),
              ),
              const SizedBox(height: AppSpace.sm),
              Text(
                l.demoCredentialsHint(AppInfo.demoUser, AppInfo.demoPassword),
                textAlign: TextAlign.center,
                style: context.text.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );

    return Scaffold(
      body: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 280,
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [p.heroStart, p.heroEnd],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpace.md),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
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
                      const SizedBox(height: AppSpace.xl),
                      card,
                      const SizedBox(height: AppSpace.md),
                      _ServerFooter(host: settings.serverHost, server: settings.sapServer),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ServerFooter extends StatelessWidget {
  const _ServerFooter({required this.host, required this.server});
  final String host;
  final String server;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.md),
      onTap: () => context.push('/settings'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.xs),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(width: 7, height: 7, decoration: BoxDecoration(color: p.warning, shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    '$host · $server',
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(fontFamily: 'monospace'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '${context.l10n.offlineDemoMode} · v${AppInfo.version}',
              style: context.text.bodySmall?.copyWith(color: p.textTertiary, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}
