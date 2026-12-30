import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/constants/breakpoints.dart';
import '../../../core/theme/color_extensions.dart';

enum AmNotificationType {
  success,
  error,
  info,
  warning,
}

class AmTopNotificationBanner extends StatefulWidget {
  const AmTopNotificationBanner({
    super.key,
    required this.message,
    this.title,
    this.type = AmNotificationType.info,
    this.accentColor,
    this.icon,
    this.duration = const Duration(seconds: 3),
    this.maxWidth = 480,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    required this.onDismiss,
  });

  final String message;
  final String? title;
  final AmNotificationType type;
  final Color? accentColor;
  final IconData? icon;
  final Duration duration;
  final double maxWidth;
  final EdgeInsetsGeometry padding;
  final VoidCallback onDismiss;

  static OverlayEntry? _activeEntry;

  static void show(
    BuildContext context, {
    required String message,
    String? title,
    AmNotificationType type = AmNotificationType.info,
    Color? accentColor,
    IconData? icon,
    Duration duration = const Duration(seconds: 3),
    double maxWidth = 480,
    EdgeInsetsGeometry padding =
        const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  }) {
    dismissCurrent();

    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (overlayContext) => AmTopNotificationBanner(
        message: message,
        title: title,
        type: type,
        accentColor: accentColor,
        icon: icon,
        duration: duration,
        maxWidth: maxWidth,
        padding: padding,
        onDismiss: () {
          if (_activeEntry == entry) {
            entry.remove();
            _activeEntry = null;
          }
        },
      ),
    );

    _activeEntry = entry;
    overlay.insert(entry);
  }

  static void dismissCurrent() {
    _activeEntry?.remove();
    _activeEntry = null;
  }

  @override
  State<AmTopNotificationBanner> createState() =>
      _AmTopNotificationBannerState();
}

class _AmTopNotificationBannerState extends State<AmTopNotificationBanner>
    with SingleTickerProviderStateMixin {
  Timer? _dismissTimer;
  late final AnimationController _controller;
  late final Animation<Offset> _slideAnimation;
  late final Animation<double> _fadeAnimation;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, -1),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    _fadeAnimation = CurvedAnimation(parent: _controller, curve: Curves.easeOut);

    _controller.forward();
    _dismissTimer = Timer(widget.duration, _dismissAnimated);
  }

  @override
  void dispose() {
    _dismissTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _dismissAnimated() async {
    if (_dismissed || !mounted) return;
    _dismissed = true;
    _dismissTimer?.cancel();
    await _controller.reverse();
    if (mounted) {
      widget.onDismiss();
    }
  }

  void _dismissImmediate() {
    if (_dismissed) return;
    _dismissed = true;
    _dismissTimer?.cancel();
    widget.onDismiss();
  }

  Color _resolveAccent(BuildContext context) {
    if (widget.accentColor != null) return widget.accentColor!;
    final colors = context.colors;
    return switch (widget.type) {
      AmNotificationType.success => colors.statusSuccess,
      AmNotificationType.error => colors.statusError,
      AmNotificationType.warning => colors.statusWarning,
      AmNotificationType.info => colors.statusInfo,
    };
  }

  IconData _resolveIcon() {
    if (widget.icon != null) return widget.icon!;
    return switch (widget.type) {
      AmNotificationType.success => Icons.check_circle_outline_rounded,
      AmNotificationType.error => Icons.error_outline_rounded,
      AmNotificationType.warning => Icons.warning_amber_rounded,
      AmNotificationType.info => Icons.info_outline_rounded,
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final theme = Theme.of(context);
    final accent = _resolveAccent(context);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isMobile = screenWidth < AmBreakpoints.mobile;
    final topPadding = MediaQuery.paddingOf(context).top;

    final card = Material(
      color: colors.cardSurface,
      elevation: 0,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: widget.padding,
        decoration: BoxDecoration(
          color: colors.cardSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: accent.withValues(alpha: 0.45),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: theme.colorScheme.shadow.withValues(alpha: 0.16),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(_resolveIcon(), size: 18, color: accent),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.title != null && widget.title!.trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text(
                        widget.title!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  Text(
                    widget.message,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              onPressed: _dismissAnimated,
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              tooltip: 'Dismiss',
              icon: Icon(
                Icons.close_rounded,
                size: 16,
                color: colors.textTertiary,
              ),
            ),
          ],
        ),
      ),
    );

    final bannerBody = isMobile
        ? Dismissible(
            key: ValueKey('am_top_banner_${widget.message}'),
            direction: DismissDirection.horizontal,
            onDismissed: (_) => _dismissImmediate(),
            child: GestureDetector(
              onVerticalDragEnd: (details) {
                if ((details.primaryVelocity ?? 0) < -100) {
                  _dismissAnimated();
                }
              },
              child: card,
            ),
          )
        : ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: (screenWidth / 3).clamp(320.0, widget.maxWidth),
            ),
            child: card,
          );

    return Positioned(
      top: topPadding + 12,
      left: isMobile ? 16 : 0,
      right: isMobile ? 16 : 0,
      child: Align(
        alignment: Alignment.topCenter,
        child: SlideTransition(
          position: _slideAnimation,
          child: FadeTransition(
            opacity: _fadeAnimation,
            child: bannerBody,
          ),
        ),
      ),
    );
  }
}
