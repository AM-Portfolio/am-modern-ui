import '../../../internal/domain/enums/metric_types.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:am_library/am_library.dart';
import '../../../internal/domain/entities/metrics/metrics_filter_request.dart';
import '../../../internal/domain/usecases/get_trade_metrics.dart';
import '../../../internal/domain/usecases/get_metric_types.dart';
import 'trade_metrics_state.dart';

class TradeMetricsCubit extends Cubit<TradeMetricsState> {
  final GetTradeMetrics getTradeMetrics;
  final GetMetricTypes getMetricTypes;
  List<MetricTypes> _cachedMetricTypes = [];
  Future<void>? _metricsLoad;
  String? _metricsLoadKey;
  int _metricsRequestGeneration = 0;

  String _keyFor(MetricsFilterRequest filter) => [
        (filter.portfolioIds.toList()..sort()).join(','),
        filter.startDate.toIso8601String(),
        filter.endDate.toIso8601String(),
        filter.timePeriod ?? '',
        (filter.metricTypes ?? const <MetricTypes>[])
            .map((e) => e.name)
            .join(','),
        (filter.instruments ?? const <String>[]).toList()..sort(),
        (filter.groupBy ?? const <String>[]).toList()..sort(),
        filter.includeTradeDetails,
        filter.holdingStyle ?? '',
        _stableMapKey(filter.customFilters),
      ].join('|');

  String _stableMapKey(Map<String, dynamic>? values) {
    if (values == null || values.isEmpty) return '';
    final keys = values.keys.toList()..sort();
    return keys.map((key) => '$key:${values[key]}').join(',');
  }

  TradeMetricsCubit({
    required this.getTradeMetrics,
    required this.getMetricTypes,
  }) : super(TradeMetricsInitial());

  Future<void> loadMetrics(MetricsFilterRequest filter) async {
    final key = _keyFor(filter);
    final pending = _metricsLoad;
    if (pending != null && _metricsLoadKey == key) {
      return pending;
    }
    _metricsLoadKey = key;
    final generation = ++_metricsRequestGeneration;
    final loading = _loadMetrics(filter, generation);
    _metricsLoad = loading;
    try {
      await loading;
    } finally {
      if (identical(_metricsLoad, loading)) {
        _metricsLoad = null;
        _metricsLoadKey = null;
      }
    }
  }

  Future<void> _loadMetrics(
    MetricsFilterRequest filter,
    int generation,
  ) async {
    emit(TradeMetricsLoading());
    final sw = Stopwatch()..start();
    try {
      final (metrics, types) = await (
        getTradeMetrics(filter),
        _cachedMetricTypes.isEmpty
            ? getMetricTypes()
            : Future.value(_cachedMetricTypes),
      ).wait;
      if (isClosed || generation != _metricsRequestGeneration) return;
      _cachedMetricTypes = types;
      sw.stop();
      ProductTelemetry.instance.widgetTiming(
        widget: 'trade_metrics',
        durationMs: sw.elapsedMilliseconds,
        operation: 'fetch',
        technicalArea: 'trade',
      );
      emit(TradeMetricsLoaded(
        metrics: metrics,
        filter: filter,
        availableMetricTypes: _cachedMetricTypes,
      ));
    } catch (e) {
      if (isClosed || generation != _metricsRequestGeneration) return;
      sw.stop();
      ProductTelemetry.instance.widgetTiming(
        widget: 'trade_metrics',
        durationMs: sw.elapsedMilliseconds,
        operation: 'fetch_error',
        technicalArea: 'trade',
      );
      ProductTelemetry.instance.clientError(errorType: 'trade_metrics');
      emit(TradeMetricsError(e.toString()));
    }
  }

  Future<void> refreshMetrics() async {
    if (state is TradeMetricsLoaded) {
      final currentState = state as TradeMetricsLoaded;
      try {
        final metrics = await getTradeMetrics(currentState.filter);
        emit(TradeMetricsLoaded(
          metrics: metrics,
          filter: currentState.filter,
          availableMetricTypes: currentState.availableMetricTypes.isNotEmpty
              ? currentState.availableMetricTypes
              : _cachedMetricTypes,
        ));
      } catch (e) {
        emit(TradeMetricsError(e.toString()));
      }
    }
  }

  void updateFilter(MetricsFilterRequest newFilter) {
    loadMetrics(newFilter);
  }
}
