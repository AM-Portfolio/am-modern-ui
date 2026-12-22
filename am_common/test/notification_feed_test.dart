import 'package:am_common/features/notifications/data/notification_api.dart';
import 'package:am_common/features/notifications/domain/notification_entity.dart';
import 'package:am_common/features/notifications/presentation/notification_bell.dart';
import 'package:am_common/features/notifications/providers/notification_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeNotificationApi implements NotificationApi {
  List<NotificationEntity> items = [];
  bool fail = false;
  int lists = 0;
  final read = <String>[];
  int readAll = 0;

  @override
  Future<List<NotificationEntity>> list() async {
    lists++;
    if (fail) throw Exception('offline');
    return items;
  }

  @override
  Future<void> markRead(String id) async => read.add(id);

  @override
  Future<void> markAllRead() async => readAll++;
}

NotificationEntity item(String id) => notificationFromFeed({
      '_id': id,
      'content': 'Claude Code connected',
      'read': false,
      'createdAt': '2026-12-15T10:00:00Z',
      'payload': {'title': 'New connection', 'action_url': '/account/developer'},
    });

ProviderContainer containerFor(FakeNotificationApi api) {
  final container = ProviderContainer(
    overrides: [notificationApiProvider.overrideWithValue(api)],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('feed item maps to a notification', () {
    final n = item('a');
    expect((n.id, n.title, n.message, n.isRead, n.actionUrl),
        ('a', 'New connection', 'Claude Code connected', false, '/account/developer'));
  });

  test('a failed fetch shows no sample data', () async {
    final api = FakeNotificationApi()..fail = true;
    final container = containerFor(api);
    await container.read(notificationProvider.notifier).fetchNotifications();
    final state = container.read(notificationProvider);
    expect(state.notifications, isEmpty);
    expect(state.error, isNotNull);
  });

  test('marking read tells the server', () async {
    final api = FakeNotificationApi()..items = [item('a'), item('b')];
    final container = containerFor(api);
    final notifier = container.read(notificationProvider.notifier);
    await notifier.fetchNotifications();
    await notifier.markAsRead('a');
    await notifier.markAllAsRead();
    expect(api.read, ['a']);
    expect(api.readAll, 1);
    expect(container.read(notificationProvider).unreadCount, 0);
  });

  test('another user never sees the previous user\'s notifications', () async {
    final api = FakeNotificationApi()..items = [item('a')];
    final container = containerFor(api);
    final notifier = container.read(notificationProvider.notifier);
    await notifier.useSession('first');
    expect(container.read(notificationProvider).notifications, hasLength(1));
    api.fail = true;
    await notifier.useSession('second');
    expect(container.read(notificationProvider).notifications, isEmpty);
  });

  testWidgets('bell is labelled, big enough, refreshes and opens links', (tester) async {
    final api = FakeNotificationApi()..items = [item('a')];
    final opened = <String>[];
    await tester.pumpWidget(ProviderScope(
      overrides: [notificationApiProvider.overrideWithValue(api)],
      child: MaterialApp(
        home: Scaffold(
          body: Center(child: NotificationBell(userId: 'u', onOpen: opened.add)),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Notifications'), findsOneWidget);
    final size = tester.getSize(find.byTooltip('Notifications'));
    expect(size.width, greaterThanOrEqualTo(44));
    expect(size.height, greaterThanOrEqualTo(44));

    final before = api.lists;
    await tester.pump(const Duration(seconds: 61));
    expect(api.lists, before + 1);

    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New connection'));
    await tester.pumpAndSettle();
    expect(opened, ['/account/developer']);
    expect(api.read, ['a']);
  });
}
