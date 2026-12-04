import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'allocation_panel_widget.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:am_portfolio_ui/features/portfolio/presentation/sections/portfolio_comparison_chart_section.dart';
import 'portfolio_top_movers_panel.dart';
import 'package:am_design_system/am_design_system.dart' as ds;

import '../cubit/portfolio_cubit.dart';
import '../cubit/portfolio_state.dart';
import '../cubit/portfolio_analytics_cubit.dart';
import '../cubit/portfolio_analytics_state.dart';
import '../cubit/portfolio_intraday_cubit.dart';
import '../../internal/domain/entities/portfolio_holding.dart';
import 'package:am_common/am_common.dart';
import 'package:am_news_ui/am_news_ui.dart';
import 'overview_metric_strip.dart';
import '../../providers/portfolio_intelligence_providers.dart';
import '../../providers/portfolio_providers.dart';
import 'intelligence/portfolio_health_card.dart';
import 'intelligence/portfolio_risk_radar_card.dart';
import 'intelligence/portfolio_xray_panel.dart';
import 'intelligence/portfolio_stress_card.dart';
import 'intelligence/portfolio_what_if_card.dart';

/// Stable holdings fingerprint — ignores live summary/price ticks.
String _holdingsIdentity(PortfolioLoaded state) =>
    '${state.portfolioId}|${state.holdings.length}|'
    '${state.holdings.map((h) => h.id).join(',')}';

/// Portfolio overview widget showing summary and key metrics
class PortfolioOverviewWidget extends ConsumerStatefulWidget {
  const PortfolioOverviewWidget({
    this.portfolioId,
    this.showBottomCards = true,
    super.key,
  });
  final String? portfolioId;
  final bool showBottomCards;

  @override
  ConsumerState<PortfolioOverviewWidget> createState() =>
      _PortfolioOverviewWidgetState();
}

class _PortfolioOverviewWidgetState
    extends ConsumerState<PortfolioOverviewWidget> {
  // Variables for period values removed as backend handles this

  void _reloadAnalytics(ds.TimeFrame timeFrame) {
    if (widget.portfolioId != null) {
      try {
        context.read<PortfolioAnalyticsCubit>().loadAnalytics(
          widget.portfolioId!,
          timeFrame: timeFrame,
        );
      } catch (_) {
        // Cubit may not be in tree, safe to ignore
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _triggerLoad();
  }

  @override
  void didUpdateWidget(covariant PortfolioOverviewWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.portfolioId != oldWidget.portfolioId &&
        widget.portfolioId != null) {
      _triggerLoad();
    }
  }

  void _triggerLoad() {
    final cubit = context.read<PortfolioCubit>();
    final currentState = cubit.state;

    if (widget.portfolioId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          if (widget.portfolioId != null) {
            try {
              context.read<PortfolioAnalyticsCubit>().loadAnalytics(
                widget.portfolioId!,
                timeFrame: ref.read(appTimeFrameProvider),
              );
            } catch (_) {
              // Cubit may not be in tree, safe to ignore
            }
          }

          if (currentState is PortfolioLoaded &&
              currentState.portfolioId == widget.portfolioId) {
            return;
          }

          if (widget.portfolioId == 'all') {
            cubit.loadAllPortfolios(
              persona: holdingsPersonaParam(
                ref.read(familyPortfolioFilterProvider),
              ),
            );
          } else {
            cubit.loadPortfolioById(widget.portfolioId!);
          }
        }
      });
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          if (currentState is PortfolioLoaded &&
              currentState.portfolioId == 'GLOBAL') {
            return;
          }
          cubit.loadPortfolio();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final portfolioId = widget.portfolioId;
    final filterKey = ref.watch(familyPortfolioFilterProvider);
    final intelPortfolioId = portfolioId == null
        ? null
        : scopedAllPortfolioId(portfolioId, filterKey);
    ref.listen(appTimeFrameProvider, (previous, next) {
      if (previous != next) {
        context.read<PortfolioCubit>().setTimeFrame(next.code);
        _reloadAnalytics(next);
      }
    });
    ref.listen<String>(familyPortfolioFilterProvider, (previous, next) {
      if (previous == next || portfolioId != 'all') return;
      context.read<PortfolioCubit>().loadAllPortfolios(
        persona: holdingsPersonaParam(next),
      );
    });
    final selectedTimeFrame = ref.watch(appTimeFrameProvider);

    ds.CommonLogger.debug(
      '[PortfolioOverview] Building with portfolioId=$portfolioId',
      tag: 'PortfolioUI',
    );

    return BlocConsumer<PortfolioCubit, PortfolioState>(
      listenWhen: (previous, current) {
        if (portfolioId == null) return false;
        if (current is PortfolioLoaded && current.portfolioId == portfolioId) {
          return false;
        }
        if (current is PortfolioLoaded && current.portfolioId != portfolioId) {
          return false;
        }
        return current is PortfolioListLoaded ||
            current is PortfolioInitial ||
            (current is PortfolioLoading && previous is! PortfolioLoading);
      },
      listener: (context, state) {
        if (portfolioId == null) return;
        final cubit = context.read<PortfolioCubit>();
        final current = cubit.state;
        if (current is PortfolioLoaded && current.portfolioId == portfolioId) {
          return;
        }
        if (portfolioId == 'all') {
          cubit.loadAllPortfolios(
            persona: holdingsPersonaParam(
              ref.read(familyPortfolioFilterProvider),
            ),
          );
        } else {
          cubit.loadPortfolioById(portfolioId);
        }
      },
      // Skip full Overview rebuild on live summary ticks; metrics listen separately.
      buildWhen: (previous, current) {
        if (previous is PortfolioLoaded && current is PortfolioLoaded) {
          return previous.portfolioId != current.portfolioId ||
              previous.isRefreshing != current.isRefreshing ||
              _holdingsIdentity(previous) != _holdingsIdentity(current);
        }
        return previous.runtimeType != current.runtimeType;
      },
      builder: (context, state) {
        ds.CommonLogger.debug(
          '[PortfolioOverview] State change: ${state.runtimeType}',
          tag: 'PortfolioUI',
        );

        // ── No portfolio selected ──
        if (portfolioId == null) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.account_balance_wallet_outlined,
                  size: 64,
                  color: Theme.of(context).disabledColor,
                ),
                const SizedBox(height: 16),
                Text(
                  'Select a portfolio to view overview',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
          );
        }

        // ── Error State ──
        if (state is PortfolioError || state is PortfolioListError) {
          final message = state is PortfolioError
              ? state.message
              : (state as PortfolioListError).message;
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.error_outline,
                    size: 64,
                    color: context.statusError,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Something went wrong',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  const SizedBox(height: 32),
                  ElevatedButton.icon(
                    onPressed: () {
                      final cubit = context.read<PortfolioCubit>();
                      if (portfolioId == 'all') {
                        cubit.loadAllPortfolios(
                          persona: holdingsPersonaParam(
                            ref.read(familyPortfolioFilterProvider),
                          ),
                        );
                      } else {
                        cubit.loadPortfolioById(portfolioId);
                      }
                    },
                    icon: const Icon(Icons.refresh),
                    label: const Text('Try Again'),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 32,
                        vertical: 16,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        // ── Progressive Independent Layout (each widget renders on first arrival) ──
        final remoteDs =
            ref.watch(portfolioRemoteDataSourceProvider).asData?.value;
        if (remoteDs == null) {
          return _buildOverviewSkeleton(context);
        }
        final PortfolioLoaded? initialLoaded =
            state is PortfolioLoaded && state.portfolioId == portfolioId
                ? state
                : null;

        return BlocProvider<PortfolioIntradayCubit>(
          create: (_) => PortfolioIntradayCubit(remoteDs),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final isPhone = width < 600;
              final isTablet = width >= 600 && width < 1100;
              final isWeb = width >= 1100;

              final isAggregate =
                  portfolioId == 'all' || portfolioId.startsWith('all|');
              final masterOn = ref.watch(
                portfolioIntelligenceOverviewEnabledProvider,
              );
              final showHealth = ref.watch(
                portfolioIntelHealthEnabledProvider,
              );
              final showRisk = ref.watch(portfolioIntelRiskEnabledProvider);
              final showXray = ref.watch(portfolioIntelXrayEnabledProvider);
              final showStress = ref.watch(
                portfolioIntelStressEnabledProvider,
              );
              final showWhatIf = ref.watch(
                portfolioIntelWhatIfEnabledProvider,
              );
              final showAllocation = isAggregate || (!masterOn || !showXray);
              final scopedIntelId = intelPortfolioId ?? portfolioId;

              return Stack(
                children: [
                  // ── Ambient glow orb: green (bottom-left) ──
                  Positioned(
                    left: -80,
                    bottom: -60,
                    child: IgnorePointer(
                      child: Container(
                        width: 350,
                        height: 350,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              Theme.of(context).brightness == Brightness.dark
                                  ? const Color(0x1700B894)
                                  : const Color(0x3500B894),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  // ── Ambient glow orb: purple (top-right) ──
                  Positioned(
                    right: -60,
                    top: -40,
                    child: IgnorePointer(
                      child: Container(
                        width: 300,
                        height: 300,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              Theme.of(context).brightness == Brightness.dark
                                  ? const Color(0x1A6C5DD3)
                                  : const Color(0x356C5DD3),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  // ── Main scrollable content ──
                  SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Live summary metrics only — intel stack stays independent and mounts immediately.
                        BlocBuilder<PortfolioCubit, PortfolioState>(
                          buildWhen: (previous, current) {
                            if (previous is PortfolioLoaded &&
                                current is PortfolioLoaded) {
                              return previous.portfolioId !=
                                      current.portfolioId ||
                                  previous.summary != current.summary ||
                                  previous.holdings != current.holdings ||
                                  previous.isHoldingsLoading !=
                                      current.isHoldingsLoading;
                            }
                            return previous.runtimeType != current.runtimeType;
                          },
                          builder: (context, metricState) {
                            final PortfolioLoaded? loaded =
                                metricState is PortfolioLoaded &&
                                        metricState.portfolioId == portfolioId
                                    ? metricState
                                    : initialLoaded;
                            if (loaded == null) {
                              return _buildMetricStripSkeleton(
                                context,
                                isPhone: isPhone,
                                isTablet: isTablet,
                              );
                            }
                            // Mobile: As of lives under Paper in the sticky row.
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (!isPhone)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: Text(
                                      loaded.summary.priceLabel,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurface
                                                .withValues(alpha: 0.65),
                                            fontWeight: FontWeight.w500,
                                          ),
                                    ),
                                  ),
                                OverviewMetricStrip(
                                  summary: loaded.summary,
                                  holdings: loaded.holdings,
                                  isPhone: isPhone,
                                  isHoldingsLoading: loaded.isHoldingsLoading,
                                  compact: isPhone || isTablet,
                                  glowBorder: !isPhone,
                                  animate: !isPhone,
                                ),
                              ],
                            );
                          },
                        ),
                        SizedBox(height: isPhone ? 12 : 20),

                        if (widget.showBottomCards) ...[
                          if (masterOn)
                            ..._buildIntelBody(
                              portfolioId: portfolioId,
                              intelPortfolioId: scopedIntelId,
                              selectedTimeFrame: selectedTimeFrame,
                              width: width,
                              isPhone: isPhone,
                              isTablet: isTablet,
                              isWeb: isWeb,
                              isAggregate: isAggregate,
                              showHealth: showHealth,
                              showRisk: showRisk,
                              showXray: showXray,
                              showStress: showStress,
                              showWhatIf: showWhatIf,
                              showAllocation: showAllocation,
                              bookTotalValueInr:
                                  initialLoaded?.summary.totalValue,
                            )
                          else
                            ..._buildLegacyBody(
                              portfolioId: portfolioId,
                              selectedTimeFrame: selectedTimeFrame,
                              isPhone: isPhone,
                              isCompact: !isWeb,
                            ),
                        ],
                        if (widget.showBottomCards) ...[
                          const SizedBox(height: 20),
                          BlocBuilder<PortfolioCubit, PortfolioState>(
                            buildWhen: (previous, current) {
                              final prevId = previous is PortfolioLoaded
                                  ? previous.portfolioId
                                  : null;
                              final currId = current is PortfolioLoaded
                                  ? current.portfolioId
                                  : null;
                              if (prevId != currId) return true;
                              if (previous is PortfolioLoaded &&
                                  current is PortfolioLoaded) {
                                return _holdingsIdentity(previous) !=
                                    _holdingsIdentity(current);
                              }
                              return false;
                            },
                            builder: (context, newsState) {
                              final holdings =
                                  newsState is PortfolioLoaded &&
                                          newsState.portfolioId == portfolioId
                                      ? newsState.holdings
                                      : (initialLoaded?.holdings ??
                                          const <PortfolioHolding>[]);
                              return HoldingsNewsSection(
                                symbols:
                                    holdings.map((h) => h.symbol).toList(),
                                surface: NewsUiSurface.portfolioOverview,
                              );
                            },
                          ),
                        ],
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  /// Legacy Overview when master intel flag is OFF.
  List<Widget> _buildLegacyBody({
    required String portfolioId,
    required ds.TimeFrame selectedTimeFrame,
    required bool isPhone,
    required bool isCompact,
  }) {
    if (isCompact) {
      return [
        PortfolioComparisonChartSection(
          key: ValueKey('compare_${portfolioId}_${selectedTimeFrame.code}'),
          height: 320,
          portfolioId: portfolioId,
        ),
        const SizedBox(height: 16),
        PortfolioTopMoversPanel(
          portfolioId: portfolioId,
          timeFrame: selectedTimeFrame,
          showTimeFrameSelector: false,
        ),
        const SizedBox(height: 16),
        SizedBox(height: isPhone ? 650 : 700, child: _AllocationPanelHost()),
      ];
    }

    return [
      _ChartMoversAllocationRow(
        portfolioId: portfolioId,
        selectedTimeFrame: selectedTimeFrame,
      ),
    ];
  }

  /// Flag-gated intelligence layout — X-Ray primary mid-row; compact Movers bottom.
  List<Widget> _buildIntelBody({
    required String portfolioId,
    required String intelPortfolioId,
    required ds.TimeFrame selectedTimeFrame,
    required double width,
    required bool isPhone,
    required bool isTablet,
    required bool isWeb,
    required bool isAggregate,
    required bool showHealth,
    required bool showRisk,
    required bool showXray,
    required bool showStress,
    required bool showWhatIf,
    required bool showAllocation,
    double? bookTotalValueInr,
  }) {
    if (bookTotalValueInr != null && bookTotalValueInr > 0) {
      final id = intelPortfolioId;
      final nav = bookTotalValueInr;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(portfolioIntelligenceNavHintProvider.notifier).setHint(id, nav);
      });
    }

    // Chart band: slightly tighter on web to reduce loading void risk.
    final chartH = isPhone ? 300.0 : (isTablet ? 320.0 : 340.0);
    const allocationH = 360.0;
    const peerPadding = EdgeInsets.all(14);

    // Chart|Health peer: sized for 6 factors (Volatility may arrive after refresh).
    final peerTopH = showHealth ? (isTablet ? 440.0 : 460.0) : chartH;
    final chart = PortfolioComparisonChartSection(
      key: ValueKey('compare_${portfolioId}_${selectedTimeFrame.code}'),
      height: isPhone ? chartH : peerTopH,
      portfolioId: portfolioId,
    );
    final fillPeers = !isPhone;
    // fillHeight only inside a fixed-height three-col band (web / ≥900).
    // On 600–899 tablet, unbounded fillHeight collapses Movers/Stress/What-If.
    final useThreeColBottom = isWeb || width >= 900;
    final fillBottom = useThreeColBottom;
    final movers = PortfolioTopMoversPanel(
      portfolioId: portfolioId,
      timeFrame: selectedTimeFrame,
      showTimeFrameSelector: false,
      compact: true,
      fillHeight: fillBottom,
    );
    final health = showHealth
        ? PortfolioHealthCard(
            key: ValueKey('health_$intelPortfolioId'),
            portfolioId: intelPortfolioId,
            compact: isPhone,
            fillHeight: fillPeers,
            padding: peerPadding,
          )
        : null;
    final risk = showRisk
        ? PortfolioRiskRadarCard(
            key: ValueKey('risk_$intelPortfolioId'),
            portfolioId: intelPortfolioId,
            fillHeight: fillPeers,
            padding: peerPadding,
          )
        : null;
    // Prefer Cubit holdings — avoid a second GET /holdings on Overview mount.
    List<PortfolioHolding>? xrayHoldings;
    try {
      final s = context.read<PortfolioCubit>().state;
      if (s is PortfolioLoaded &&
          (s.portfolioId == portfolioId ||
              s.portfolioId == intelPortfolioId) &&
          s.holdings.isNotEmpty) {
        xrayHoldings = s.holdings;
      }
    } catch (_) {}
    if (xrayHoldings == null) {
      xrayHoldings = ref.watch(portfolioHoldingsProvider(intelPortfolioId)).maybeWhen(
            data: (ph) => ph.holdings,
            orElse: () => null,
          );
    }
    final xray = showXray
        ? PortfolioXrayPanel(
            key: ValueKey('xray_$intelPortfolioId'),
            portfolioId: intelPortfolioId,
            fillHeight: fillPeers,
            padding: peerPadding,
            readOnly: isAggregate,
            bookTotalValueInr: bookTotalValueInr,
            holdings: xrayHoldings,
          )
        : null;
    // ExpansionTile "unhide" is mobile-only. Web/tablet show Stress + What-If open.
    final expandBottomIntel = !isPhone;
    final stress = showStress
        ? PortfolioStressCard(
            key: ValueKey('stress_$intelPortfolioId'),
            portfolioId: intelPortfolioId,
            initiallyExpanded: expandBottomIntel,
            fillHeight: fillBottom,
          )
        : null;
    final whatIf = showWhatIf
        ? PortfolioWhatIfCard(
            key: ValueKey('whatif_$intelPortfolioId'),
            portfolioId: intelPortfolioId,
            initiallyExpanded: expandBottomIntel,
            fillHeight: fillBottom,
          )
        : null;
    final allocation = showAllocation
        ? SizedBox(
            height: isPhone ? 650 : allocationH,
            child: const _AllocationPanelHost(),
          )
        : null;

    // Phone: Chart → Health → X-Ray → Risk → compact Movers → Stress ▸ → What-If ▸
    if (isPhone) {
      return [
        SizedBox(height: chartH, child: chart),
        const SizedBox(height: 12),
        if (health != null) ...[health, const SizedBox(height: 12)],
        if (xray != null) ...[xray, const SizedBox(height: 12)],
        if (allocation != null && xray == null) ...[
          allocation,
          const SizedBox(height: 12),
        ],
        if (risk != null) ...[risk, const SizedBox(height: 12)],
        if (widget.showBottomCards) ...[
          movers,
          const SizedBox(height: 12),
          if (stress != null) ...[stress, const SizedBox(height: 12)],
          if (whatIf != null) whatIf,
        ],
      ];
    }

    // Peer rows use fixed height bands — never IntrinsicHeight with ListViews
    // (X-Ray legend), which throws and blanks the Overview mid-section on web.
    final midH = isTablet ? 320.0 : 340.0;
    final rows = <Widget>[
      _twoCol(
        chart,
        health,
        leftFlex: 14,
        rightFlex: 10,
        stretch: true,
        forceHeight: peerTopH,
      ),
      const SizedBox(height: 16),
      if (xray != null || risk != null)
        _twoCol(
          xray ?? allocation,
          risk,
          leftFlex: 14,
          rightFlex: 10,
          stretch: true,
          forceHeight: midH,
        )
      else if (allocation != null)
        allocation,
    ];

    if (!widget.showBottomCards) return rows;

    // Web always, and tablet ≥900: Movers | Stress | What-If one equal-height band.
    // Narrow tablet 600–899 keeps Movers full-width then Stress|What-If.
    const bottomBandH = PortfolioTopMoversPanel.peerBandHeight;
    if (useThreeColBottom) {
      final bottom = <Widget>[
        Expanded(child: movers),
        if (stress != null) ...[
          const SizedBox(width: 16),
          Expanded(child: stress),
        ],
        if (whatIf != null) ...[
          const SizedBox(width: 16),
          Expanded(child: whatIf),
        ],
      ];
      rows.addAll([
        const SizedBox(height: 16),
        SizedBox(
          height: bottomBandH,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: bottom,
          ),
        ),
      ]);
      return rows;
    }

    rows.addAll([const SizedBox(height: 16), movers]);
    if (stress != null || whatIf != null) {
      rows.add(const SizedBox(height: 16));
      rows.add(_twoCol(stress, whatIf));
    }
    return rows;
  }

  Widget _twoCol(
    Widget? left,
    Widget? right, {
    int leftFlex = 1,
    int rightFlex = 1,
    bool stretch = false,
    double? forceHeight,
  }) {
    if (left == null && right == null) return const SizedBox.shrink();
    if (left == null) return right!;
    if (right == null) {
      if (forceHeight != null) {
        return SizedBox(height: forceHeight, child: left);
      }
      return left;
    }
    // Only stretch when we have an explicit height band. IntrinsicHeight +
    // ListView (X-Ray) crashes ("RenderViewport does not support intrinsic
    // dimensions") and blanks Overview mid-rows on web.
    final canStretch = stretch && forceHeight != null;
    final row = Row(
      crossAxisAlignment: canStretch
          ? CrossAxisAlignment.stretch
          : CrossAxisAlignment.start,
      children: [
        Expanded(flex: leftFlex, child: left),
        const SizedBox(width: 16),
        Expanded(flex: rightFlex, child: right),
      ],
    );
    if (forceHeight != null) {
      return SizedBox(height: forceHeight, child: row);
    }
    return row;
  }

  Widget _buildMetricStripSkeleton(
    BuildContext context, {
    required bool isPhone,
    required bool isTablet,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor = isDark
        ? Colors.white.withValues(alpha: 0.06)
        : Colors.black.withValues(alpha: 0.05);
    final highlightColor = isDark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.white.withValues(alpha: 0.7);
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: isPhone ? 2 : 4,
      childAspectRatio: isPhone ? 1.45 : (isTablet ? 1.7 : 2.0),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      children: List.generate(4, (index) {
        return Container(
          decoration: BoxDecoration(
            color: baseColor,
            borderRadius: BorderRadius.circular(18),
          ),
        )
            .animate(onPlay: (controller) => controller.repeat())
            .shimmer(
              duration: 1200.ms,
              delay: (100 * index).ms,
              color: highlightColor,
            );
      }),
    );
  }

  Widget _buildOverviewSkeleton(BuildContext context) {
    final resolved = ds.skeletonShimmerColors(
      context,
      accentColor: ds.ModuleColors.portfolio,
    );
    final baseColor = resolved.base;
    final highlightColor = resolved.highlight;
    final masterOn = ref.watch(portfolioIntelligenceOverviewEnabledProvider);

    Widget block(double h, {int delayMs = 400}) =>
        Container(
              height: h,
              decoration: BoxDecoration(
                color: baseColor,
                borderRadius: BorderRadius.circular(18),
              ),
            )
            .animate(onPlay: (c) => c.repeat())
            .shimmer(
              duration: 1200.ms,
              delay: delayMs.ms,
              color: highlightColor,
            );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isPhone = constraints.maxWidth < 600;
        final isTablet =
            constraints.maxWidth >= 600 && constraints.maxWidth < 1100;
        final isWeb = constraints.maxWidth >= 1100;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: isPhone ? 2 : 4,
                childAspectRatio: isPhone ? 1.45 : (isTablet ? 1.7 : 2.0),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                children: List.generate(4, (index) {
                  return Container(
                        decoration: BoxDecoration(
                          color: baseColor,
                          borderRadius: BorderRadius.circular(18),
                        ),
                      )
                      .animate(onPlay: (controller) => controller.repeat())
                      .shimmer(
                        duration: 1200.ms,
                        delay: (100 * index).ms,
                        color: highlightColor,
                      );
                }),
              ),
              const SizedBox(height: 24),
              if (masterOn) ...[
                if (isPhone) ...[
                  block(220, delayMs: 400),
                  const SizedBox(height: 12),
                  block(280, delayMs: 450),
                  const SizedBox(height: 12),
                  block(220, delayMs: 500),
                  const SizedBox(height: 12),
                  block(200, delayMs: 550),
                ] else if (isWeb) ...[
                  Row(
                    children: [
                      Expanded(flex: 2, child: block(340, delayMs: 400)),
                      const SizedBox(width: 16),
                      Expanded(flex: 1, child: block(340, delayMs: 450)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(child: block(300, delayMs: 500)),
                      const SizedBox(width: 16),
                      Expanded(child: block(300, delayMs: 550)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(child: block(260, delayMs: 600)),
                      const SizedBox(width: 16),
                      Expanded(child: block(260, delayMs: 650)),
                      const SizedBox(width: 16),
                      Expanded(child: block(260, delayMs: 700)),
                    ],
                  ),
                ] else ...[
                  Row(
                    children: [
                      Expanded(flex: 2, child: block(320, delayMs: 400)),
                      const SizedBox(width: 16),
                      Expanded(flex: 1, child: block(320, delayMs: 450)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(child: block(280, delayMs: 500)),
                      const SizedBox(width: 16),
                      Expanded(child: block(280, delayMs: 550)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  block(240, delayMs: 600),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(child: block(240, delayMs: 650)),
                      const SizedBox(width: 16),
                      Expanded(child: block(240, delayMs: 700)),
                    ],
                  ),
                ],
              ] else if (!isWeb)
                Column(
                  children: [
                    block(280, delayMs: 400),
                    const SizedBox(height: 16),
                    block(220, delayMs: 500),
                  ],
                )
              else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: Column(
                        children: [
                          block(420, delayMs: 400),
                          const SizedBox(height: 16),
                          block(280, delayMs: 450),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(flex: 1, child: block(716, delayMs: 500)),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Allocation host + legacy desktop row (chart+movers | allocation)
// ---------------------------------------------------------------------------
class _AllocationPanelHost extends StatelessWidget {
  const _AllocationPanelHost();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PortfolioCubit, PortfolioState>(
      builder: (context, portfolioState) {
        final holdings = portfolioState is PortfolioLoaded
            ? portfolioState.holdings
            : null;
        final portfolioId = portfolioState is PortfolioLoaded
            ? portfolioState.portfolioId
            : null;
        return BlocBuilder<PortfolioAnalyticsCubit, PortfolioAnalyticsState>(
          builder: (context, state) {
            void retry() {
              if (portfolioId == null || portfolioId.isEmpty) return;
              context.read<PortfolioAnalyticsCubit>().loadAnalytics(
                portfolioId,
              );
            }

            if (state is PortfolioAnalyticsLoading) {
              return const AllocationPanelWidget(isLoading: true);
            } else if (state is PortfolioAnalyticsLoaded) {
              final isLoading = state.isLoadingType(
                AnalyticsDataType.sectorAllocation,
              );
              final error = state.getErrorForType(
                AnalyticsDataType.sectorAllocation,
              );
              return AllocationPanelWidget(
                sectorAllocation: state.sectorAllocation,
                marketCapAllocation: state.marketCapAllocation,
                holdings: holdings,
                isLoading: isLoading,
                error: error,
                onRetry: error == null ? null : retry,
              );
            } else if (state is PortfolioAnalyticsError) {
              return AllocationPanelWidget(
                error: state.message,
                onRetry: retry,
              );
            }
            return const AllocationPanelWidget(isLoading: true);
          },
        );
      },
    );
  }
}

class _ChartMoversAllocationRow extends StatelessWidget {
  const _ChartMoversAllocationRow({
    required this.portfolioId,
    required this.selectedTimeFrame,
  });

  final String portfolioId;
  final ds.TimeFrame selectedTimeFrame;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PortfolioComparisonChartSection(
                key: ValueKey(
                  'compare_${portfolioId}_${selectedTimeFrame.code}',
                ),
                height: 360,
                portfolioId: portfolioId,
              ),
              const SizedBox(height: 16),
              PortfolioTopMoversPanel(
                portfolioId: portfolioId,
                timeFrame: selectedTimeFrame,
                showTimeFrameSelector: false,
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        const Expanded(
          flex: 1,
          child: SizedBox(height: 720, child: _AllocationPanelHost()),
        ),
      ],
    );
  }
}
