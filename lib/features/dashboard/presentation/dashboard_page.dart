import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/modules.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/utilities/formatters.dart';
import '../../../core/widgets/cit_logo.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../shared/models/user.dart';
import '../../../shared/state/data_providers.dart';
import '../../../shared/state/session_controller.dart';
import '../../../shared/state/settings_controller.dart';
import '../application/dashboard_providers.dart';
import 'widgets/activity_widgets.dart';
import 'widgets/app_drawer.dart';

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wide = context.isWide;
    final content = _DashboardContent(wide: wide);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        drawer: wide ? null : const AppNavigationPanel(),
        body: wide ? Row(children: [const AppNavigationPanel(permanent: true), Expanded(child: content)]) : content,
      ),
    );
  }
}

class _DashboardContent extends ConsumerWidget {
  const _DashboardContent({required this.wide});
  final bool wide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final stats = ref.watch(dashboardStatsProvider);
    final activity = ref.watch(recentActivityProvider);
    final maxWidth = wide ? 1100.0 : double.infinity;

    Future<void> refresh() async {
      ref.read(dataRevisionProvider.notifier).bump();
      await ref.read(dashboardStatsProvider.future);
    }

    return RefreshIndicator(
      onRefresh: refresh,
      edgeOffset: 120,
      child: CustomScrollView(
        slivers: [
          // Hero and quick-access bar share one sliver: the viewport paints
          // earlier slivers on top, so an overlapping bar must live in the
          // same Stack to stay visible and tappable.
          SliverToBoxAdapter(
            child: Stack(
              children: [
                Column(children: [_Hero(wide: wide), const SizedBox(height: 34)]),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxWidth),
                      child: const _QuickAccessBar(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: AppSpace.md),
                    AsyncValueView(
                      value: stats,
                      loading: const _KpiSkeleton(),
                      onRetry: () => ref.invalidate(dashboardStatsProvider),
                      data: (s) => _KpiStrip(stats: s),
                    ),
                    for (final section in NavSection.values) ...[
                      SectionHeader(title: section.title(l)),
                      _ModuleSection(modules: AppModule.of(section), stats: stats.value, wide: wide),
                    ],
                    SectionHeader(
                      title: l.todayActivity,
                      trailing: TextButton(
                        onPressed: () => context.push('/home/activity'),
                        child: Text(l.viewAll),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
                      child: AppCard(
                        child: AsyncValueView(
                          value: activity,
                          loading: const SizedBox(height: 260, child: SkeletonList(count: 3, padding: EdgeInsets.zero)),
                          data: (entries) => Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ActivityChart(entries: entries),
                              const SizedBox(height: AppSpace.md),
                              const Divider(),
                              const SizedBox(height: AppSpace.xs),
                              for (final e in entries.take(5)) ActivityRow(entry: e),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.lg, AppSpace.md, AppSpace.xxl),
                      child: Text(
                        l.demoDataFootnote,
                        textAlign: TextAlign.center,
                        style: context.text.bodySmall?.copyWith(color: context.palette.textTertiary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Hero extends ConsumerWidget {
  const _Hero({required this.wide});
  final bool wide;

  String _greeting(BuildContext context, String name) {
    final h = DateTime.now().hour;
    final l = context.l10n;
    if (h < 12) return l.greetingMorning(name);
    if (h < 18) return l.greetingAfternoon(name);
    return l.greetingEvening(name);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final l = context.l10n;
    final session = ref.watch(sessionProvider);
    final settings = ref.watch(settingsProvider);
    final whs = ref.watch(warehouseMapProvider)[session?.user.defaultWarehouse];
    final user = session?.user;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [p.heroStart, p.heroEnd]),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.xs, AppSpace.xs, AppSpace.md, AppSpace.xxl + AppSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (!wide)
                    Builder(
                      builder: (ctx) => IconButton(
                        tooltip: l.menu,
                        onPressed: () => Scaffold.of(ctx).openDrawer(),
                        icon: const Icon(Icons.menu_rounded, color: Colors.white),
                      ),
                    )
                  else
                    const SizedBox(width: AppSpace.sm),
                  const CitLogo(size: 28),
                  const SizedBox(width: AppSpace.xs),
                  Expanded(
                    child: Text(
                      'CIT MWM',
                      maxLines: 1,
                      overflow: TextOverflow.fade,
                      softWrap: false,
                      style: context.text.titleSmall?.copyWith(color: Colors.white, letterSpacing: 0.4),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 160),
                    child: _ConnectionChip(host: settings.serverHost),
                  ),
                  IconButton(
                    tooltip: l.settingsTitle,
                    onPressed: () => context.push('/settings'),
                    icon: const Icon(Icons.tune_rounded, color: Colors.white),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.sm, AppSpace.lg, 0, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(Fmt.longDate(DateTime.now()), style: context.text.bodySmall?.copyWith(color: Colors.white60)),
                          const SizedBox(height: 2),
                          Text(
                            _greeting(context, user?.firstName ?? ''),
                            style: context.text.headlineMedium?.copyWith(color: Colors.white),
                          ),
                          const SizedBox(height: AppSpace.sm),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              if (user != null) _HeroChip(icon: Icons.schedule_rounded, text: _shift(user)),
                              if (whs != null) _HeroChip(icon: Icons.warehouse_rounded, text: '${whs.code} · ${whs.name}'),
                              if (session != null) _HeroChip(icon: Icons.apartment_rounded, text: session.company.dbName),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (user != null)
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(colors: [BrandColors.electric, BrandColors.cyan]),
                          border: Border.all(color: Colors.white24, width: 2),
                        ),
                        alignment: Alignment.center,
                        child: Text(user.initials, style: context.text.titleMedium?.copyWith(color: Colors.white)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _shift(UserProfile u) =>
      '${u.shiftName} · ${Fmt.minutesAsTime(u.shiftStart)}–${Fmt.minutesAsTime(u.shiftEnd)}';
}

class _HeroChip extends StatelessWidget {
  const _HeroChip({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: Colors.white70),
            const SizedBox(width: 5),
            Text(text, style: context.text.labelMedium?.copyWith(color: Colors.white.withValues(alpha: 0.9))),
          ],
        ),
      );
}

class _ConnectionChip extends StatelessWidget {
  const _ConnectionChip({required this.host});
  final String host;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: '$host · ${context.l10n.demoTooltip}',
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        onTap: () => context.push('/settings'),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: p.warning.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(color: p.warning.withValues(alpha: 0.4)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 6, height: 6, decoration: BoxDecoration(color: p.warning, shape: BoxShape.circle)),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  context.l10n.demoConnection,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelMedium?.copyWith(color: Colors.white, fontSize: 11.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickAccessBar extends StatelessWidget {
  const _QuickAccessBar();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
      child: Container(
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: p.border),
          boxShadow: [BoxShadow(color: p.shadow, blurRadius: 24, offset: const Offset(0, 8))],
        ),
        child: IntrinsicHeight(
          child: Row(
            children: [
              Expanded(
                child: _QuickAction(
                  icon: Icons.qr_code_scanner_rounded,
                  label: l.moduleBarcodeInfo,
                  tooltip: l.quickScanHint,
                  borderRadius: const BorderRadius.horizontal(left: Radius.circular(AppRadius.lg)),
                  onTap: () => context.push('/barcode-info'),
                ),
              ),
              VerticalDivider(width: 1, color: p.border, indent: 14, endIndent: 14),
              Expanded(
                child: _QuickAction(
                  icon: Icons.manage_search_rounded,
                  label: l.stockLookup,
                  tooltip: l.stockLookupHint,
                  borderRadius: const BorderRadius.horizontal(right: Radius.circular(AppRadius.lg)),
                  onTap: () => context.push('/stock-info'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.borderRadius,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final BorderRadius borderRadius;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: borderRadius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.sm + 2),
          child: Row(
            children: [
              IconTile(icon: icon, size: 36),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KpiStrip extends StatelessWidget {
  const _KpiStrip({required this.stats});
  final DashboardStats stats;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final tiles = [
      _Kpi(
        value: '${stats.openOrders}',
        label: l.kpiOpenReceipts,
        detail: l.kpiDueToday(stats.ordersDueToday),
        icon: Icons.inventory_rounded,
        tone: Tone.success,
        route: AppModule.goodsReceiptPo.route,
      ),
      _Kpi(
        value: '${stats.openPickLists}',
        label: l.kpiPickLists,
        detail: l.kpiHighPriority(stats.highPriorityPicks),
        icon: Icons.playlist_add_check_rounded,
        tone: Tone.accent,
        route: AppModule.picking.route,
      ),
      _Kpi(
        value: '${stats.deliverable}',
        label: l.kpiReadyToShip,
        detail: l.kpiFromPickLists,
        icon: Icons.local_shipping_rounded,
        tone: Tone.warning,
        route: AppModule.delivery.route,
      ),
      _Kpi(
        value: '${stats.openRequests}',
        label: l.kpiTransferRequests,
        detail: l.kpiOpen,
        icon: Icons.pending_actions_rounded,
        tone: Tone.info,
        route: AppModule.transferFromRequest.route,
      ),
      _Kpi(
        value: '${stats.overview.lowStockCount}',
        label: l.kpiLowStock,
        detail: l.kpiOfItems(stats.overview.itemCount),
        icon: Icons.trending_down_rounded,
        tone: Tone.danger,
        route: AppModule.stockInfo.route,
      ),
      _Kpi(
        value: '${stats.overview.occupiedBins}',
        label: l.kpiOccupiedBins,
        detail: l.kpiOfBins(stats.overview.binCount),
        icon: Icons.grid_view_rounded,
        tone: Tone.neutral,
        route: AppModule.stockInfo.route,
      ),
    ];
    // Height follows the text scale so large system fonts never clip.
    final height = MediaQuery.textScalerOf(context).scale(88) + 6;
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
        itemCount: tiles.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpace.xs),
        itemBuilder: (context, i) {
          final k = tiles[i];
          final color = k.tone == Tone.neutral ? p.textSecondary : k.tone.fg(p);
          return _Staggered(
            slide: false,
            index: i,
            child: SizedBox(
              width: 132,
              child: AppCard(
                radius: AppRadius.md,
                padding: const EdgeInsets.fromLTRB(AppSpace.sm, AppSpace.xs + 2, AppSpace.sm, AppSpace.xs + 2),
                onTap: () => context.push(k.route),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            k.value,
                            style: context.text.headlineSmall?.copyWith(fontFeatures: AppTheme.tabular, height: 1.1),
                          ),
                        ),
                        Icon(k.icon, size: 18, color: color),
                      ],
                    ),
                    Text(k.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall?.copyWith(fontSize: 12.5)),
                    Text(k.detail, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall?.copyWith(fontSize: 11)),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Kpi {
  const _Kpi({
    required this.value,
    required this.label,
    required this.detail,
    required this.icon,
    required this.tone,
    required this.route,
  });
  final String value;
  final String label;
  final String detail;
  final IconData icon;
  final Tone tone;
  final String route;
}

class _KpiSkeleton extends StatelessWidget {
  const _KpiSkeleton();

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.textScalerOf(context).scale(88) + 6;
    return SizedBox(
      height: height,
      child: Shimmer(
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
          itemCount: 4,
          separatorBuilder: (_, _) => const SizedBox(width: AppSpace.xs),
          itemBuilder: (_, _) => SkeletonBox(width: 132, height: height, radius: AppRadius.md),
        ),
      ),
    );
  }
}

/// One navigation section rendered as a grouped list of operations.
/// Phones get a single card with divided rows; wide screens a two-column grid.
class _ModuleSection extends StatelessWidget {
  const _ModuleSection({required this.modules, required this.stats, required this.wide});
  final List<AppModule> modules;
  final DashboardStats? stats;
  final bool wide;

  (int, Tone)? _badge(AppModule m) {
    final s = stats;
    if (s == null) return null;
    return switch (m) {
      AppModule.goodsReceiptPo => (s.openOrders, Tone.accent),
      AppModule.picking => (s.openPickLists, Tone.accent),
      AppModule.delivery => (s.deliverable, Tone.warning),
      AppModule.transferFromRequest => (s.openRequests, Tone.info),
      AppModule.stockTake => (s.openCounts, Tone.accent),
      AppModule.stockInfo => (s.overview.lowStockCount, Tone.danger),
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
      child: LayoutBuilder(
        builder: (context, c) {
          if (wide || c.maxWidth > 640) {
            final width = (c.maxWidth - AppSpace.xs) / 2;
            return Wrap(
              spacing: AppSpace.xs,
              runSpacing: AppSpace.xs,
              children: [
                for (var i = 0; i < modules.length; i++)
                  SizedBox(
                    width: width,
                    child: _Staggered(
                      index: i,
                      child: AppCard(
                        padding: EdgeInsets.zero,
                        radius: AppRadius.md,
                        child: _OperationRow(module: modules[i], badge: _badge(modules[i])),
                      ),
                    ),
                  ),
              ],
            );
          }
          return _Staggered(
            index: 0,
            child: AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < modules.length; i++) ...[
                    if (i > 0) Divider(height: 1, indent: 66, color: p.border),
                    _OperationRow(
                      module: modules[i],
                      badge: _badge(modules[i]),
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(i == 0 ? AppRadius.lg : 0),
                        bottom: Radius.circular(i == modules.length - 1 ? AppRadius.lg : 0),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _OperationRow extends StatelessWidget {
  const _OperationRow({required this.module, this.badge, this.borderRadius});
  final AppModule module;
  final (int, Tone)? badge;
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final b = badge;
    return InkWell(
      borderRadius: borderRadius ?? BorderRadius.circular(AppRadius.md),
      onTap: () => context.push(module.route),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpace.sm, AppSpace.sm, AppSpace.xs, AppSpace.sm),
        child: Row(
          children: [
            IconTile(icon: module.icon, size: 42, iconSize: 22),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(module.title(l), maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                  const SizedBox(height: 1),
                  Text(
                    module.subtitle(l),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall,
                  ),
                ],
              ),
            ),
            if (b != null && b.$1 > 0)
              Container(
                margin: const EdgeInsets.only(left: AppSpace.xs),
                constraints: const BoxConstraints(minWidth: 26),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: b.$2.bg(p), borderRadius: BorderRadius.circular(AppRadius.xl)),
                child: Text(
                  '${b.$1}',
                  style: context.text.labelMedium?.copyWith(color: b.$2.fg(p), fontWeight: FontWeight.w700),
                ),
              ),
            Icon(Icons.chevron_right_rounded, color: p.textTertiary),
          ],
        ),
      ),
    );
  }
}

/// Fades and lifts children in with a small index-based delay.
/// [slide] is off inside clipped horizontal lists, where the lift would
/// clip tiles that are built while scrolling.
class _Staggered extends StatelessWidget {
  const _Staggered({required this.index, required this.child, this.slide = true});
  final int index;
  final Widget child;
  final bool slide;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 360 + index * 60),
      curve: Curves.easeOutCubic,
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: slide ? Transform.translate(offset: Offset(0, 10 * (1 - t)), child: child) : child,
      ),
      child: child,
    );
  }
}
