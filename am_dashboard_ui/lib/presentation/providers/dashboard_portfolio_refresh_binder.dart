import 'package:am_common/am_common.dart';
import 'package:am_dashboard_ui/presentation/providers/dashboard_overlay_provider.dart';
import 'package:am_dashboard_ui/presentation/providers/dashboard_portfolio_list_provider.dart';
import 'package:am_dashboard_ui/presentation/providers/dashboard_provider.dart';
import 'package:am_dashboard_ui/presentation/providers/has_demo_portfolio_provider.dart';
import 'package:am_dashboard_ui/presentation/widgets/dashboard_portfolio_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Invalidates dashboard portfolio widgets when holdings are imported or
/// family members are deleted elsewhere in the shell.
class DashboardPortfolioRefreshBinder extends ConsumerStatefulWidget {
  const DashboardPortfolioRefreshBinder({
    super.key,
    required this.userId,
    required this.child,
  });

  final String userId;
  final Widget child;

  @override
  ConsumerState<DashboardPortfolioRefreshBinder> createState() =>
      _DashboardPortfolioRefreshBinderState();
}

class _DashboardPortfolioRefreshBinderState
    extends ConsumerState<DashboardPortfolioRefreshBinder> {
  late int _generation;
  late int _deleteRevision;

  @override
  void initState() {
    super.initState();
    final progress = PortfolioDataRefresh.instance;
    _generation = progress.generation;
    _deleteRevision = progress.deleteRevision;
    progress.addListener(_onImported);
  }

  @override
  void didUpdateWidget(covariant DashboardPortfolioRefreshBinder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId &&
        widget.userId.isNotEmpty &&
        widget.userId != 'anonymous') {
      _invalidateAll(widget.userId);
    }
  }

  @override
  void dispose() {
    PortfolioDataRefresh.instance.removeListener(_onImported);
    super.dispose();
  }

  void _invalidateAll(String id) {
    if (id.isEmpty || id == 'anonymous') return;
    ref.invalidate(portfolioSummaryFallbackProvider);
    ref.invalidate(dashboardSummaryProvider(id));
    ref.invalidate(accountsHubProvider(id));
    ref.invalidate(portfolioOverviewsProvider(id));
    ref.invalidate(dashboardPortfolioListRawProvider);
    ref.invalidate(hasDemoPortfolioProvider);
    ref.invalidate(dashboardPortfolioChoicesProvider);
    ref.invalidate(dashboardStreamProvider(id));
    ref.invalidate(dashboardOverlayProvider(id));
    ref.invalidate(allocationStreamProvider(id));
    ref.invalidate(moversStreamProvider(id));
    ref.invalidate(recentActivityProvider(id));
    ref.invalidate(npsSchemesProvider);
  }

  void _onImported() {
    if (!mounted) return;
    final progress = PortfolioDataRefresh.instance;
    var shouldInvalidate = false;
    if (_deleteRevision != progress.deleteRevision) {
      _deleteRevision = progress.deleteRevision;
      final deleted = progress.deletedFamilyMemberIds;
      final currentFilter = ref.read(familyPortfolioFilterProvider);
      if (deleted.contains(currentFilter.trim())) {
        ref
            .read(familyPortfolioFilterProvider.notifier)
            .select(FavoritePersonaStore.kAll);
      }
      shouldInvalidate = true;
    }
    final generation = progress.generation;
    if (_generation != generation) {
      _generation = generation;
      shouldInvalidate = true;
    }
    if (shouldInvalidate) {
      _invalidateAll(widget.userId);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
