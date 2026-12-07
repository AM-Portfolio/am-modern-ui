import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'presentation/cubit/trade_calendar_cubit.dart';
import 'providers/trade_internal_providers.dart';
import 'trade_controller_providers.dart';

/// Provider for TradeCalendarCubit
final tradeCalendarCubitProvider =
    FutureProvider.autoDispose.family<TradeCalendarCubit, String>((
  ref,
  portfolioId,
) async {
  final retention = ref.keepAlive();
  Timer? disposeTimer;
  ref.onCancel(() {
    disposeTimer = Timer(const Duration(seconds: 30), retention.close);
  });
  ref.onResume(() => disposeTimer?.cancel());
  ref.onDispose(() => disposeTimer?.cancel());

  final getTradeCalendar = await ref.watch(getTradeCalendarProvider.future);
  final getTradeCalendarByMonth =
      await ref.watch(getTradeCalendarByMonthProvider.future);
  final getTradeCalendarByDay =
      await ref.watch(getTradeCalendarByDayProvider.future);
  final getTradeCalendarByDateRange =
      await ref.watch(getTradeCalendarByDateRangeProvider.future);
  final getCalendarLatestActivity =
      await ref.watch(getCalendarLatestActivityProvider.future);
  final repository = await ref.watch(tradeRepositoryProvider.future);

  final cubit = TradeCalendarCubit(
    getTradeCalendar,
    getTradeCalendarByMonth,
    getTradeCalendarByDay,
    getTradeCalendarByDateRange,
    getCalendarLatestActivity,
    repository: repository,
  );

  // Refresh only when an actual trade mutation is signaled (avoids eagerly
  // fetching /v1/trades/details/portfolio on calendar open and re-fetching custom range).
  ref.listen(tradePortfolioMutationTickProvider(portfolioId), (previous, next) {
    if (next.hasValue && previous?.value != next.value && cubit.isLoaded) {
      cubit.invalidateLatestActivity(portfolioId);
      cubit.refresh(portfolioId: portfolioId, forceReload: true);
    }
  });

  // Ensure cubit is properly closed when provider is disposed
  ref.onDispose(() => cubit.close());

  return cubit;
});
