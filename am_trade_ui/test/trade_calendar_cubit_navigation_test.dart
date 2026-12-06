import 'dart:async';

import 'package:am_trade_ui/features/trade/internal/domain/entities/trade_calendar.dart';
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
}

class _CalendarRepository implements TradeRepository {
  Completer<TradeCalendar>? nextDateRange;

  @override
  Future<TradeCalendar> getTradeCalendarByDateRange(
    String portfolioId, {
    required DateTime startDate,
    required DateTime endDate,
  }) {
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
