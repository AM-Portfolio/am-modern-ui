import 'dart:async';
import 'package:flutter/material.dart';
import 'package:am_design_system/am_design_system.dart';
import '../../data/ai_intent_response.dart';
import '../theme/ai_chat_theme.dart';
import 'ai_message_format.dart';

/// "Chain of thought" card: shows each tool the assistant runs, live while
/// streaming, then collapses to "Used N tools" once the answer is done.
class AiToolStepsCard extends StatefulWidget {
  final ChatMessage message;
  const AiToolStepsCard({super.key, required this.message});

  @override
  State<AiToolStepsCard> createState() => _AiToolStepsCardState();
}

class _AiToolStepsCardState extends State<AiToolStepsCard> {
  bool _expanded = false;
  Timer? _ticker;
  final _start = DateTime.now();

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && widget.message.isStreaming) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  static const _friendly = {
    'get_portfolio_summary': 'Pulling up your net worth and allocation',
    'get_holdings_list': 'Reading your holdings',
    'get_holdings': 'Reading your holdings',
    'get_stock_quote': 'Fetching live quotes',
    'get_market_movers': 'Scanning market movers',
    'get_indices_data': 'Checking the indices',
    'get_historical_data': 'Loading price history',
    'get_sector_performance': 'Comparing sector performance',
    'search_instruments': 'Searching instruments',
    'get_trade_history': 'Reviewing your trade history',
  };

  String _label(String tool) {
    final f = _friendly[tool];
    if (f != null) return f;
    final s = AiMessageFormat.toolLabel(tool);
    return 'Running ${s[0].toLowerCase()}${s.substring(1)}';
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.message;
    var steps = m.steps;
    if (steps.isEmpty && !m.isStreaming) {
      final used = m.response?.toolsUsed ?? const <String>[];
      steps = [for (final t in used) ToolStep(tool: t, done: true)];
    }
    if (steps.isEmpty && !m.isStreaming) return const SizedBox.shrink();

    final secs = DateTime.now().difference(_start).inSeconds;
    final thinking = m.isStreaming && steps.every((s) => s.done);
    final header = m.isStreaming
        ? (steps.isEmpty ? 'Thinking… ${secs}s' : 'Working on it… ${secs}s')
        : 'Used ${steps.length} tool${steps.length == 1 ? '' : 's'}';
    final showList = m.isStreaming || _expanded;

    return Container(
      margin: const EdgeInsets.only(top: 6, bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: context.surfaceColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: m.isStreaming
                ? null
                : () => setState(() => _expanded = !_expanded),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.psychology_alt_outlined,
                    size: 14, color: context.aiPrimary),
                const SizedBox(width: 6),
                Text(header,
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: context.textSecondary)),
                if (!m.isStreaming) ...[
                  const SizedBox(width: 4),
                  Icon(
                      _expanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 16,
                      color: context.textSecondary),
                ],
              ],
            ),
          ),
          if (showList) ...[
            const SizedBox(height: 8),
            for (final s in steps) _row(context, _label(s.tool), s.done, s),
            if (thinking && m.isStreaming)
              _row(context, 'Putting the answer together', false, null),
          ],
        ],
      ),
    );
  }

  Widget _row(BuildContext context, String text, bool done, ToolStep? s) {
    final color = done ? context.textSecondary : context.aiPrimary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 14,
            height: 14,
            child: done
                ? Icon(Icons.check_circle_outline_rounded,
                    size: 14, color: color)
                : CircularProgressIndicator(strokeWidth: 1.6, color: color),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              s?.duration != null
                  ? '$text · ${(s!.duration!.inMilliseconds / 1000).toStringAsFixed(1)}s'
                  : text,
              style: TextStyle(fontSize: 12, color: color),
            ),
          ),
        ],
      ),
    );
  }
}
