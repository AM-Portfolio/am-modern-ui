import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:am_auth_ui/am_auth_ui.dart';
import 'package:am_common/am_common.dart';
import 'package:am_design_system/am_design_system.dart';
import '../../converters/year_calendar_converter.dart';
import '../../../trade_calendar_providers.dart';
import '../../cubit/trade_calendar_cubit.dart';
import '../../cubit/trade_calendar_state.dart';

/// Trade Calendar Analytics Mobile Page with Year Calendar
class TradeCalendarAnalyticsMobilePage extends ConsumerStatefulWidget {
  const TradeCalendarAnalyticsMobilePage(
      {required this.portfolioId, super.key});

  final String portfolioId;

  @override
  ConsumerState<TradeCalendarAnalyticsMobilePage> createState() =>
      _TradeCalendarAnalyticsMobilePageState();
}

class _TradeCalendarAnalyticsMobilePageState
    extends ConsumerState<TradeCalendarAnalyticsMobilePage> {
  int _selectedYear = DateTime.now().year;
  int _focusMonth = DateTime.now().month;
  bool _didResolveInitial = false;
  int _initializationGeneration = 0;

  @override
  void initState() {
    super.initState();
    // Initialize cubit after the frame is built
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initializeTradeCalendar();
    });
  }

  @override
  void didUpdateWidget(TradeCalendarAnalyticsMobilePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.portfolioId == oldWidget.portfolioId) return;
    _didResolveInitial = false;
    _initializeTradeCalendar();
  }

  /// Initialize trade calendar on the user's latest trade year/month.
  Future<void> _initializeTradeCalendar() async {
    if (!mounted) return;
    final generation = ++_initializationGeneration;
    final portfolioId = widget.portfolioId;
    final auth = context.read<AuthCubit?>()?.state;
    final TradeCalendarCubit cubit;
    try {
      cubit = await ref.read(tradeCalendarCubitProvider(portfolioId).future);
    } catch (_) {
      // The provider error is already displayed by build.
      return;
    }
    if (!mounted || generation != _initializationGeneration) return;

    if (cubit.state is TradeCalendarLoaded) {
      setState(() {
        _selectedYear = cubit.navigationState.year;
        _focusMonth = cubit.navigationState.month ?? DateTime.now().month;
        _didResolveInitial = true;
      });
      return;
    }

    final target = await cubit.resolveLatestOpenTarget(
      portfolioId: portfolioId,
      userId: auth is Authenticated ? auth.user.id : null,
    );
    if (!mounted || generation != _initializationGeneration) return;
    setState(() {
      _selectedYear = target.year;
      _focusMonth = target.month;
      _didResolveInitial = true;
    });
    await cubit.navigateToYearly(portfolioId: portfolioId, year: target.year);
  }

  @override
  Widget build(BuildContext context) {
    final portfolioId = widget.portfolioId;
    final cubitAsyncValue = ref.watch(tradeCalendarCubitProvider(portfolioId));

    return cubitAsyncValue.when(
      data: (cubit) => RefreshIndicator(
        onRefresh: () async {
          cubit.navigateToYearly(
              portfolioId: widget.portfolioId, year: _selectedYear);
          await Future.delayed(const Duration(milliseconds: 500));
        },
        child: BlocBuilder<TradeCalendarCubit, TradeCalendarState>(
          bloc: cubit,
          builder: (context, state) => switch (state) {
            TradeCalendarLoading() => const Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('Loading calendar...')
                  ],
                ),
              ),
            TradeCalendarLoaded() => _buildCalendarState(
                context,
                cubit,
                currentData: state,
              ),
            TradeCalendarRefreshing(:final currentData) => _buildCalendarState(
                context,
                cubit,
                currentData: currentData,
                isRefreshing: true,
              ),
            TradeCalendarError() => Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.error_outline,
                        size: 64,
                        color:
                            context.colors.statusError.withValues(alpha: 0.5)),
                    const SizedBox(height: 16),
                    Text('Error: ${state.message}'),
                    const SizedBox(height: AppSpacing.md),
                    AppButton(
                      text: 'Retry',
                      icon: Icons.refresh_rounded,
                      type: AppButtonType.primary,
                      backgroundColor:
                          ModuleColorProvider.maybeOf(context) ??
                              ModuleColors.trade,
                      textColor: context.colors.actionPrimaryFg,
                      height: 40,
                      onPressed: () {
                        cubit.retryLoad(portfolioId: widget.portfolioId);
                      },
                    ),
                  ],
                ),
              ),
            _ => const Center(child: CircularProgressIndicator()),
          },
        ),
      ),
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) =>
          Center(child: Text('Error initializing calendar: $error')),
    );
  }

  Widget _buildCalendarState(
    BuildContext context,
    TradeCalendarCubit cubit, {
    required TradeCalendarLoaded currentData,
    bool isRefreshing = false,
  }) =>
      Stack(
        fit: StackFit.expand,
        children: [
          _buildCalendarView(context, cubit, currentData: currentData),
          if (isRefreshing)
            const Align(
              alignment: Alignment.topCenter,
              child: LinearProgressIndicator(minHeight: 2),
            ),
        ],
      );

  Widget _buildCalendarView(
    BuildContext context,
    TradeCalendarCubit cubit, {
    required TradeCalendarLoaded currentData,
  }) {
    // Convert entity data to year calendar format
    final entityData = currentData.entityData;

    // Include latest-trade year even when older than the previous now-2 window.
    final nowYear = DateTime.now().year;
    final startYear = math.min(_selectedYear, nowYear - 2);
    final endYear = math.max(_selectedYear, nowYear);
    final yearsData = <int, Map<int, CalendarMonthData>>{};
    for (var y = startYear; y <= endYear; y++) {
      yearsData[y] = YearCalendarConverter.convertToMonthsData(
        entity: entityData,
        portfolioId: widget.portfolioId,
        year: y,
      );
    }

    final yearCalendarData =
        yearsData[_selectedYear] ?? yearsData[nowYear] ?? {};

    return Column(
      children: [
        Expanded(
          child: YearCalendarWidget(
            // Remount once after latest-activity resolve so scroll lands on year+month.
            // Keep key stable afterward so year picker changes use didUpdateWidget.
            key: ValueKey(
              _didResolveInitial
                  ? 'trade-year-cal-ready-${widget.portfolioId}-$_focusMonth'
                  : 'trade-year-cal-pending-${widget.portfolioId}',
            ),
            year: _selectedYear,
            initialMonth: _didResolveInitial ? _focusMonth : 1,
            monthsData: yearCalendarData,
            yearsData: yearsData,
            config: YearCalendarConfig(
              compactMode: true,
              onDayTap: (date, dayData) {
                _showDayDetails(context, date, dayData);
              },
            ),
            onYearChanged: (newYear) {
              if (newYear == _selectedYear) return;
              setState(() {
                _selectedYear = newYear;
              });
              cubit.navigateToYearly(
                portfolioId: widget.portfolioId,
                year: newYear,
              );
            },
          ),
        ),
      ],
    );
  }

  void _showDayDetails(
      BuildContext context, DateTime date, CalendarDayData dayData) {
    final currencySymbol = ref.read(userCurrencyProvider).symbol;
    final colors = context.colors;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.cardSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadii.xl),
        ),
      ),
      builder: (sheetContext) => Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle bar
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: AppSpacing.md),
                decoration: BoxDecoration(
                  color: colors.border.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                ),
              ),
            ),
            Text(
              '${date.day}/${date.month}/${date.year}',
              style: sheetContext.text.pageTitle(compact: true).copyWith(
                    color: colors.textPrimary,
                  ),
            ),
            const SizedBox(height: AppSpacing.md),
            _buildStatRow(
              sheetContext,
              'Trades',
              dayData.tradeCount.toString(),
              Icons.swap_horiz,
            ),
            const SizedBox(height: AppSpacing.sm),
            _buildStatRow(
              sheetContext,
              'P&L',
              dayData.pnl >= 0
                  ? '+$currencySymbol${dayData.pnl.toStringAsFixed(2)}'
                  : '-$currencySymbol${dayData.pnl.abs().toStringAsFixed(2)}',
              Icons.trending_up,
              color: dayData.pnl >= 0
                  ? colors.marketPositiveIndicator
                  : colors.marketNegativeIndicator,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatRow(
          BuildContext context, String label, String value, IconData icon,
          {Color? color}) =>
      Row(
        children: [
          Icon(icon,
              size: 20,
              color: color ??
                  (ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade)),
          const SizedBox(width: AppSpacing.sm),
          Text(label,
              style: context.text.body(compact: true).copyWith(
                    color: context.colors.textSecondary,
                  )),
          const Spacer(),
          Text(
            value,
            style: context.text.sectionTitle(compact: true).copyWith(
                  fontWeight: FontWeight.bold,
                  color: color ?? context.colors.textPrimary,
                ),
          ),
        ],
      );
}
