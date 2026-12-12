import 'dart:async';

import 'package:am_common/am_common.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'api_service.dart';

/// Tracks a CDSL upload independently of the route that submitted it.
class StatementImportTracker {
  StatementImportTracker({required this.readStatus, this.waitForChange});
  static final instance = StatementImportTracker(
    readStatus: apiProvider.getPortfolioImportStatus,
    waitForChange: apiProvider.waitForPortfolioImportChange,
  );
  static const _trackingWindow = Duration(minutes: 15);
  static const _notFoundWindow = Duration(seconds: 45);

  final Future<Map<String, dynamic>?> Function(String importId) readStatus;
  final Future<void> Function(String importId)? waitForChange;
  final _progress = PortfolioDataRefresh.instance;
  String? _scope;
  String? _id;
  DateTime? _startedAt;
  Future<bool>? _pending;

  Future<void> setUser(String? userId) async {
    final scope = userId == null
        ? null
        : 'statement_import:${apiProvider.environment.name}:$userId';
    if (_scope == scope) return;
    if (_scope != null) _progress.clearImport();
    _id = null;
    _pending = null;
    _scope = scope;
    if (scope == null) return;
    final prefs = await SharedPreferences.getInstance();
    if (_scope != scope || _id != null) return;
    final stored = prefs.getStringList(scope);
    if (stored == null || stored.length != 2) return;
    final startedAt = DateTime.tryParse(stored[1]);
    if (startedAt == null ||
        DateTime.now().difference(startedAt) >= _trackingWindow) {
      await prefs.remove(scope);
      return;
    }
    _id = stored[0];
    _startedAt = startedAt;
    _progress.beginImport(
        message: 'Checking your statement import…', startedAt: startedAt);
    unawaited(waitForReady(_id!));
  }

  Future<String> begin() async {
    if (_id != null) throw StateError('A statement import is already running.');
    final id = const Uuid().v4();
    final started = DateTime.now();
    _id = id;
    _startedAt = started;
    _progress.beginImport(
        message: 'Reading your statement…', startedAt: started);
    await _save();
    return id;
  }

  Future<void> _save() async {
    final scope = _scope;
    final id = _id;
    final started = _startedAt;
    if (scope == null || id == null || started == null) return;
    final prefs = await SharedPreferences.getInstance();
    if (_scope == scope && _id == id) {
      await prefs.setStringList(scope, [id, started.toIso8601String()]);
    }
  }

  Future<bool> waitForReady(String id) {
    if (_id == null) return Future.value(false);
    if (_id != id) {
      // Older extractor versions return their own ID after parsing.
      _id = id;
      _pending = null;
      unawaited(_save());
    }
    return _pending ??= _poll(id, _startedAt!);
  }

  Future<bool> _poll(String id, DateTime started) async {
    var seenProgress = false;
    while (_id == id && DateTime.now().difference(started) < _trackingWindow) {
      Map<String, dynamic>? status;
      try {
        status = await readStatus(id);
      } catch (_) {
        // Retry transient errors and let auth refresh finish after navigation.
      }
      if (_id != id) return false;
      if (status != null) {
        seenProgress = true;
        if (status['status'] == 'READY' &&
            status['stage'] == 'HOLDINGS_READY') {
          await _complete(id,
              ready: true, message: 'Your portfolios are ready.');
          return true;
        }
        if (status['status'] == 'FAILED') {
          await _complete(id,
              ready: false, message: 'The portfolio import could not finish.');
          return false;
        }
        final completed = int.tryParse('${status['completedPortfolios']}') ?? 0;
        final expected = int.tryParse('${status['expectedPortfolios']}') ?? 0;
        _progress.updateImport(
          stage: 'SAVING_PORTFOLIOS',
          message: 'Saving your portfolios…',
          importId: id,
          completedPortfolios: completed,
          expectedPortfolios: expected,
        );
      }
      if (_id != id) return false;
      if (!seenProgress &&
          DateTime.now().difference(started) >= _notFoundWindow) {
        await _complete(
          id,
          ready: false,
          message:
              'We could not confirm the import. Check Recent imports before trying again.',
        );
        return false;
      }
      final wait = waitForChange;
      if (wait != null) {
        try {
          await Future.any([
            wait(id),
            Future<void>.delayed(const Duration(seconds: 2)),
          ]);
          continue;
        } catch (_) {
          // Older deployments and interrupted connections use the status API.
        }
      }
      final elapsed = DateTime.now().difference(started);
      await Future<void>.delayed(
        Duration(seconds: elapsed < const Duration(seconds: 30) ? 1 : 3),
      );
    }
    await _complete(id,
        ready: false,
        message:
            'We could not confirm the import. Check Recent imports before trying again.');
    return false;
  }

  Future<void> fail(String id, String message) =>
      _complete(id, ready: false, message: message);

  Future<void> _complete(String id,
      {required bool ready, required String message}) async {
    if (_id != id) return;
    final scope = _scope;
    _id = null;
    _pending = null;
    if (ready) {
      _progress.finishImport(message: message);
    } else {
      _progress.failImport(message: message);
    }
    if (scope != null) {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getStringList(scope)?.firstOrNull == id)
        await prefs.remove(scope);
    }
  }
}
