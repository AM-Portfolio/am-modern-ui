import 'package:am_dashboard_ui/presentation/providers/dashboard_provider.dart';
import 'package:am_library/am_library.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shared `/v1/portfolios/list` payload for dashboard demo badge + book picker.
final dashboardPortfolioListRawProvider = FutureProvider<dynamic>((ref) async {
  final keepAliveLink = ref.keepAlive();
  try {
    final client = await ref.watch(portfolioApiClientProvider.future);
    return client.get<dynamic>(
      '/v1/portfolios/list',
      parser: (raw) => raw,
    );
  } catch (e, st) {
    keepAliveLink.close();
    AppLogger.warning(
      'dashboardPortfolioListRawProvider failed',
      error: e,
      stackTrace: st,
      tag: 'Dashboard',
    );
    rethrow;
  }
});
