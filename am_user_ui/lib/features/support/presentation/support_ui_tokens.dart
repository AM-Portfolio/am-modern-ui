import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Support hub formatting and icon helpers.
///
/// Colors do not live here: screens read them from `context.colors`
/// (`AppColorsTheme`) so the hub follows the app's light and dark theme.
abstract final class SupportUi {
  static final DateFormat _dateTime = DateFormat('d MMM yyyy, h:mm a');
  static final DateFormat _dateOnly = DateFormat('d MMM yyyy');

  static String formatDateTime(DateTime dt) => _dateTime.format(dt.toLocal());

  static String formatDate(DateTime dt) => _dateOnly.format(dt.toLocal());

  static String statusLabel(String status) {
    switch (status) {
      case 'open':
        return 'Open';
      case 'in_progress':
        return 'In progress';
      case 'closed':
        return 'Closed';
      case 'resolved':
        return 'Resolved';
      case 'cancelled':
        return 'Cancelled';
      default:
        if (status.isEmpty) return status;
        return status[0].toUpperCase() +
            status.substring(1).replaceAll('_', ' ');
    }
  }

  static String categoryLabel(String category) {
    switch (category) {
      case 'bug':
        return 'Bug';
      case 'feedback':
        return 'Feedback';
      case 'question':
        return 'Question';
      case 'other':
        return 'Other';
      default:
        if (category.isEmpty) return category;
        return category[0].toUpperCase() + category.substring(1);
    }
  }

  static IconData categoryIcon(String category) {
    switch (category) {
      case 'bug':
        return Icons.bug_report_outlined;
      case 'feedback':
        return Icons.chat_bubble_outline;
      case 'question':
        return Icons.help_outline;
      default:
        return Icons.description_outlined;
    }
  }

  static IconData moduleIcon(String module) {
    switch (module) {
      case 'dashboard':
        return Icons.dashboard_outlined;
      case 'portfolio':
        return Icons.layers_outlined;
      case 'trade':
        return Icons.code_outlined;
      case 'market':
        return Icons.show_chart_outlined;
      case 'news':
        return Icons.newspaper_outlined;
      case 'ai_chat':
        return Icons.smart_toy_outlined;
      case 'account':
        return Icons.person_outline;
      default:
        return Icons.folder_outlined;
    }
  }

  /// Prefer category icon; fall back to module for variety on list cards.
  static IconData ticketIcon({
    required String category,
    required String module,
  }) {
    if (category == 'bug') return Icons.bug_report_outlined;
    if (category == 'feedback') return Icons.chat_bubble_outline;
    if (category == 'question') return Icons.help_outline;
    return moduleIcon(module);
  }

  static String attachmentFilename(String url) {
    try {
      final uri = Uri.parse(url);
      final segs = uri.pathSegments.where((s) => s.isNotEmpty).toList();
      if (segs.isEmpty) return 'attachment';
      final name = Uri.decodeComponent(segs.last);
      if (name.length > 48) return '${name.substring(0, 45)}…';
      return name;
    } catch (_) {
      return 'attachment';
    }
  }

  static bool looksLikeImage(String url) {
    final lower = url.toLowerCase();
    return lower.contains('.png') ||
        lower.contains('.jpg') ||
        lower.contains('.jpeg') ||
        lower.contains('.gif') ||
        lower.contains('.webp');
  }
}
