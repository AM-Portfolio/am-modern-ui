import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';

import '../../data/paper_market_client.dart';
import '../../data/quote_models.dart';
import 'watchlist/common/watchlist_atoms.dart';

/// Mobile-only expandable 5-level market depth footer for the Paper Trading
/// F&O Overview header card. Reuses [WatchlistDepthExpandPanel] directly.
class PaperFnoMobileDepthPanel extends StatefulWidget {
  const PaperFnoMobileDepthPanel({
    required this.symbol,
    super.key,
  });

  final String symbol;

  @override
  State<PaperFnoMobileDepthPanel> createState() =>
      _PaperFnoMobileDepthPanelState();
}

class _PaperFnoMobileDepthPanelState extends State<PaperFnoMobileDepthPanel> {
  final _client = PaperMarketClient();
  bool _expanded = false;
  bool _loading = false;
  QuoteDetail? _quote;

  @override
  void didUpdateWidget(covariant PaperFnoMobileDepthPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.symbol != widget.symbol) {
      _quote = null;
      _loading = false;
      if (_expanded) {
        _loadQuote();
      }
    }
  }

  Future<void> _loadQuote() async {
    final targetSymbol = widget.symbol;
    setState(() {
      _loading = true;
    });
    QuoteDetail? detail;
    try {
      detail = await _client.fetchQuoteDetail(targetSymbol);
    } catch (_) {
      detail = null;
    } finally {
      if (mounted && targetSymbol == widget.symbol) {
        setState(() {
          _quote = detail;
          _loading = false;
        });
      }
    }
  }

  void _toggle() {
    setState(() {
      _expanded = !_expanded;
    });
    if (_expanded && _quote == null && !_loading) {
      _loadQuote();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Divider(height: 1, color: colors.divider),
        InkWell(
          onTap: _toggle,
          borderRadius: BorderRadius.circular(AppRadii.xs),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xs,
              vertical: AppSpacing.xs,
            ),
            child: Row(
              children: [
                Icon(
                  Icons.stacked_bar_chart,
                  size: 15,
                  color: _expanded ? ModuleColors.market : colors.textSecondary,
                ),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  'Market depth (5-level)',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const Spacer(),
                Icon(
                  _expanded
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  size: 18,
                  color: colors.textSecondary,
                ),
              ],
            ),
          ),
        ),
        AnimatedCrossFade(
          firstChild: const SizedBox.shrink(),
          secondChild: WatchlistDepthExpandPanel(
            loading: _loading,
            quote: _quote,
          ),
          crossFadeState:
              _expanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
          duration: const Duration(milliseconds: 200),
        ),
      ],
    );
  }
}
