import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/modules.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/device/device_status.dart';
import '../../../core/utilities/context_ext.dart';
import '../../../core/widgets/brand_logo.dart';
import '../../../core/widgets/device_status_icons.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../shared/repositories/providers.dart';
import '../../../shared/state/data_providers.dart';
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

    Widget bounded(Widget child) =>
        Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: child));

    return RefreshIndicator(
      onRefresh: refresh,
      edgeOffset: 120,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _Hero(wide: wide)),
          // The menu takes the space left below the header on the first
          // screen, so every tile is visible without scrolling.
          SliverLayoutBuilder(
            builder: (context, c) {
              const headerPadding = EdgeInsets.fromLTRB(AppSpace.md, AppSpace.sm, AppSpace.md, AppSpace.xs);
              final headerHeight = headerPadding.vertical + MediaQuery.textScalerOf(context).scale(18);
              final below = c.viewportMainAxisExtent - c.precedingScrollExtent - MediaQuery.paddingOf(context).bottom;
              return SliverToBoxAdapter(
                child: bounded(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SectionHeader(title: l.mainMenu, padding: headerPadding),
                      _ModuleGrid(stats: stats.value, fitHeight: below - headerHeight - AppSpace.md),
                    ],
                  ),
                ),
              );
            },
          ),
          SliverToBoxAdapter(
            child: bounded(
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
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
                  if (!ref.watch(liveDataProvider)) Padding(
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
        ],
      ),
    );
  }
}

class _Hero extends ConsumerWidget {
  const _Hero({required this.wide});
  final bool wide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final l = context.l10n;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [p.heroStart, p.heroEnd]),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(AppRadius.xl)),
        boxShadow: [BoxShadow(color: p.shadow, blurRadius: 16, offset: const Offset(0, 4))],
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 60,
          child: Row(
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
                const SizedBox(width: AppSpace.md),
              const BrandLogo(size: 32),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Hubergroup',
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  style: context.text.titleMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w700, letterSpacing: 0.2),
                ),
              ),
              const _StatusPill(),
              const SizedBox(width: AppSpace.sm),
            ],
          ),
        ),
      ),
    );
  }
}

/// Header status: network and battery in one pill. Tapping it opens
/// settings, where the server connection is configured.
class _StatusPill extends ConsumerWidget {
  const _StatusPill();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // No pill at all until the platform reports something to show.
    if (ref.watch(networkKindProvider).value == null && ref.watch(batteryStatusProvider).value == null) {
      return const SizedBox.shrink();
    }
    final radius = BorderRadius.circular(AppRadius.xl);
    return Material(
      color: Colors.white.withValues(alpha: 0.1),
      shape: RoundedRectangleBorder(borderRadius: radius, side: BorderSide(color: Colors.white.withValues(alpha: 0.14))),
      child: InkWell(
        borderRadius: radius,
        onTap: () => context.push('/settings'),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: DeviceStatusIcons(color: Colors.white),
        ),
      ),
    );
  }
}

/// Every operation as a box tile in one grid: two columns on phones,
/// more as the width allows. Tiles share [fitHeight] so the whole grid fits
/// on screen, but never shrink below a readable size.
class _ModuleGrid extends StatelessWidget {
  const _ModuleGrid({required this.stats, required this.fitHeight});
  final DashboardStats? stats;
  final double fitHeight;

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
    const modules = AppModule.values;
    const gap = AppSpace.xs;
    // Two title lines follow the text scale so large system fonts never clip.
    final textHeight = MediaQuery.textScalerOf(context).scale(38);
    final minHeight = _ModuleTile.chrome + _ModuleTile.minIcon + _ModuleTile.iconGap + textHeight;
    final maxHeight = _ModuleTile.chrome + _ModuleTile.maxIcon + _ModuleTile.iconGap + textHeight + AppSpace.md;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
      child: LayoutBuilder(
        builder: (context, c) {
          final columns = c.maxWidth > 880 ? 4 : (c.maxWidth > 560 ? 3 : 2);
          final rows = (modules.length / columns).ceil();
          final width = (c.maxWidth - gap * (columns - 1)) / columns;
          final height = ((fitHeight - gap * (rows - 1)) / rows).clamp(minHeight, maxHeight);
          // The icon takes whatever height the title and padding leave over.
          final icon = (height - _ModuleTile.chrome - _ModuleTile.iconGap - textHeight)
              .clamp(_ModuleTile.minIcon, _ModuleTile.maxIcon);
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (var i = 0; i < modules.length; i++)
                SizedBox(
                  width: width,
                  height: height,
                  child: _Staggered(
                    index: i,
                    child: _ModuleTile(module: modules[i], badge: _badge(modules[i]), iconSize: icon),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ModuleTile extends StatelessWidget {
  const _ModuleTile({required this.module, required this.iconSize, this.badge});
  final AppModule module;
  final double iconSize;
  final (int, Tone)? badge;

  static const padding = AppSpace.xs;

  /// Padding plus the card's 1 px border on both sides.
  static const chrome = padding * 2 + 2;
  static const iconGap = AppSpace.xxs;
  static const minIcon = 32.0;
  static const maxIcon = 48.0;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final b = badge;
    return Tooltip(
      message: module.subtitle(l),
      child: AppCard(
        padding: const EdgeInsets.all(padding),
        onTap: () => context.push(module.route),
        child: Stack(
          children: [
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconTile(icon: module.icon, size: iconSize, iconSize: iconSize * 0.54),
                  const SizedBox(height: iconGap),
                  Text(
                    module.title(l),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall,
                  ),
                ],
              ),
            ),
            if (b != null && b.$1 > 0)
              Positioned(
                top: 0,
                right: 0,
                child: Container(
                  constraints: const BoxConstraints(minWidth: 24),
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: b.$2.bg(p), borderRadius: BorderRadius.circular(AppRadius.xl)),
                  child: Text(
                    '${b.$1}',
                    style: context.text.labelMedium?.copyWith(color: b.$2.fg(p), fontWeight: FontWeight.w700),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Fades and lifts children in with a small index-based delay.
class _Staggered extends StatelessWidget {
  const _Staggered({required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 360 + index * 60),
      curve: Curves.easeOutCubic,
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 10 * (1 - t)), child: child),
      ),
      child: child,
    );
  }
}
