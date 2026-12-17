import 'dart:async';

import 'package:am_dashboard_ui/data/repositories/dashboard_repository.dart';
import 'package:am_dashboard_ui/domain/models/activity_item.dart';
import 'package:am_dashboard_ui/domain/models/recent_activity_response.dart';
import 'package:am_dashboard_ui/presentation/providers/dashboard_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Win and Loss use separate server-filtered requests', () async {
    final repository = _ActivityRepository();
    final container = ProviderContainer(
      overrides: [
        dashboardRepositoryProvider.overrideWith((ref) async => repository),
        dashboardStreamingSessionProvider(
          'fixture',
        ).overrideWith((ref) async {}),
      ],
    );
    addTearDown(repository.updates.close);
    addTearDown(container.dispose);

    final wins = await container.read(
      recentActivityProvider('fixture', status: 'WIN').future,
    );
    final losses = await container.read(
      recentActivityProvider('fixture', status: 'LOSS').future,
    );
    expect(repository.statuses, ['WIN', 'LOSS']);
    expect(wins.items.single.status, 'WIN');
    expect(losses.items.single.status, 'LOSS');
  });

  test('new NAV refreshes the same Recent Activity page', () async {
    final repository = _ActivityRepository();
    final container = ProviderContainer(
      overrides: [
        dashboardRepositoryProvider.overrideWith((ref) async => repository),
        dashboardStreamingSessionProvider(
          'fixture',
        ).overrideWith((ref) async {}),
      ],
    );
    addTearDown(repository.updates.close);
    addTearDown(container.dispose);

    final provider = recentActivityProvider('fixture', page: 1, size: 5);
    final pricedResponse = Completer<RecentActivityResponse>();
    container.listen(provider, (_, next) {
      final response = next.asData?.value;
      if (response != null && response.items.single.currentPrice != null) {
        pricedResponse.complete(response);
      }
    });

    expect(
      (await container.read(provider.future)).items.single.currentPrice,
      isNull,
    );
    repository.updates.add([_row('OTHER', 101)]);
    await container.pump();
    expect(repository.requests, [(1, 5)]);

    repository.price = 112.5;
    repository.updates.add([_row('INF123456789', repository.price)]);
    expect((await pricedResponse.future).items.single.currentPrice, 112.5);
    expect(repository.requests, [(1, 5), (1, 5)]);
  });
}

ActivityItem _row(String symbol, double? price) => ActivityItem(
  id: symbol,
  type: 'HOLDING',
  title: symbol,
  symbol: symbol,
  currentPrice: price,
  timestamp: DateTime.utc(2026),
);

class _ActivityRepository implements DashboardRepository {
  final updates = StreamController<List<ActivityItem>>.broadcast();
  final requests = <(int, int)>[];
  final statuses = <String?>[];
  double? price;

  @override
  Future<RecentActivityResponse> getRecentActivity(
    String userId, {
    int page = 0,
    int size = 10,
    String sortBy = 'TIMESTAMP',
    String? status,
  }) async {
    requests.add((page, size));
    statuses.add(status);
    if (status != null) {
      return RecentActivityResponse(
        items: [_row('FILTERED', 100).copyWith(status: status)],
        totalItems: 1,
        totalPages: 1,
      );
    }
    return RecentActivityResponse(items: [_row('INF123456789', price)]);
  }

  @override
  Stream<List<ActivityItem>> watchActivity() => updates.stream;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
