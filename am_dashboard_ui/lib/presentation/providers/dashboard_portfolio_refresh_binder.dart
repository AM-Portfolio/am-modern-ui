import 'dart:async';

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
  Timer? _elapsedTicker;
  late int _generation;

  @override
  void initState() {
    super.initState();
    final progress = PortfolioDataRefresh.instance;
    _generation = progress.generation;
    progress.addListener(_onImported);
    _syncTicker();
  }

  @override
  void dispose() {
    _elapsedTicker?.cancel();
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
    final generation = PortfolioDataRefresh.instance.generation;
    if (_generation != generation) {
      _generation = generation;
      _invalidateHub();
    }
    _syncTicker();
    setState(() {});
  }

  bool get _showComplete {
    final finished = PortfolioDataRefresh.instance.importFinishedAt;
    return finished != null &&
        DateTime.now().difference(finished) < const Duration(seconds: 12);
  }

  void _syncTicker() {
    if (PortfolioDataRefresh.instance.importActive || _showComplete) {
      _elapsedTicker ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        _syncTicker();
        setState(() {});
      });
    } else {
      _elapsedTicker?.cancel();
      _elapsedTicker = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = PortfolioDataRefresh.instance;
    return Column(
      children: [
        if (progress.importActive || _showComplete)
          _DashboardImportProgressBanner(progress: progress),
        Expanded(child: widget.child),
      ],
    );
  }
}

class _DashboardImportProgressBanner extends StatelessWidget {
  const _DashboardImportProgressBanner({required this.progress});

  final PortfolioDataRefresh progress;

  @override
  Widget build(BuildContext context) {
    final active = progress.importActive;
    final started = progress.importStartedAt;
    final elapsed = started == null
        ? Duration.zero
        : DateTime.now().difference(started);
    final elapsedText =
        '${elapsed.inMinutes.toString().padLeft(2, '0')}:${(elapsed.inSeconds % 60).toString().padLeft(2, '0')}';
    final expected = progress.expectedPortfolios;
    final value = expected > 0
        ? (progress.completedPortfolios / expected).clamp(0.0, 1.0).toDouble()
        : null;
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 280),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              colors.primary.withValues(alpha: 0.16),
              colors.surfaceContainerHighest.withValues(alpha: 0.92),
            ],
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.primary.withValues(alpha: 0.36)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              if (active)
                SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    value: value,
                    semanticsLabel: 'Portfolio import progress',
                  ),
                )
              else
                Icon(Icons.check_circle_rounded, color: colors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      progress.importMessage,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      active
                          ? '${progress.importStage == 'PARSING' ? 'Parsing' : 'Saving portfolios'} · $elapsedText elapsed'
                          : 'Holdings are ready · charts may continue loading separately',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (active && expected > 0) ...[
                const SizedBox(width: 12),
                Text('${progress.completedPortfolios}/$expected'),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
