import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/modules.dart';
import '../../../../app/theme/tokens.dart';
import '../../../../core/constants/app_info.dart';
import '../../../../core/utilities/context_ext.dart';
import '../../../../core/widgets/feedback.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../shared/state/session_controller.dart';
import '../../../../shared/state/settings_controller.dart';

/// Navigation for all sections. Used as a modal drawer on phones and as a
/// permanent side panel on tablets.
class AppNavigationPanel extends ConsumerWidget {
  const AppNavigationPanel({super.key, this.permanent = false});
  final bool permanent;

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final l = context.l10n;
    final ok = await showConfirmDialog(
      context,
      title: l.signOutTitle,
      message: l.signOutMessage,
      confirmLabel: l.signOut,
      icon: Icons.logout_rounded,
      destructive: true,
    );
    if (ok) await ref.read(sessionProvider.notifier).signOut();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final l = context.l10n;
    final session = ref.watch(sessionProvider);
    final themeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    final isDark = Theme.of(context).brightness == Brightness.dark;

    void go(String route) {
      if (!permanent) Navigator.of(context).pop();
      context.push(route);
    }

    final content = SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            margin: const EdgeInsets.all(AppSpace.sm),
            padding: const EdgeInsets.all(AppSpace.md),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              gradient: LinearGradient(colors: [p.heroStart, p.heroEnd]),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: BrandColors.electric,
                  child: Text(
                    session?.user.initials ?? '?',
                    style: context.text.titleSmall?.copyWith(color: Colors.white),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        session?.user.displayName ?? '',
                        style: context.text.titleSmall?.copyWith(color: Colors.white),
                      ),
                      Text(
                        '${session?.user.role ?? ''} · ${session?.company.name ?? ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(color: Colors.white60),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
              children: [
                _NavTile(
                  icon: Icons.dashboard_rounded,
                  label: l.dashboard,
                  onTap: () {
                    if (!permanent) Navigator.of(context).pop();
                    context.go('/home');
                  },
                ),
                for (final section in NavSection.values)
                  if ([for (final m in AppModule.of(section)) if (m.allowed(session)) m] case final modules
                      when modules.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(AppSpace.sm, AppSpace.md, AppSpace.sm, AppSpace.xxs),
                      child: Text(section.title(l).toUpperCase(), style: context.text.labelSmall),
                    ),
                    for (final m in modules) _NavTile(icon: m.icon, label: m.title(l), onTap: () => go(m.route)),
                  ],
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpace.sm, AppSpace.md, AppSpace.sm, AppSpace.xxs),
                  child: Text(l.sectionSettings.toUpperCase(), style: context.text.labelSmall),
                ),
                _NavTile(icon: Icons.tune_rounded, label: l.settingsTitle, onTap: () => go('/settings')),
                _NavTile(
                  icon: isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                  label: isDark ? l.switchToLight : l.switchToDark,
                  trailing: themeMode == ThemeMode.system ? StatusBadge(label: l.themeSystem) : null,
                  onTap: () => ref.read(settingsProvider.notifier).setThemeMode(isDark ? ThemeMode.light : ThemeMode.dark),
                ),
                _NavTile(
                  icon: Icons.logout_rounded,
                  label: l.signOut,
                  color: p.danger,
                  onTap: () => _signOut(context, ref),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpace.md),
            child: Row(
              children: [
                Text('v${AppInfo.version}', style: context.text.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );

    if (permanent) {
      return Container(
        width: 288,
        decoration: BoxDecoration(color: p.surface, border: Border(right: BorderSide(color: p.border))),
        child: content,
      );
    }
    return Drawer(width: 308, child: content);
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({required this.icon, required this.label, required this.onTap, this.color, this.trailing});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ListTile(
      dense: true,
      visualDensity: const VisualDensity(vertical: -1),
      leading: Icon(icon, size: 21, color: color ?? p.textSecondary),
      title: Text(label, style: context.text.bodyMedium?.copyWith(color: color, fontWeight: FontWeight.w500)),
      trailing: trailing,
      onTap: onTap,
    );
  }
}
