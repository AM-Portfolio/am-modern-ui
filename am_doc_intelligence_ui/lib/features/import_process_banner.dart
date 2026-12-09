import 'dart:async';
import 'package:flutter/material.dart';
import 'package:am_doc_intelligence_ui/services/api_service.dart';

enum ImportProcessPhase { idle, busy, syncing, success, error }

/// Theme-aware status strip for Import holdings (Gmail + upload).
/// Busy/syncing modes show a live elapsed `m:ss` timer.
/// Shows measured progress when available and an indeterminate bar otherwise.
class ImportProcessBanner extends StatefulWidget {
  const ImportProcessBanner({
    super.key,
    required this.phase,
    required this.message,
    this.busyStartedAt,
    this.syncTimeout = const Duration(seconds: 60),
    this.actions,
    this.heading,
    this.fraction,
  });

  final ImportProcessPhase phase;
  final String message;
  final DateTime? busyStartedAt;
  final Duration syncTimeout;
  final Widget? actions;
  final String? heading;
  final double? fraction;

  @override
  State<ImportProcessBanner> createState() => _ImportProcessBannerState();
}

class _ImportProcessBannerState extends State<ImportProcessBanner> {
  Timer? _tick;
  Duration _elapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant ImportProcessBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.phase != widget.phase ||
        oldWidget.busyStartedAt != widget.busyStartedAt) {
      _syncTicker();
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  bool get _timedPhase =>
      widget.phase == ImportProcessPhase.busy ||
      widget.phase == ImportProcessPhase.syncing;

  void _syncTicker() {
    _tick?.cancel();
    _tick = null;
    if (_timedPhase && widget.busyStartedAt != null) {
      _elapsed = DateTime.now().difference(widget.busyStartedAt!);
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || widget.busyStartedAt == null) return;
        setState(() {
          _elapsed = DateTime.now().difference(widget.busyStartedAt!);
        });
      });
    } else {
      _elapsed = Duration.zero;
    }
  }

  static String formatElapsed(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Color _color(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    switch (widget.phase) {
      case ImportProcessPhase.error:
        return cs.error;
      case ImportProcessPhase.success:
      case ImportProcessPhase.busy:
      case ImportProcessPhase.syncing:
        return cs.primary;
      case ImportProcessPhase.idle:
        return cs.onSurfaceVariant;
    }
  }

  IconData _icon() {
    switch (widget.phase) {
      case ImportProcessPhase.error:
        return Icons.error_outline;
      case ImportProcessPhase.success:
        return Icons.check_circle_outline;
      case ImportProcessPhase.busy:
        return Icons.hourglass_top_outlined;
      case ImportProcessPhase.syncing:
        return Icons.sync_outlined;
      case ImportProcessPhase.idle:
        return Icons.info_outline;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.message.isEmpty && widget.phase == ImportProcessPhase.idle) {
      return const SizedBox.shrink();
    }
    final color = _color(context);
    final showTimer = _timedPhase && widget.busyStartedAt != null;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final heading = widget.heading;
    final colors = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [
          Color.alphaBlend(color.withValues(alpha: 0.12), colors.surface),
          colors.surface,
        ]),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(_icon(), size: 20, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (heading != null)
                      Text(heading,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(
                      widget.message,
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              if (showTimer) ...[
                const SizedBox(width: 8),
                Text(
                  formatElapsed(_elapsed),
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ],
          ),
          if (_timedPhase && (!reduceMotion || widget.fraction != null)) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: widget.fraction,
                semanticsLabel: heading ?? widget.message,
                minHeight: 4,
                backgroundColor: color.withValues(alpha: 0.15),
                color: color,
              ),
            ),
          ],
          if (widget.actions != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: widget.actions!,
            ),
          ],
        ],
      ),
    );
  }
}

void showImportSnackBar(
  BuildContext context, {
  required String message,
  required ImportProcessPhase phase,
  Duration duration = const Duration(seconds: 4),
}) {
  if (!context.mounted || message.isEmpty) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;

  final cs = Theme.of(context).colorScheme;
  Color bg;
  switch (phase) {
    case ImportProcessPhase.error:
      bg = cs.error;
      break;
    case ImportProcessPhase.success:
    case ImportProcessPhase.busy:
    case ImportProcessPhase.syncing:
      bg = cs.primary;
      break;
    case ImportProcessPhase.idle:
      bg = cs.inverseSurface;
      break;
  }

  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Row(
        children: [
          if (phase == ImportProcessPhase.busy ||
              phase == ImportProcessPhase.syncing)
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          else
            Icon(
              phase == ImportProcessPhase.error
                  ? Icons.error_outline
                  : phase == ImportProcessPhase.success
                      ? Icons.check_circle_outline
                      : Icons.info_outline,
              color: Colors.white,
              size: 18,
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
      backgroundColor: bg,
      behavior: SnackBarBehavior.floating,
      duration: phase == ImportProcessPhase.busy ||
              phase == ImportProcessPhase.syncing
          ? const Duration(seconds: 30)
          : duration,
    ),
  );
}

String shortImportError(Object e) {
  if (e is ExtractUploadException) {
    final code = (e.code ?? '').trim();
    if (code == 'KAFKA_PUBLISH_FAILED') {
      return 'Parsed OK, but portfolio publish failed (Kafka). Retry in a minute.';
    }
    final msg = _stripGatewayHtml(e.message.trim());
    if (code.isNotEmpty) {
      return msg.isEmpty ? code : '$msg ($code)';
    }
    return msg;
  }
  final s = e.toString();
  return _stripGatewayHtml(
    s
        .replaceFirst(RegExp(r'^Exception:\s*'), '')
        .replaceFirst(RegExp(r'^ApiException:\s*'), '')
        .trim(),
  );
}

/// Cloudflare/Traefik error pages often arrive as raw HTML in exception text.
String _stripGatewayHtml(String raw) {
  final lower = raw.toLowerCase();
  if (lower.contains('<html') ||
      lower.contains('bad gateway') ||
      lower.contains('cloudflare')) {
    if (lower.contains('502') || lower.contains('bad gateway')) {
      return 'Bad gateway (502). The service is temporarily unavailable — retry shortly.';
    }
    return 'Upstream returned an HTML error page instead of JSON.';
  }
  if (raw.length > 240) {
    return '${raw.substring(0, 237)}...';
  }
  return raw;
}
