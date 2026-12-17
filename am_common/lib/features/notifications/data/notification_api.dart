import 'package:am_library/am_library.dart';

import '../../../core/config/env_domains.dart';
import '../domain/notification_entity.dart';

/// The signed-in user's in-app notifications (am-notification).
abstract class NotificationApi {
  Future<List<NotificationEntity>> list();
  Future<void> markRead(String id);
  Future<void> markAllRead();
}

class HttpNotificationApi implements NotificationApi {
  HttpNotificationApi([ApiClient? client])
      : _client = client ??
            ApiClient(baseUrl: EnvDomains.notification, category: 'NOTIFICATION');

  final ApiClient _client;

  @override
  Future<List<NotificationEntity>> list() => _client.get(
        '/notifications/me',
        parser: (body) => [
          for (final item in (body as Map)['data'] as List)
            notificationFromFeed(Map<String, dynamic>.from(item as Map)),
        ],
      );

  @override
  Future<void> markRead(String id) => _client.patch(
        '/notifications/${Uri.encodeComponent(id)}/read',
        parser: (_) {},
      );

  @override
  Future<void> markAllRead() =>
      _client.patch('/notifications/read-all', parser: (_) {});
}

/// One item of the notification feed.
NotificationEntity notificationFromFeed(Map<String, dynamic> item) {
  final payload = Map<String, dynamic>.from(item['payload'] as Map? ?? const {});
  return NotificationEntity(
    id: '${item['_id']}',
    title: payload['title'] as String? ?? 'Notification',
    message: item['content'] as String? ?? '',
    timestamp: DateTime.tryParse(item['createdAt'] as String? ?? '')?.toLocal() ??
        DateTime.now(),
    isRead: item['read'] == true,
    actionUrl: payload['action_url'] as String?,
    payload: payload,
  );
}
