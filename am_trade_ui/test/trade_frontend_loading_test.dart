import 'dart:async';

import 'package:am_trade_ui/features/trade/internal/data/datasources/portfolio_overview_data_source.dart';
import 'package:am_trade_ui/features/trade/internal/data/dtos/portfolio_summary_response_dto.dart';
import 'package:am_trade_ui/features/trade/internal/domain/entities/calendar_latest_activity.dart';
import 'package:am_trade_ui/features/trade/internal/domain/entities/trade_calendar.dart';
import 'package:am_trade_ui/features/trade/internal/domain/entities/trade_controller_entities.dart';
import 'package:am_trade_ui/features/trade/internal/domain/entities/trade_holding.dart';
import 'package:am_trade_ui/features/trade/internal/domain/entities/trade_portfolio.dart';
import 'package:am_trade_ui/features/trade/internal/domain/entities/trade_valuation.dart';
import 'package:am_trade_ui/features/trade/internal/domain/repositories/trade_controller_repository.dart';
import 'package:am_trade_ui/features/trade/internal/domain/repositories/trade_repository.dart';
import 'package:am_trade_ui/features/trade/internal/domain/usecases/get_calendar_latest_activity.dart';
import 'package:am_trade_ui/features/trade/presentation/cubit/trade_calendar_cubit.dart';
import 'package:am_trade_ui/features/trade/presentation/cubit/trade_calendar_state.dart';
import 'package:am_trade_ui/features/trade/presentation/mobile/pages/trade_calendar_analytics_mobile_page.dart';
import 'package:am_trade_ui/features/trade/presentation/models/trade_portfolio_view_model.dart';
import 'package:am_trade_ui/features/trade/providers/portfolio_overview_providers.dart';
import 'package:am_trade_ui/features/trade/providers/trade_internal_providers.dart';
import 'package:am_trade_ui/features/trade/trade_calendar_providers.dart';
import 'package:am_trade_ui/features/trade/trade_controller_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('holdings shows the saved trade before live price and both P&Ls', () async {
    final repository = _DelayedHoldingValuations();
    final container = ProviderContainer(overrides: [
      tradeRepositoryProvider.overrideWith((ref) async => repository),
    ]);
    addTearDown(container.dispose);
    final provider = tradeHoldingsStreamProvider('fixture');
    final live = Completer<(double?, double?, double?, double?)>();
    container.listen(provider, (_, next) {
      final row = next.asData?.value.holdings.single;
      if (row?.currentPrice == 110 && !live.isCompleted) {
        live.complete((row!.currentPrice, row.currentValue, row.profitLoss, row.todayProfitLoss));
      }
    });

    final initial = (await container.read(provider.future)).holdings.single;
    expect(initial.entryPrice, 90);
    expect(initial.currentPrice, isNull);
    expect(initial.profitLoss, isNull);
    repository.valuations.complete(const {
      'trade': TradeValuation(currentPrice: 110, profitLoss: 200, todayProfitLoss: 100),
    });
    expect(await live.future, (110.0, 1100.0, 200.0, 100.0));
  });

  testWidgets('calendar ignores an older portfolio lookup after switching',
      (tester) async {
    final first = _ControlledCalendarCubit();
    final second = _ControlledCalendarCubit();
    final selectedPortfolio = ValueNotifier('first');
    addTearDown(selectedPortfolio.dispose);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        tradeCalendarCubitProvider.overrideWith(
          (ref, id) async => id == 'first' ? first : second,
        ),
      ],
      child: MaterialApp(
        home: ValueListenableBuilder<String>(
          valueListenable: selectedPortfolio,
          builder: (context, id, child) =>
              TradeCalendarAnalyticsMobilePage(portfolioId: id),
        ),
      ),
    ));
    await tester.pump();
    expect(first.requested, ['first']);

    selectedPortfolio.value = 'second';
    await tester.pump();
    await tester.pump();
    expect(second.requested, ['second']);

    second.target.complete(const CalendarOpenTarget(year: 2026, month: 12));
    await tester.pump();
    first.target.complete(const CalendarOpenTarget(year: 2025, month: 3));
    await tester.pump();

    expect(second.opened, [('second', 2026)]);
    expect(first.opened, isEmpty);
  });

  test('portfolio cards and fast summaries appear before a slow summary',
      () async {
    final source = _ControlledSummaries();
    final container = ProviderContainer(overrides: [
      tradePortfoliosStreamProvider.overrideWith((ref) => Stream.value([
            TradePortfolioViewModel.fromEntity(
              const TradePortfolio(id: 'slow', name: 'Slow', netProfitLoss: 25),
            ),
            TradePortfolioViewModel.fromEntity(
              const TradePortfolio(id: 'fast', name: 'Fast'),
            ),
          ])),
      portfolioOverviewDataSourceProvider.overrideWith((ref) async => source),
    ]);
    addTearDown(container.dispose);
    container.listen(enrichedTradePortfoliosProvider, (_, __) {});

    final initial =
        await container.read(enrichedTradePortfoliosProvider.future);
    expect(initial.map((card) => card.id), ['slow', 'fast']);
    expect(initial.every((card) => card.isLiveSummaryLoading), isTrue);
    expect(initial[0].displayGainLoss, '…');
    expect(initial[0].netProfitLoss, 25);

    final fastShown = Completer<void>();
    final allShown = Completer<void>();
    container.listen(enrichedTradePortfoliosProvider, (_, next) {
      final cards = next.asData?.value;
      if (cards == null) return;
      if (cards[0].isLiveSummaryLoading && !cards[1].isLiveSummaryLoading) {
        fastShown.complete();
      }
      if (cards.every((card) => !card.isLiveSummaryLoading)) {
        allShown.complete();
      }
    });

    source.fast.complete(const PortfolioSummaryResponseDto(
      totalValue: 100,
      totalGainLoss: 10,
      totalAssets: 1,
      gainersCount: 1,
    ));
    await fastShown.future;
    expect(
      container
          .read(enrichedTradePortfoliosProvider)
          .requireValue[1]
          .totalValue,
      100,
    );
    source.slow.complete(const PortfolioSummaryResponseDto(
      totalValue: 200,
      totalGainLoss: 20,
      totalAssets: 1,
      gainersCount: 1,
    ));
    await allShown.future;
    final finalCards =
        container.read(enrichedTradePortfoliosProvider).requireValue;
    expect(finalCards[0].totalGainLoss, 20);
    expect(finalCards[0].netProfitLoss, 25);
    expect(initial[0].isLiveSummaryLoading, isTrue);
  });

  test('an empty portfolio list does not request live enrichment', () async {
    final container = ProviderContainer(overrides: [
      tradePortfoliosStreamProvider.overrideWith(
        (ref) => Stream.value(const []),
      ),
      portfolioOverviewDataSourceProvider.overrideWith(
        (ref) => throw StateError('Unexpected live enrichment'),
      ),
    ]);
    addTearDown(container.dispose);
    container.listen(enrichedTradePortfoliosProvider, (_, __) {});
    expect(
        await container.read(enrichedTradePortfoliosProvider.future), isEmpty);
  });

  test('a failed live summary still uses the holdings overlay fallback',
      () async {
    final source = _FallbackSummaries();
    final container = ProviderContainer(overrides: [
      tradePortfoliosStreamProvider.overrideWith((ref) => Stream.value([
            TradePortfolioViewModel.fromEntity(
              const TradePortfolio(id: 'fixture', name: 'Fixture'),
            ),
          ])),
      portfolioOverviewDataSourceProvider.overrideWith((ref) async => source),
    ]);
    addTearDown(container.dispose);
    final settled = Completer<(double, double)>();
    container.listen(enrichedTradePortfoliosProvider, (_, next) {
      final card = next.asData?.value.single;
      if (card != null && !card.isLiveSummaryLoading) {
        settled.complete((card.totalValue, card.totalGainLoss));
      }
    });

    expect(await settled.future, (250.0, -12.0));
    expect(source.summaryCalls, 1);
    expect(source.overlayCalls, 1);
  });

  test('calendar shares only requests for the same user and portfolio',
      () async {
    final repository = _ControlledCalendarRepository();
    final latest = GetCalendarLatestActivity(repository);
    final a = latest('portfolio-a', userId: 'user-a');
    expect(latest('portfolio-a', userId: 'user-a'), same(a));
    final b = latest('portfolio-b', userId: 'user-a');
    final otherUser = latest('portfolio-a', userId: 'user-b');
    expect(repository.requests, hasLength(3));

    final activity = CalendarLatestActivity(
      lastTradeDate: DateTime(2026, 12, 3),
      year: 2026,
      month: 12,
    );
    repository.requests[1].complete(activity);
    expect(await b, same(activity));
    repository.requests[0].complete(null);
    repository.requests[2].complete(null);
    await Future.wait([a, otherUser]);
    expect(await latest('portfolio-b', userId: 'user-a'), same(activity));
    expect(await latest('portfolio-a', userId: 'user-a'), isNull);
    expect(repository.requests, hasLength(3));
  });

  test(
      'calendar invalidation prevents an older request from repopulating cache',
      () async {
    final repository = _ControlledCalendarRepository();
    final latest = GetCalendarLatestActivity(repository);
    final old = latest('fixture', userId: 'user');
    latest.invalidate('fixture');
    final fresh = latest('fixture', userId: 'user');
    final activity = CalendarLatestActivity(
      lastTradeDate: DateTime(2026, 12, 3),
      year: 2026,
      month: 12,
    );
    repository.requests[1].complete(activity);
    await fresh;
    repository.requests[0].complete(null);
    await old;
    expect(await latest('fixture', userId: 'user'), same(activity));
    expect(repository.requests, hasLength(2));
  });

  test(
      'tradeCalendarCubitProvider skips eager portfolio trade list fetch and refreshes only on mutation',
      () async {
    final mutations = StreamController<String>.broadcast();
    addTearDown(mutations.close);
    var watchDetailsCalled = false;
    var rangeCalls = 0;

    final tradeRepo = _FakeCalendarRangeRepository(
      onDateRange: () {
        rangeCalls++;
        return TradeCalendar.empty('', 'p1');
      },
    );
    final controllerRepo = _FakeMutationControllerRepository(
      mutations: mutations.stream,
      onWatchDetails: () {
        watchDetailsCalled = true;
      },
    );

    final container = ProviderContainer(overrides: [
      tradeRepositoryProvider.overrideWith((ref) async => tradeRepo),
      tradeControllerRepositoryProvider.overrideWith((ref) async => controllerRepo),
    ]);
    addTearDown(container.dispose);

    final provider = tradeCalendarCubitProvider('p1');
    final firstVisit = container.listen(provider, (_, __) {});
    final cubit = await container.read(provider.future);
    await cubit.navigateToYearly(portfolioId: 'p1', year: 2026);

    expect(watchDetailsCalled, isFalse);
    expect(rangeCalls, 1);

    // Emitting a mutation for p1 triggers one calendar refresh once loaded.
    mutations.add('p1');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(rangeCalls, 2);

    firstVisit.close();
    await container.pump();
    container.listen(provider, (_, __) {});
    expect(await container.read(provider.future), same(cubit));
    expect(rangeCalls, 2);

    container.invalidate(tradeRepositoryProvider);
    expect(await container.read(provider.future), isNot(same(cubit)));
  });
}

class _DelayedHoldingValuations implements TradeRepository {
  final valuations = Completer<Map<String, TradeValuation>>();

  @override
  Stream<TradeHoldings> watchTradeHoldings(String portfolioId) => Stream.value(
        TradeHoldings(userId: 'fixture-user', portfolioId: portfolioId, content: [
          TradeDetails.empty().copyWith(
            tradeId: 'trade', portfolioId: portfolioId,
            entryInfo: const EntryExitInfo(price: 90, quantity: 10),
          ),
        ]),
      );

  @override
  Future<Map<String, TradeValuation>> getOpenTradeValuations(Iterable<TradeDetails> trades) {
    expect(trades.map((trade) => trade.tradeId), ['trade']);
    return valuations.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ControlledSummaries implements PortfolioOverviewDataSource {
  final slow = Completer<PortfolioSummaryResponseDto?>();
  final fast = Completer<PortfolioSummaryResponseDto?>();

  @override
  Future<PortfolioSummaryResponseDto?> getPortfolioSummary(
          String portfolioId) =>
      portfolioId == 'slow' ? slow.future : fast.future;

  @override
  Future<Map<String, PortfolioHoldingDayOverlay>> getHoldingDayOverlays(
    String portfolioId,
  ) async =>
      throw StateError('Unexpected holdings fallback');
}

class _ControlledCalendarRepository implements TradeRepository {
  final requests = <Completer<CalendarLatestActivity?>>[];

  @override
  Future<CalendarLatestActivity?> getCalendarLatestActivity(
      String portfolioId) {
    final request = Completer<CalendarLatestActivity?>();
    requests.add(request);
    return request.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCalendarRangeRepository implements TradeRepository {
  _FakeCalendarRangeRepository({required this.onDateRange});

  final TradeCalendar Function() onDateRange;

  @override
  Future<TradeCalendar> getTradeCalendarByDateRange(
    String portfolioId, {
    required DateTime startDate,
    required DateTime endDate,
  }) async =>
      onDateRange();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeMutationControllerRepository implements TradeControllerRepository {
  _FakeMutationControllerRepository({
    required this.mutations,
    required this.onWatchDetails,
  });

  final Stream<String> mutations;
  final void Function() onWatchDetails;

  @override
  Stream<String> watchPortfolioMutations() => mutations;

  @override
  Stream<List<TradeDetails>> watchTradeDetailsByPortfolio(String portfolioId) {
    onWatchDetails();
    return const Stream.empty();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FallbackSummaries implements PortfolioOverviewDataSource {
  int summaryCalls = 0;
  int overlayCalls = 0;

  @override
  Future<PortfolioSummaryResponseDto?> getPortfolioSummary(
      String portfolioId) async {
    summaryCalls++;
    throw StateError('Live summary unavailable');
  }

  @override
  Future<Map<String, PortfolioHoldingDayOverlay>> getHoldingDayOverlays(
    String portfolioId,
  ) async {
    overlayCalls++;
    return const {
      'FIXTURE':
          PortfolioHoldingDayOverlay(currentValue: 250, todayChange: -12),
    };
  }
}

class _ControlledCalendarCubit implements TradeCalendarCubit {
  final target = Completer<CalendarOpenTarget>();
  final requested = <String>[];
  final opened = <(String, int?)>[];

  @override
  TradeCalendarState get state => const TradeCalendarLoading();

  @override
  Stream<TradeCalendarState> get stream => const Stream.empty();

  @override
  Future<CalendarOpenTarget> resolveLatestOpenTarget({
    required String portfolioId,
    String? userId,
  }) {
    requested.add(portfolioId);
    return target.future;
  }

  @override
  Future<void> navigateToYearly(
      {required String portfolioId, int? year}) async {
    opened.add((portfolioId, year));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
