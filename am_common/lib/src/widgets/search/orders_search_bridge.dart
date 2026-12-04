/// Paper Orders mid-tab registers so Global Search can filter today's blotter
/// and rank Orders hits first without a second in-page search field.
class OrdersSearchBridge {
  OrdersSearchBridge._();

  static void Function(String query)? applySearchQuery;
  static void Function(String orderId)? focusOrder;

  static List<OrdersSearchIndexEntry> indexedOrders = const [];

  static void bind({
    required void Function(String query) applySearchQuery,
    void Function(String orderId)? focusOrder,
  }) {
    OrdersSearchBridge.applySearchQuery = applySearchQuery;
    OrdersSearchBridge.focusOrder = focusOrder;
  }

  static void unbind() {
    applySearchQuery = null;
    focusOrder = null;
    indexedOrders = const [];
  }

  static bool get isBound => applySearchQuery != null;

  static void tryApply(String query) {
    applySearchQuery?.call(query);
  }

  static void updateIndex(List<OrdersSearchIndexEntry> entries) {
    indexedOrders = List<OrdersSearchIndexEntry>.unmodifiable(entries);
  }

  /// Matches query against precomputed haystack; returns up to [limit] hits.
  static List<OrdersSearchIndexEntry> searchLocal(
    String query, {
    int limit = 8,
  }) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty || indexedOrders.isEmpty) return const [];
    final out = <OrdersSearchIndexEntry>[];
    for (final e in indexedOrders) {
      if (e.haystack.contains(q)) {
        out.add(e);
        if (out.length >= limit) break;
      }
    }
    return out;
  }
}

class OrdersSearchIndexEntry {
  const OrdersSearchIndexEntry({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.haystack,
  });

  final String id;
  final String title;
  final String subtitle;

  /// Lowercased concatenation of symbol, side, type, status, etc.
  final String haystack;
}
