import 'package:am_common/am_common.dart';

import '../entities/calendar_latest_activity.dart';
import '../repositories/trade_repository.dart';

/// Resolves the most recent trade year/month for calendar default open.
class GetCalendarLatestActivity {
  GetCalendarLatestActivity(this._repository);

  static const _cacheLifetime = Duration(seconds: 30);
  final TradeRepository _repository;
  final _requests = <(String, String), Future<CalendarLatestActivity?>>{};
  final _recent = <(String, String),
      ({CalendarLatestActivity? activity, DateTime expiresAt})>{};

  /// Returns null when the portfolio has no trades (caller should fall back to now).
  Future<CalendarLatestActivity?> call(String portfolioId, {String? userId}) {
    if (portfolioId.isEmpty) {
      return Future.error(ArgumentError('Portfolio ID cannot be empty'));
    }
    if (userId == null || userId.isEmpty) return _load(portfolioId);

    final key = (userId, portfolioId);
    final now = DateTime.now();
    _recent.removeWhere((_, value) => !now.isBefore(value.expiresAt));
    final cached = _recent[key];
    if (cached != null) return Future.value(cached.activity);

    final pending = _requests[key];
    if (pending != null) return pending;

    late final Future<CalendarLatestActivity?> request;
    request = _load(portfolioId).then((activity) {
      if (identical(_requests[key], request)) {
        _recent[key] = (
          activity: activity,
          expiresAt: DateTime.now().add(_cacheLifetime),
        );
      }
      return activity;
    }).whenComplete(() {
      if (identical(_requests[key], request)) _requests.remove(key);
    });
    return _requests[key] = request;
  }

  void invalidate(String portfolioId) {
    _requests.removeWhere((key, _) => key.$2 == portfolioId);
    _recent.removeWhere((key, _) => key.$2 == portfolioId);
  }

  Future<CalendarLatestActivity?> _load(String portfolioId) async {
    AppLogger.methodEntry(
      'GetCalendarLatestActivity.call',
      tag: 'GetCalendarLatestActivity',
      params: {'portfolioId': portfolioId},
    );

    try {
      final result = await _repository.getCalendarLatestActivity(portfolioId);
      AppLogger.methodExit(
        'GetCalendarLatestActivity.call',
        tag: 'GetCalendarLatestActivity',
        result: result == null ? 'empty' : '${result.year}-${result.month}',
      );
      return result;
    } catch (e, stackTrace) {
      AppLogger.error(
        'Get calendar latest activity failed',
        tag: 'GetCalendarLatestActivity',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }
}
