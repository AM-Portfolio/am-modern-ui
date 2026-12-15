
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/notification_api.dart';
import '../domain/notification_entity.dart';

// State for the notification feature
class NotificationState {
  final List<NotificationEntity> notifications;
  final bool isLoading;
  final String? error;

  NotificationState({
    this.notifications = const [],
    this.isLoading = false,
    this.error,
  });

  NotificationState copyWith({
    List<NotificationEntity>? notifications,
    bool? isLoading,
    String? error,
  }) {
    return NotificationState(
      notifications: notifications ?? this.notifications,
      isLoading: isLoading ?? this.isLoading,
      error: error ?? this.error,
    );
  }
  
  int get unreadCount => notifications.where((n) => !n.isRead).length;
}

final notificationApiProvider =
    Provider<NotificationApi>((ref) => HttpNotificationApi());

class NotificationNotifier extends Notifier<NotificationState> {
  String? _userId;
  int _session = 0;

  @override
  NotificationState build() => NotificationState();

  /// Call with the signed-in user. A change of user drops what was shown.
  Future<void> useSession(String userId) {
    if (userId != _userId) {
      _userId = userId;
      _session++;
      state = NotificationState();
    }
    return fetchNotifications();
  }

  Future<void> fetchNotifications() async {
    final session = _session;
    state = state.copyWith(isLoading: true);
    try {
      final items = await ref.read(notificationApiProvider).list();
      if (session != _session) return; // answer for a previous user
      state = NotificationState(notifications: items);
    } catch (e) {
      if (session != _session) return;
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> markAsRead(String id) async {
    _setRead((n) => n.id == id);
    await _send((api) => api.markRead(id));
  }

  Future<void> markAllAsRead() async {
    _setRead((_) => true);
    await _send((api) => api.markAllRead());
  }

  void addNotification(NotificationEntity notification) {
    state = state.copyWith(
      notifications: [notification, ...state.notifications],
    );
  }

  void _setRead(bool Function(NotificationEntity) which) {
    state = state.copyWith(
      notifications: [
        for (final n in state.notifications)
          which(n) ? n.copyWith(isRead: true) : n,
      ],
    );
  }

  /// A failed save is not shown as an error; the next fetch restores the truth.
  Future<void> _send(Future<void> Function(NotificationApi) call) async {
    try {
      await call(ref.read(notificationApiProvider));
    } catch (e) {
      state = state.copyWith(error: e.toString());
    }
  }
}

final notificationProvider = NotifierProvider<NotificationNotifier, NotificationState>(NotificationNotifier.new);
