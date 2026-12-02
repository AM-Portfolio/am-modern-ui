import 'package:am_common/am_common.dart';
import 'package:am_dashboard_ui/presentation/layout/dashboard_widget_catalog.dart';
import 'package:am_dashboard_ui/presentation/providers/dashboard_portfolio_scope.dart';
import 'package:am_dashboard_ui/presentation/providers/dashboard_provider.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../internal/domain/entities/portfolio_holding.dart';
import '../../../providers/portfolio_intelligence_providers.dart';
import '../../../providers/portfolio_providers.dart';
import 'portfolio_health_card.dart';
import 'portfolio_risk_radar_card.dart';
import 'portfolio_xray_panel.dart';

/// True after KPI has value or a short idle delay — keeps intel off T0 fan-out.
final dashboardIntelReadyProvider = Provider.family<bool, String>((ref, userId) {
  final summary = ref.watch(dashboardStreamProvider(userId));
  final hasKpi = summary.maybeWhen(
    data: (s) => s.totalValue > 0,
    orElse: () => false,
  );
  if (hasKpi) return true;
  final delayed = ref.watch(_dashboardIntelDelayProvider(userId));
  return delayed.maybeWhen(data: (_) => true, orElse: () => false);
});

final _dashboardIntelDelayProvider =
    FutureProvider.family<void, String>((ref, userId) async {
  await Future<void>.delayed(const Duration(milliseconds: 1500));
});

/// Registers Overview intelligence cards on the dashboard catalog.
/// Call once at app startup (before first dashboard render).
void registerDashboardIntelWidgets() {
  DashboardWidgetCatalog.portfolioHealthBuilder = (context, ref, ctx) {
    if (!ref.watch(dashboardIntelReadyProvider(ctx.userId))) {
      return const SizedBox.shrink();
    }
    final portfolioId = _resolvePortfolioId(context, ref);
    return PortfolioHealthCard(
      key: ValueKey('dash_health_$portfolioId'),
      portfolioId: portfolioId,
      compact: ctx.compact,
      fillHeight: ctx.fillHeight,
      padding: const EdgeInsets.all(14),
      accentColor: ModuleColors.dashboard,
    );
  };

  DashboardWidgetCatalog.portfolioXrayBuilder = (context, ref, ctx) {
    if (!ref.watch(dashboardIntelReadyProvider(ctx.userId))) {
      return const SizedBox.shrink();
    }
    final portfolioId = _resolvePortfolioId(context, ref);
    final aggregate =
        portfolioId == 'all' || portfolioId.startsWith('all|');
    final summaryAsync = ref.watch(dashboardStreamProvider(ctx.userId));
    final bookNav = summaryAsync.maybeWhen(
      data: (s) => s.totalValue > 0 ? s.totalValue : null,
      orElse: () => null,
    );
    if (bookNav != null) {
      final id = portfolioId;
      final nav = bookNav;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(portfolioIntelligenceNavHintProvider.notifier).setHint(id, nav);
      });
    }
    // Prefer not to force a second holdings GET on dashboard T0; X-Ray can
    // paint weights from intelligence alone until holdings arrive later.
    final holdingsAsync = ref.watch(portfolioHoldingsProvider(portfolioId));
    final List<PortfolioHolding>? holdings = holdingsAsync.maybeWhen(
      data: (ph) => ph.holdings,
      orElse: () => null,
    );
    return PortfolioXrayPanel(
      key: ValueKey('dash_xray_$portfolioId'),
      portfolioId: portfolioId,
      fillHeight: true,
      padding: const EdgeInsets.all(14),
      readOnly: aggregate,
      accentColor: ModuleColors.dashboard,
      holdings: holdings,
      bookTotalValueInr: bookNav,
    );
  };

  DashboardWidgetCatalog.portfolioRiskBuilder = (context, ref, ctx) {
    if (!ref.watch(dashboardIntelReadyProvider(ctx.userId))) {
      return const SizedBox.shrink();
    }
    final portfolioId = _resolvePortfolioId(context, ref);
    return PortfolioRiskRadarCard(
      key: ValueKey('dash_risk_$portfolioId'),
      portfolioId: portfolioId,
      fillHeight: true,
      padding: const EdgeInsets.all(14),
      accentColor: ModuleColors.dashboard,
    );
  };
}

String _resolvePortfolioId(BuildContext context, WidgetRef ref) {
  final scoped = ref.watch(dashboardPortfolioScopeProvider);
  if (scoped != null && scoped.isNotEmpty && scoped != 'all') {
    return scoped;
  }
  final inherited = context.selectedPortfolioId;
  if (inherited != null && inherited.isNotEmpty && inherited != 'all') {
    return inherited;
  }
  final filterKey = ref.watch(familyPortfolioFilterProvider);
  return scopedAllPortfolioId('all', filterKey);
}
