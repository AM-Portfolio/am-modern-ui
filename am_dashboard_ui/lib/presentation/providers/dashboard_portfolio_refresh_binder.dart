import 'package:am_common/am_common.dart';
import 'package:am_dashboard_ui/presentation/providers/dashboard_portfolio_list_provider.dart';
import 'package:am_dashboard_ui/presentation/providers/dashboard_provider.dart';
import 'package:am_dashboard_ui/presentation/providers/has_demo_portfolio_provider.dart';
import 'package:am_dashboard_ui/presentation/widgets/dashboard_portfolio_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Invalidates dashboard portfolio widgets when holdings are imported elsewhere.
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
  void dispose() {
    PortfolioDataRefresh.instance.removeListener(_onImported);
    super.dispose();
  }

  void _invalidateHub() {
    final id = widget.userId;
    if (id.isEmpty) return;
    ref.invalidate(accountsHubProvider(id));
    ref.invalidate(portfolioOverviewsProvider(id));
    ref.invalidate(dashboardPortfolioListRawProvider);
    ref.invalidate(hasDemoPortfolioProvider);
    ref.invalidate(dashboardPortfolioChoicesProvider);
    ref.invalidate(dashboardStreamProvider(id));
    ref.invalidate(npsSchemesProvider);
  }

  void _onImported() {
    if (!mounted) return;
    final progress = PortfolioDataRefresh.instance;
    if (_deleteRevision != progress.deleteRevision) {
      _deleteRevision = progress.deleteRevision;
      ref.invalidate(dashboardPortfolioChoicesProvider);
      if (widget.userId.isNotEmpty) {
        ref.invalidate(accountsHubProvider(widget.userId));
      }
    }
    final generation = progress.generation;
    if (_generation != generation) {
      _generation = generation;
      _invalidateHub();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
