import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:am_auth_ui/am_auth_ui.dart';
import 'package:am_design_system/am_design_system.dart';
import '../../converters/year_calendar_converter.dart';
import '../../../trade_calendar_providers.dart';
import '../../cubit/trade_calendar_cubit.dart';
import '../../cubit/trade_calendar_state.dart';
import '../../models/trade_calendar_view_model.dart';

/// Simple trade event model for display purposes
class SimpleTradeEvent {
  const SimpleTradeEvent({
    required this.date,
    required this.title,
    required this.pnl,
    required this.tradeCount,
    required this.winCount,
    required this.symbol,
    this.trades = const [],
    this.totalVolume,
    this.avgHoldingTime,
  });

  final DateTime date;
  final String title;
  final double pnl;
  final int tradeCount;
  final int winCount;
  final String symbol;
  final List<Map<String, dynamic>> trades;
  final double? totalVolume;
  final Duration? avgHoldingTime;

  bool get isProfit => pnl >= 0;
  double get winRate => tradeCount > 0 ? winCount / tradeCount : 0.0;
  int get lossCount => tradeCount - winCount;
}

/// Enhanced Trade Calendar Analytics Web Page using Cubit and Universal Templates
class TradeCalendarAnalyticsWebPage extends ConsumerStatefulWidget {
  const TradeCalendarAnalyticsWebPage({ required this.portfolioId, super.key});

    final String portfolioId;

  @override
  ConsumerState<TradeCalendarAnalyticsWebPage> createState() => _TradeCalendarAnalyticsWebPageState();
}

class _TradeCalendarAnalyticsWebPageState extends ConsumerState<TradeCalendarAnalyticsWebPage>
    with TickerProviderStateMixin {
  // Year/month — resolved from latest trade activity on init
  late int _selectedYear;
  int _focusMonth = DateTime.now().month;
  var _didResolveInitial = false;
  var _initializationStarted = false;
  int _initializationGeneration = 0;

  @override
  void initState() {
    super.initState();

    final existingCubit = ref.read(tradeCalendarCubitProvider(widget.portfolioId)).asData?.value;
    if (existingCubit != null && existingCubit.state is TradeCalendarLoaded) {
      _selectedYear = existingCubit.navigationState.year;
      _focusMonth = existingCubit.navigationState.month ?? DateTime.now().month;
      _didResolveInitial = true;
      _initializationStarted = true;
    } else {
      // Placeholder until latest-activity resolves (avoids flashing wrong year).
      _selectedYear = DateTime.now().year;

      // Initialize cubit after the frame is built
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _initializeTradeCalendar();
      });
    }
  }

  @override
  void didUpdateWidget(TradeCalendarAnalyticsWebPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.portfolioId != oldWidget.portfolioId) {
      _initializationStarted = false;
      _didResolveInitial = false;
      _selectedYear = DateTime.now().year;
      _initializeTradeCalendar();
    }
  }

  /// Initialize trade calendar on the user's latest trade year/month.
  Future<void> _initializeTradeCalendar() async {
    if (!mounted || _initializationStarted) return;
    _initializationStarted = true;
    final generation = ++_initializationGeneration;
    final portfolioId = widget.portfolioId;
    final auth = context.read<AuthCubit?>()?.state;

    try {
      final cubit = await ref.read(tradeCalendarCubitProvider(portfolioId).future);
      if (!mounted || generation != _initializationGeneration) return;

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
    } catch (_) {
      if (!mounted || generation != _initializationGeneration) return;
      _initializationStarted = false;
      rethrow;
    }
  }

  /// Handle date selection changes through Cubit
  void _onDateSelectionChanged(DateSelection selection, TradeCalendarCubit cubit) {
    // Check if this is a year change event
    final isYearChange = selection.metadata?['yearChange'] == true;

    if (isYearChange) {
      final newYear = selection.metadata?['year'] as int?;
      if (newYear != null && newYear != _selectedYear) {
        setState(() {
          _selectedYear = newYear;
        });
        // Navigate to the new year
        cubit.navigateToYearly( portfolioId: widget.portfolioId, year: newYear);
        return;
      }
    }

    // Apply filter through Cubit
    cubit.applyDateFilter( portfolioId: widget.portfolioId, dateSelection: selection);

    // Show user feedback
    _showDateSelectionFeedback(selection);
  }

  /// Show date selection feedback to user
  void _showDateSelectionFeedback(DateSelection selection) {
    final colors = context.colors;
    final accent = ModuleColorProvider.maybeOf(context) ??
        Theme.of(context).colorScheme.primary;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(Icons.calendar_today, color: colors.actionPrimaryFg, size: 18),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                'Date filter updated: ${selection.description}',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colors.actionPrimaryFg,
                      fontWeight: FontWeight.w500,
                    ),
              ),
            ),
          ],
        ),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
        backgroundColor: accent,
        shape: RoundedRectangleBorder(borderRadius: AppRadii.button),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cubitAsync = ref.watch(tradeCalendarCubitProvider(widget.portfolioId));

    return cubitAsync.when(
      data: (cubit) => Scaffold(
        appBar: _buildAppBar(context, cubit),
        body: BlocBuilder<TradeCalendarCubit, TradeCalendarState>(
          bloc: cubit,
          builder: (context, state) => switch (state) {
            TradeCalendarLoading() => _buildLoadingState(context, state.isRefresh),
            TradeCalendarLoaded() => _buildMainContent(context, state.viewModel, cubit),
            TradeCalendarError() => _buildErrorState(context, cubit, state.message),
            TradeCalendarFiltering() => _buildFilteringState(context, state.currentData.viewModel, cubit),
            TradeCalendarRefreshing() => _buildRefreshingState(context, state.currentData.viewModel, cubit),
            _ => _buildInitialState(context, cubit),
          },
        ),
      ),
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, stack) => Scaffold(body: Center(child: Text('Error initializing calendar: $error'))),
    );
  }

  /// Build enhanced app bar with actions
  PreferredSizeWidget _buildAppBar(BuildContext context, TradeCalendarCubit cubit) => AppBar(
    toolbarHeight: 0, // Hide the app bar
    elevation: 0,
    backgroundColor: Theme.of(context).colorScheme.surface,
  );

  /// Build loading state with progress indication
  Widget _buildLoadingState(BuildContext context, bool isRefresh) => Center(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const CircularProgressIndicator(),
        const SizedBox(height: 16),
        Text(
          isRefresh ? 'Refreshing trade data...' : 'Loading trade calendar...',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Text(
          'Analyzing your trading patterns',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: context.colors.textSecondary),
        ),
      ],
    ),
  );

  /// Build main content with universal calendar integration
  Widget _buildMainContent(BuildContext context, TradeCalendarViewModel viewModel, TradeCalendarCubit cubit) {
    // Convert entity data to year calendar data using selected year
    final entityData = cubit.currentEntityData;
    final yearCalendarData = entityData != null
        ? YearCalendarConverter.convertToMonthsData(
            entity: entityData,
            portfolioId: widget.portfolioId,
            year: _selectedYear,
          )
        : null;

    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: UniversalCalendarWidget(
              onDateSelectionChanged: (selection) => _onDateSelectionChanged(selection, cubit),
              context: 'trade_analytics',
              templateType: CalendarTemplateType.full,
              title: 'Trading Analytics Calendar',
              cardConfigs: cubit.getUniversalCardConfigs(),
              enableCardView: false,
              dataProvider: TradeCalendarDataProvider(
                portfolioId: widget.portfolioId,
              ),
              yearCalendarData: yearCalendarData,
              currentYear: _selectedYear,
              initialMonth: _didResolveInitial ? _focusMonth : 1,
              showYearCalendar: true,
            ).animate().fadeIn(duration: 600.ms, delay: 200.ms).scale(curve: Curves.easeOutQuad),
          ),
        ),
      ],
    );
  }

  /// Build filtering state with overlay
  Widget _buildFilteringState(BuildContext context, TradeCalendarViewModel viewModel, TradeCalendarCubit cubit) =>
      Stack(
        children: [
          _buildMainContent(context, viewModel, cubit),
          Container(
            color: context.shadow(0.1),
            child: const Center(
              child: Card(
                child: Padding(
                  padding: EdgeInsets.all(AppSpacing.md),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(width: AppSpacing.md),
                      Text('Applying filter...'),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      );

  /// Build refreshing state with indicator
  Widget _buildRefreshingState(BuildContext context, TradeCalendarViewModel viewModel, TradeCalendarCubit cubit) =>
      Stack(
        children: [
          _buildMainContent(context, viewModel, cubit),
          Positioned(
            top: 16,
            right: 16,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: ModuleColorProvider.maybeOf(context) ??
                            Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text('Updating...'),
                  ],
                ),
              ),
            ),
          ),
        ],
      );

  /// Build initial state
  Widget _buildInitialState(BuildContext context, TradeCalendarCubit cubit) {
    // A cubit can become available after this page's first post-frame callback.
    // Retry through the same guarded initializer so opening the Calendar tab never
    // requires a manual "Load Calendar" action.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _initializeTradeCalendar();
      }
    });

    return _buildLoadingState(context, false);
  }

  /// Build error state with retry option
  Widget _buildErrorState(BuildContext context, TradeCalendarCubit cubit, String message) => Center(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.error_outline, size: 64, color: context.colors.statusError),
        const SizedBox(height: AppSpacing.md),
        Text('Failed to load calendar data', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: AppSpacing.sm),
        Text(
          message,
          style: TextStyle(color: context.colors.statusError),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.lg),
        AppButton(
          text: 'Retry',
          icon: Icons.refresh_rounded,
          type: AppButtonType.primary,
          backgroundColor:
              ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade,
          textColor: context.colors.actionPrimaryFg,
          height: 40,
          onPressed: () => cubit.retryLoad(portfolioId: widget.portfolioId),
        ),
      ],
    ),
  );

}
