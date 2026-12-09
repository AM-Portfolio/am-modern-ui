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
  Timer? _softPoll;
  Timer? _elapsedTicker;
  int _softPollAttempts = 0;
  static const _maxSoftPollAttempts = 5;

  @override
  void initState() {
    super.initState();
    PortfolioDataRefresh.instance.addListener(_onImported);
    if (PortfolioDataRefresh.instance.importActive) _onImported();
  }

  @override
  void dispose() {
    _softPoll?.cancel();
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
    _invalidateHub();
    if (PortfolioDataRefresh.instance.importActive) {
      _elapsedTicker ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
      _softPoll ??= Timer.periodic(const Duration(seconds: 2), (timer) {
        if (!mounted || !PortfolioDataRefresh.instance.importActive) {
          timer.cancel();
          _softPoll = null;
          _elapsedTicker?.cancel();
          _elapsedTicker = null;
          if (mounted) setState(() {});
          return;
        }
        _invalidateHub();
      });
      setState(() {});
      return;
    }
    _softPoll?.cancel();
    _softPollAttempts = 0;
    _elapsedTicker?.cancel();
    _elapsedTicker = null;
    _softPoll = Timer.periodic(const Duration(seconds: 2), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {});
      _softPollAttempts++;
      _invalidateHub();
      if (_softPollAttempts >= _maxSoftPollAttempts) {
        timer.cancel();
        _softPoll = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final progress = PortfolioDataRefresh.instance;
    final showComplete =
        !progress.importActive &&
        progress.importStage == 'HOLDINGS_READY' &&
        progress.importStartedAt != null &&
        DateTime.now().difference(progress.importStartedAt!).inSeconds < 12;
    return Column(
      children: [
        if (progress.importActive || showComplete)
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
