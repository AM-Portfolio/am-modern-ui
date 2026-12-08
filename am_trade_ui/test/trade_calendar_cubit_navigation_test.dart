import 'dart:async';

import 'package:am_trade_ui/features/trade/internal/domain/entities/calendar_latest_activity.dart';
import 'package:am_trade_ui/features/trade/internal/domain/entities/trade_calendar.dart';
import 'package:am_trade_ui/features/trade/internal/domain/entities/trade_controller_entities.dart';
import 'package:am_trade_ui/features/trade/internal/domain/entities/trade_valuation.dart';
import 'package:am_trade_ui/features/trade/internal/domain/repositories/trade_repository.dart';
import 'package:am_trade_ui/features/trade/internal/domain/usecases/get_calendar_latest_activity.dart';
import 'package:am_trade_ui/features/trade/internal/domain/usecases/get_trade_calendar.dart';
import 'package:am_trade_ui/features/trade/internal/domain/usecases/get_trade_calendar_by_date_range.dart';
import 'package:am_trade_ui/features/trade/internal/domain/usecases/get_trade_calendar_by_day.dart';
import 'package:am_trade_ui/features/trade/internal/domain/usecases/get_trade_calendar_by_month.dart';
import 'package:am_trade_ui/features/trade/presentation/cubit/trade_calendar_cubit.dart';
import 'package:am_trade_ui/features/trade/presentation/cubit/trade_calendar_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('calendar updates P&L after loading and ignores older valuations', () async {
    final repository = _CalendarRepository();
    final cubit = TradeCalendarCubit(
      GetTradeCalendar(repository),
      GetTradeCalendarByMonth(repository),
      GetTradeCalendarByDay(repository),
      GetTradeCalendarByDateRange(repository),
      GetCalendarLatestActivity(repository),
      repository: repository,
    );
    addTearDown(cubit.close);

    for (final year in [2025, 2026]) {
      repository.nextDateRange = Completer<TradeCalendar>()..complete(TradeCalendar(
        portfolioTrades: {
          'book': [TradeDetails.empty().copyWith(
            tradeId: 'trade-$year', portfolioId: 'book',
            entryInfo: EntryExitInfo(timestamp: DateTime(year, 1, 2)),
          )],
        },
      ));
      await cubit.navigateToYearly(portfolioId: 'book', year: year);
      expect((cubit.state as TradeCalendarLoaded).entityData.totalProfitLoss, 0);
    }

    final live = cubit.stream
        .where((state) => state is TradeCalendarLoaded)
        .cast<TradeCalendarLoaded>()
        .first;
    repository.valuations[0].complete(const {
      'trade-2025': TradeValuation(currentPrice: 80, profitLoss: -50),
    });
    repository.valuations[1].complete(const {
      'trade-2026': TradeValuation(currentPrice: 110, profitLoss: 200),
    });
    final updated = await live;
    expect(updated.entityData.allTrades.single.tradeId, 'trade-2026');
    expect(updated.entityData.totalProfitLoss, 200);
  });

  test('year navigation keeps loaded calendar mounted while data refreshes',
      () async {
    final repository = _CalendarRepository();
    final cubit = TradeCalendarCubit(
      GetTradeCalendar(repository),
      GetTradeCalendarByMonth(repository),
      GetTradeCalendarByDay(repository),
      GetTradeCalendarByDateRange(repository),
      GetCalendarLatestActivity(repository),
    );
    addTearDown(cubit.close);

    await cubit.navigateToYearly(portfolioId: 'book-1', year: 2025);
    expect(cubit.state, isA<TradeCalendarLoaded>());

    final nextYear = Completer<TradeCalendar>();
    repository.nextDateRange = nextYear;
    final navigation =
        cubit.navigateToYearly(portfolioId: 'book-1', year: 2026);

    expect(cubit.state, isA<TradeCalendarRefreshing>());
    expect(
      (cubit.state as TradeCalendarRefreshing).currentData.entityData,
      isA<TradeCalendar>(),
    );

    nextYear.complete(const TradeCalendar(portfolioTrades: {}));
    await navigation;
    expect(cubit.state, isA<TradeCalendarLoaded>());
  });

  test('resolveLatestOpenTarget prefetches current year concurrently',
      () async {
    final repository = _CalendarRepository();
    final latestGate = Completer<CalendarLatestActivity?>();
    final rangeGate = Completer<TradeCalendar>();
    repository.nextLatest = latestGate;
    repository.nextDateRange = rangeGate;

    final cubit = TradeCalendarCubit(
      GetTradeCalendar(repository),
      GetTradeCalendarByMonth(repository),
      GetTradeCalendarByDay(repository),
      GetTradeCalendarByDateRange(repository),
      GetCalendarLatestActivity(repository),
    );
    addTearDown(cubit.close);

    final targetFuture = cubit.resolveLatestOpenTarget(portfolioId: 'book-1');
    await Future<void>.delayed(Duration.zero);

    // Current-year range fetch should already be in flight before latest resolves.
    expect(repository.dateRangeCalls, 1);

    final now = DateTime.now();
    latestGate.complete(
      CalendarLatestActivity(
        lastTradeDate: now,
        year: now.year,
        month: now.month,
      ),
    );
    final target = await targetFuture;

    final navFuture =
        cubit.navigateToYearly(portfolioId: 'book-1', year: target.year);
    await Future<void>.delayed(Duration.zero);
    // Must reuse the already-started in-flight request rather than firing a second one.
    expect(repository.dateRangeCalls, 1);

    rangeGate.complete(const TradeCalendar(portfolioTrades: {}));
    await navFuture;
    expect(cubit.state, isA<TradeCalendarLoaded>());
  });

  test('newer portfolio switch ignores late response from earlier switch',
      () async {
    final repository = _CalendarRepository();
    final slowFirst = Completer<TradeCalendar>();
    final fastSecond = Completer<TradeCalendar>();
    repository.queuedRanges.addAll([slowFirst, fastSecond]);

    final cubit = TradeCalendarCubit(
      GetTradeCalendar(repository),
      GetTradeCalendarByMonth(repository),
      GetTradeCalendarByDay(repository),
      GetTradeCalendarByDateRange(repository),
      GetCalendarLatestActivity(repository),
    );
    addTearDown(cubit.close);

    final firstNav = cubit.navigateToYearly(portfolioId: 'book-1', year: 2026);
    final secondNav = cubit.navigateToYearly(portfolioId: 'book-2', year: 2026);

    fastSecond.complete(const TradeCalendar(
      portfolioTrades: {'book-2': []},
    ));
    await secondNav;
    expect(
      (cubit.state as TradeCalendarLoaded).entityData.portfolioTrades.keys,
      ['book-2'],
    );

    slowFirst.complete(const TradeCalendar(
      portfolioTrades: {'book-1': []},
    ));
    await firstNav;
    // Newer book-2 state must remain intact after late book-1 completion.
    expect(
      (cubit.state as TradeCalendarLoaded).entityData.portfolioTrades.keys,
      ['book-2'],
    );
  });
}

class _CalendarRepository implements TradeRepository {
  Completer<TradeCalendar>? nextDateRange;
  Completer<CalendarLatestActivity?>? nextLatest;
  final List<Completer<TradeCalendar>> queuedRanges = [];
  int dateRangeCalls = 0;
  final valuations = <Completer<Map<String, TradeValuation>>>[];

  @override
  Future<Map<String, TradeValuation>> getOpenTradeValuations(Iterable<TradeDetails> trades) {
    final pending = Completer<Map<String, TradeValuation>>();
    valuations.add(pending);
    return pending.future;
  }

  @override
  Future<CalendarLatestActivity?> getCalendarLatestActivity(
    String portfolioId,
  ) {
    final pending = nextLatest;
    if (pending != null) {
      nextLatest = null;
      return pending.future;
    }
    return Future.value(null);
  }

  @override
  Future<TradeCalendar> getTradeCalendarByDateRange(
    String portfolioId, {
    required DateTime startDate,
    required DateTime endDate,
  }) {
    dateRangeCalls++;
    if (queuedRanges.isNotEmpty) {
      return queuedRanges.removeAt(0).future;
    }
    final pending = nextDateRange;
    if (pending != null) {
      nextDateRange = null;
      return pending.future;
    }
    return Future.value(const TradeCalendar(portfolioTrades: {}));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
