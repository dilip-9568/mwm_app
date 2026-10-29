import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/tokens.dart';
import '../../../core/constants/app_info.dart';
import '../../../core/scanner/barcode_parser.dart';
import '../../../core/scanner/scan_feedback.dart';
import '../../../core/scanner/scan_notice.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/utilities/labels.dart';
import '../../../core/widgets/brand_logo.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../core/widgets/workflow_scaffold.dart';
import '../../../shared/models/app_settings.dart';
import '../../../shared/repositories/providers.dart';
import '../../../shared/repositories/settings_repository.dart';
import '../../../shared/state/settings_controller.dart';

/// EWS server, scanner and app preferences. Also the first-run setup.
class ServerSettingsPage extends ConsumerStatefulWidget {
  const ServerSettingsPage({super.key, this.onboarding = false});
  final bool onboarding;

  @override
  ConsumerState<ServerSettingsPage> createState() => _ServerSettingsPageState();
}

class _ServerSettingsPageState extends ConsumerState<ServerSettingsPage> {
  final _form = GlobalKey<FormState>();
  late AppSettings _draft = ref.read(settingsProvider);
  late final _host = TextEditingController(text: _draft.serverHost);
  late final _url = TextEditingController(text: _draft.serviceUrl);
  late final _prefix = TextEditingController(text: _draft.barcodePrefix);
  late final _suffix = TextEditingController(text: _draft.barcodeSuffix);
  late final _fnc1 = TextEditingController(text: _draft.fnc1Replacement);
  late final _preview = TextEditingController(text: '${_draft.barcodePrefix}]C10104012345000054${_draft.fnc1Replacement.isEmpty ? BarcodeParser.gs : _draft.fnc1Replacement}10B2410-017');

  bool _testing = false;
  ConnectionCheck? _check;

  @override
  void dispose() {
    for (final c in [_host, _url, _prefix, _suffix, _fnc1, _preview]) {
      c.dispose();
    }
    super.dispose();
  }

  void _set(AppSettings Function(AppSettings) f) => setState(() => _draft = f(_draft));

  Future<void> _test() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _testing = true;
      _check = null;
    });
    final result = await ref
        .read(connectionRepositoryProvider)
        .test(host: _host.text, url: _url.text, sapServer: _draft.sapServer);
    if (!mounted) return;
    setState(() {
      _testing = false;
      _check = result;
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    await ref.read(settingsProvider.notifier).update(_draft.copyWith(
          configured: true,
          serverHost: _host.text.trim(),
          serviceUrl: _url.text.trim(),
          barcodePrefix: _prefix.text,
          barcodeSuffix: _suffix.text,
          fnc1Replacement: _fnc1.text,
        ));
    if (!mounted) return;
    showToast(context, context.l10n.settingsSaved, tone: Tone.success);
    if (widget.onboarding) {
      context.go('/login');
    } else if (context.canPop()) {
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final servers = ref.watch(connectionRepositoryProvider).sapServers();

    final body = Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.xs, AppSpace.md, AppSpace.xxl),
        children: [
          if (widget.onboarding) const _OnboardingHeader(),
          InfoBanner(
            title: l.demoModeTitle,
            message: l.demoConnectivityNote,
            tone: Tone.warning,
            icon: Icons.science_rounded,
          ),
          SectionHeader(title: l.settingsConnection, padding: _sectionPadding),
          AppCard(
            child: Column(
              children: [
                TextFormField(
                  controller: _host,
                  decoration: InputDecoration(labelText: l.serverHost, prefixIcon: const Icon(Icons.dns_rounded, size: 20)),
                  validator: (v) => (v == null || v.trim().isEmpty) ? l.fieldRequired : null,
                  onChanged: (_) => setState(() => _check = null),
                ),
                const SizedBox(height: AppSpace.sm),
                TextFormField(
                  controller: _url,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(labelText: l.serviceUrl, prefixIcon: const Icon(Icons.link_rounded, size: 20)),
                  validator: (v) {
                    final uri = Uri.tryParse(v?.trim() ?? '');
                    if (v == null || v.trim().isEmpty) return l.fieldRequired;
                    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https')) || uri.host.isEmpty) {
                      return l.invalidUrl;
                    }
                    return null;
                  },
                  onChanged: (_) => setState(() => _check = null),
                ),
                const SizedBox(height: AppSpace.sm),
                DropdownButtonFormField<String>(
                  initialValue: servers.contains(_draft.sapServer) ? _draft.sapServer : servers.first,
                  decoration: InputDecoration(labelText: l.sapServer, prefixIcon: const Icon(Icons.storage_rounded, size: 20)),
                  items: [for (final s in servers) DropdownMenuItem(value: s, child: Text(s))],
                  onChanged: (v) => _set((d) => d.copyWith(sapServer: v)),
                ),
                const SizedBox(height: AppSpace.md),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _testing ? null : _test,
                    icon: _testing
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.network_check_rounded, size: 20),
                    label: Text(_testing ? l.testingConnection : l.testConnection),
                  ),
                ),
                AnimatedSize(
                  duration: AppDurations.base,
                  child: _check == null ? const SizedBox(width: double.infinity) : _ConnectionResult(check: _check!),
                ),
              ],
            ),
          ),
          SectionHeader(title: l.settingsAppearance, padding: _sectionPadding),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.language, style: context.text.titleSmall),
                const SizedBox(height: AppSpace.xs),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: [
                      for (final c in const ['en', 'de', 'hu']) ButtonSegment(value: c, label: Text(languageName(c))),
                    ],
                    selected: {_draft.languageCode},
                    onSelectionChanged: (s) => _set((d) => d.copyWith(languageCode: s.first)),
                  ),
                ),
                const SizedBox(height: AppSpace.md),
                Text(l.theme, style: context.text.titleSmall),
                const SizedBox(height: AppSpace.xs),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<ThemeMode>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(value: ThemeMode.system, icon: const Icon(Icons.brightness_auto_rounded, size: 18), label: Text(l.themeSystem)),
                      ButtonSegment(value: ThemeMode.light, icon: const Icon(Icons.light_mode_rounded, size: 18), label: Text(l.themeLight)),
                      ButtonSegment(value: ThemeMode.dark, icon: const Icon(Icons.dark_mode_rounded, size: 18), label: Text(l.themeDark)),
                    ],
                    selected: {_draft.themeMode},
                    onSelectionChanged: (s) => _set((d) => d.copyWith(themeMode: s.first)),
                  ),
                ),
              ],
            ),
          ),
          SectionHeader(title: l.settingsScanner, padding: _sectionPadding),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
            child: Column(
              children: [
                RadioGroup<ScannerType>(
                  groupValue: _draft.scannerType,
                  onChanged: (v) => _set((d) => d.copyWith(scannerType: v)),
                  child: Column(
                    children: [
                      for (final t in ScannerType.values)
                        RadioListTile<ScannerType>(
                          value: t,
                          title: Row(
                            children: [
                              Flexible(child: Text(t.label(l))),
                              if (t == ScannerType.honeywell || t == ScannerType.zebra) ...[
                                const SizedBox(width: AppSpace.xs),
                                StatusBadge(label: l.integrationPending, tone: Tone.neutral),
                              ],
                            ],
                          ),
                          subtitle: Text(t.description(l)),
                        ),
                    ],
                  ),
                ),
                const Divider(indent: AppSpace.md, endIndent: AppSpace.md),
                SwitchListTile(
                  secondary: const Icon(Icons.volume_up_rounded),
                  title: Text(l.audibleFeedback),
                  value: _draft.audibleFeedback,
                  onChanged: (v) => _set((d) => d.copyWith(audibleFeedback: v)),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.vibration_rounded),
                  title: Text(l.hapticFeedback),
                  value: _draft.hapticFeedback,
                  onChanged: (v) => _set((d) => d.copyWith(hapticFeedback: v)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpace.md, 0, AppSpace.md, AppSpace.xs),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextButton.icon(
                          onPressed: () => ScanFeedback(haptics: _draft.hapticFeedback, sound: _draft.audibleFeedback)
                              .play(ScanTone.success),
                          icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                          label: Text(l.testSuccessFeedback),
                        ),
                      ),
                      Expanded(
                        child: TextButton.icon(
                          style: TextButton.styleFrom(foregroundColor: context.palette.danger),
                          onPressed: () => ScanFeedback(haptics: _draft.hapticFeedback, sound: _draft.audibleFeedback)
                              .play(ScanTone.error),
                          icon: const Icon(Icons.error_outline_rounded, size: 18),
                          label: Text(l.testErrorFeedback),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SectionHeader(title: l.settingsBarcode, padding: _sectionPadding),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _prefix,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(labelText: l.barcodePrefix),
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: TextFormField(
                        controller: _suffix,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(labelText: l.barcodeSuffix),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.sm),
                TextFormField(
                  controller: _fnc1,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(labelText: l.fnc1Replacement, helperText: l.fnc1Hint),
                ),
                const SizedBox(height: AppSpace.md),
                _ParserPreview(
                  controller: _preview,
                  parser: BarcodeParser(prefix: _prefix.text, suffix: _suffix.text, fnc1Replacement: _fnc1.text),
                  onChanged: () => setState(() {}),
                ),
              ],
            ),
          ),
          SectionHeader(title: l.settingsAbout, padding: _sectionPadding),
          AppCard(
            child: Column(
              children: [
                Row(
                  children: [
                    const BrandLogo(size: 40),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(AppInfo.appName, style: context.text.titleMedium),
                          Text('Collin IT', style: context.text.bodySmall),
                        ],
                      ),
                    ),
                    const DemoBadge(),
                  ],
                ),
                const SizedBox(height: AppSpace.sm),
                KeyValueRow(label: l.appVersion, value: '${AppInfo.version} (${AppInfo.build})'),
                KeyValueRow(label: l.serviceVersion, value: '${AppInfo.demoServiceVersion} · ${l.simulatedShort}'),
                const KeyValueRow(label: 'Package', value: AppInfo.packageId, mono: true),
                KeyValueRow(label: l.dataSource, value: l.dataSourceDemo),
              ],
            ),
          ),
        ],
      ),
    );

    return WorkflowScaffold(
      title: widget.onboarding ? l.setupTitle : l.settingsTitle,
      subtitle: widget.onboarding ? l.setupSubtitle : l.settingsSubtitle,
      body: body,
      bottomBar: BottomActionBar(
        child: Row(
          children: [
            if (!widget.onboarding) ...[
              Expanded(
                child: OutlinedButton(
                  onPressed: () => context.canPop() ? context.pop() : context.go('/login'),
                  child: Text(l.cancel),
                ),
              ),
              const SizedBox(width: AppSpace.sm),
            ],
            Expanded(
              flex: 2,
              child: FilledButton.icon(
                onPressed: _save,
                icon: Icon(widget.onboarding ? Icons.arrow_forward_rounded : Icons.save_rounded, size: 20),
                label: Text(widget.onboarding ? l.saveAndContinue : l.save),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static const _sectionPadding = EdgeInsets.fromLTRB(AppSpace.xxs, AppSpace.lg, AppSpace.xxs, AppSpace.xs);
}

class _OnboardingHeader extends StatelessWidget {
  const _OnboardingHeader();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.md, top: AppSpace.xs),
      child: Row(
        children: [
          const BrandLogo(size: 48),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.l10n.welcomeTitle, style: context.text.titleLarge),
                Text(context.l10n.welcomeSubtitle, style: context.text.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ConnectionResult extends StatelessWidget {
  const _ConnectionResult({required this.check});
  final ConnectionCheck check;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.sm),
      child: check.success
          ? Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpace.sm),
              decoration: BoxDecoration(
                color: p.successSoft,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: p.success.withValues(alpha: 0.25)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.check_circle_rounded, color: p.success, size: 18),
                      const SizedBox(width: AppSpace.xs),
                      Expanded(child: Text(l.simulatedResponseOk, style: context.text.titleSmall?.copyWith(color: p.success))),
                      const DemoBadge(),
                    ],
                  ),
                  const SizedBox(height: AppSpace.xs),
                  KeyValueRow(label: l.serviceVersion, value: check.serviceVersion ?? '-'),
                  KeyValueRow(label: 'SAP Business One', value: check.sapVersion ?? '-'),
                  KeyValueRow(label: l.latency, value: '${check.latencyMs} ms'),
                  const SizedBox(height: 2),
                  Text(l.noRequestMade, style: context.text.bodySmall),
                ],
              ),
            )
          : InfoBanner(
              title: l.simulatedResponseFail,
              message: l.simulatedResponseFailHint,
              tone: Tone.danger,
              icon: Icons.cloud_off_rounded,
            ),
    );
  }
}

class _ParserPreview extends StatelessWidget {
  const _ParserPreview({required this.controller, required this.parser, required this.onChanged});
  final TextEditingController controller;
  final BarcodeParser parser;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final parsed = parser.parse(controller.text);
    return Container(
      padding: const EdgeInsets.all(AppSpace.sm),
      decoration: BoxDecoration(color: p.surfaceAlt, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.parserPreview.toUpperCase(), style: context.text.labelSmall),
          const SizedBox(height: AppSpace.xs),
          TextField(
            controller: controller,
            onChanged: (_) => onChanged(),
            style: context.text.bodyMedium?.copyWith(fontFamily: 'monospace'),
            decoration: InputDecoration(
              hintText: l.parserPreviewHint,
              fillColor: p.surface,
              isDense: true,
            ),
          ),
          const SizedBox(height: AppSpace.xs),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              StatusBadge(label: parsed.symbology, tone: Tone.accent),
              if (parsed.checkDigitValid != null)
                StatusBadge(
                  label: parsed.checkDigitValid! ? l.checkDigitOk : l.checkDigitBad,
                  tone: parsed.checkDigitValid! ? Tone.success : Tone.danger,
                ),
              for (final e in parsed.elements) StatusBadge(label: '(${e.ai}) ${e.value}', tone: Tone.neutral),
            ],
          ),
        ],
      ),
    );
  }
}
