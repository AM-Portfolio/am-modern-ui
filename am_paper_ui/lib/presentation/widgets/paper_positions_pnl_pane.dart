import 'dart:async';

import 'package:am_design_system/am_design_system.dart';
import 'package:am_common/am_common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/oms_models.dart';
import '../../data/paper_market_client.dart';
import '../../data/watchlist_models.dart';
import '../paper_oms_cubit.dart';
import '../paper_oms_state.dart';
import 'order_ticket/paper_order_ticket_sheet.dart';
import 'paper_position_mobile_card.dart';
import 'paper_position_quote_merge.dart';

class _PosRow {
  const _PosRow({
    required this.symbol,
    required this.qty,
    required this.avg,
    required this.ltp,
    required this.unrealized,
    required this.unrealizedPct,
  });

  final String symbol;
  final double qty;
  final double avg;
  final double ltp;
  final double unrealized;
  final double unrealizedPct;
}

/// Open positions with today's P&L — adaptive table/card.
class PaperPositionsPnlPane extends ConsumerStatefulWidget {
  const PaperPositionsPnlPane({super.key});

  @override
  ConsumerState<PaperPositionsPnlPane> createState() =>
      _PaperPositionsPnlPaneState();
}

class _PaperPositionsPnlPaneState extends ConsumerState<PaperPositionsPnlPane> {
  final _market = PaperMarketClient();
  final Map<String, double> _ltpBySymbol = {};
  final Set<String> _liveQuoteKeys = {};
  final Set<String> _activePositionKeys = {};
  bool _loadingLtp = false;
  String? _lastPosKey;
  int _ltpLoadGeneration = 0;
  static const _streamOwner = 'paper.positions';

  @override
  void initState() {
    super.initState();
    ref.listenManual<AsyncValue<Map<String, QuoteChange>>>(priceStreamProvider,
        (previous, next) {
      next.whenData((updates) {
        var changed = false;
        for (final entry in updates.entries) {
          final price = entry.value.lastPrice;
          if (price == null || !price.isFinite || price <= 0) continue;
          final key = canonicalPaperPositionSymbol(entry.key);
          if (!_activePositionKeys.contains(key)) continue;
          if (_ltpBySymbol[key] != price) {
            _ltpBySymbol[key] = price;
            changed = true;
          }
          _liveQuoteKeys.add(key);
        }
        if (changed && mounted) setState(() {});
      });
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _maybeRefreshLtps();
  }

  /// Prefers the F&O instrumentKey so stream subscriptions target
  /// /topic/fno/{instrumentKey} and live ticks match cleanly.
  static String _positionQuoteKey(OmsPosition p) {
    final raw = p.option?['instrumentKey'] ?? p.future?['instrumentKey'] ?? p.symbol;
    return raw.toString();
  }

  void _maybeRefreshLtps() {
    try {
      final state = context.read<PaperOmsCubit>().state;
      _activePositionKeys
        ..clear()
        ..addAll(state.positions
            .map((p) => canonicalPaperPositionSymbol(_positionQuoteKey(p)))
            .where((s) => s.isNotEmpty));
      final key = state.positions
          .map((p) => '${_positionQuoteKey(p)}:${p.qty}')
          .join('|');
      if (key == _lastPosKey && _ltpBySymbol.isNotEmpty) return;
      _lastPosKey = key;
      unawaited(_syncStreamScope(state.positions));
      _loadLtps(state.positions);
    } catch (_) {}
  }

  Future<void> _syncStreamScope(List<OmsPosition> positions) async {
    final instruments = positions
        .map((p) => canonicalPaperPositionSymbol(_positionQuoteKey(p)))
        .where((s) => s.isNotEmpty)
        .map((s) => MarketStreamInstrument(symbol: s, isIndexSymbol: false))
        .toList(growable: false);
    try {
      final service = await ref.read(priceServiceProvider.future);
      await service.replaceScope(_streamOwner, instruments);
    } catch (_) {}
  }

  @override
  void dispose() {
    unawaited(ref
        .read(priceServiceProvider.future)
        .then(
          (service) => service.releaseScope(_streamOwner),
        )
        .catchError((_) {}));
    super.dispose();
  }

  Future<void> _loadLtps(List<OmsPosition> positions) async {
    final loadGeneration = ++_ltpLoadGeneration;
    if (positions.isEmpty) {
      if (mounted) {
        setState(() {
          _ltpBySymbol.clear();
          _liveQuoteKeys.clear();
          _activePositionKeys.clear();
          _loadingLtp = false;
        });
      }
      return;
    }
    setState(() => _loadingLtp = true);
    final stubs = [
      for (final p in positions)
        if (_positionQuoteKey(p).trim().isNotEmpty)
          WatchlistStock(
            symbol: canonicalPaperPositionSymbol(_positionQuoteKey(p)),
            name: canonicalPaperPositionSymbol(p.symbol),
            exchange: 'NSE',
            ltp: 0,
            change: 0,
            changePercent: 0,
          ),
    ];
    final enriched = await _market.enrichQuotes(stubs);
    if (!mounted || loadGeneration != _ltpLoadGeneration) return;
    final activeKeys = positions
        .map((p) => canonicalPaperPositionSymbol(_positionQuoteKey(p)))
        .where((s) => s.isNotEmpty)
        .toSet();
    _ltpBySymbol.removeWhere((key, _) => !activeKeys.contains(key));
    _liveQuoteKeys.removeWhere((key) => !activeKeys.contains(key));
    final next = mergePaperPositionRestLtps(
      current: _ltpBySymbol,
      liveKeys: _liveQuoteKeys,
      restLtps: {
        for (final r in enriched) canonicalPaperPositionSymbol(r.symbol): r.ltp,
      },
    );
    setState(() {
      _ltpBySymbol
        ..clear()
        ..addAll(next);
      _loadingLtp = false;
    });
  }

  static ({Map<String, double> avg, double todayRealized}) _computeFromFills(
    List<OmsOrder> orders,
  ) {
    final filled = orders.where((o) => o.isFilled).toList()
      ..sort((a, b) {
        final ac = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bc = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return ac.compareTo(bc);
      });

    final qty = <String, double>{};
    final avg = <String, double>{};
    var todayRealized = 0.0;

    for (final o in filled) {
      final sym = canonicalPaperPositionSymbol(o.symbol);
      if (sym.isEmpty) continue;
      final q = o.filledQuantityAsDouble;
      final px = o.fillPriceAsDouble;
      if (q <= 0) continue;

      final side = o.side.toUpperCase();
      final curQty = qty[sym] ?? 0;
      final curAvg = avg[sym] ?? 0;

      if (side == 'BUY') {
        final newQty = curQty + q;
        avg[sym] = newQty <= 0 ? 0 : ((curAvg * curQty) + (px * q)) / newQty;
        qty[sym] = newQty;
      } else if (side == 'SELL') {
        final sellQty = q.clamp(0, curQty > 0 ? curQty : q);
        final realized = (px - curAvg) * sellQty;
        if (o.isCreatedToday) {
          todayRealized += realized;
        }
        final newQty = curQty - sellQty;
        qty[sym] = newQty;
        if (newQty <= 0) {
          avg[sym] = 0;
          qty[sym] = 0;
        }
      }
    }

    return (avg: avg, todayRealized: todayRealized);
  }

  List<_PosRow> _rows(PaperOmsState state) {
    final computed = _computeFromFills(state.orders);
    final rows = <_PosRow>[];
    for (final p in state.positions) {
      final sym = canonicalPaperPositionSymbol(p.symbol);
      final quoteKey = canonicalPaperPositionSymbol(_positionQuoteKey(p));
      final q = double.tryParse(p.qty) ?? 0;
      if (sym.isEmpty || q == 0) continue;
      final avg = computed.avg[sym] ?? 0;
      final ltp = _ltpBySymbol[quoteKey] ?? _ltpBySymbol[sym] ?? 0;
      final cost = avg * q.abs();
      final unrealized = ltp > 0 && avg > 0 ? (ltp - avg) * q : 0.0;
      final pct = cost > 0 ? (unrealized / cost) * 100 : 0.0;
      rows.add(
        _PosRow(
          symbol: sym,
          qty: q,
          avg: avg,
          ltp: ltp,
          unrealized: unrealized,
          unrealizedPct: pct,
        ),
      );
    }
    return rows;
  }

  Color _pnlColor(BuildContext context, double v) {
    final colors = context.colors;
    if (v < 0) return colors.marketNegativeIndicator;
    if (v > 0) return colors.marketPositiveIndicator;
    return colors.textPrimary;
  }

  void _handleTradeAction(BuildContext context, _PosRow p, String side) {
    showPaperOrderTicketSheet(
      context: context,
      symbol: p.symbol,
      side: side,
      onSymbolChanged: (_) {},
      onSideChanged: (_) {},
      onOrderPlaced: () {
        context.read<PaperOmsCubit>().refreshBooks();
      },
    );
  }

  void _handleExit(BuildContext context, _PosRow p) {
    final exitSide = p.qty > 0 ? 'SELL' : 'BUY';
    final exitQty = p.qty.abs().toStringAsFixed(0);
    showPaperOrderTicketSheet(
      context: context,
      symbol: p.symbol,
      side: exitSide,
      initialQuantity: exitQty,
      onSymbolChanged: (_) {},
      onSideChanged: (_) {},
      onOrderPlaced: () {
        context.read<PaperOmsCubit>().refreshBooks();
      },
    );
  }

  Widget _buildTable(BuildContext context, List<_PosRow> items) {
    final fmt = NumberFormat('#,##0.00');
    final colors = context.colors;
    return SortableTable<_PosRow>(
      items: items,
      initialSortColumnIndex: 0,
      initialSortDirection: SortDirection.ascending,
      columns: [
        SortableColumn(
          title: 'Symbol',
          flex: 2,
          sortBy: (p) => p.symbol,
          builder: (p) => Text(
            p.symbol,
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
        SortableColumn(
          title: 'Qty',
          sortBy: (p) => p.qty,
          textAlign: TextAlign.end,
          builder: (p) => Text(
            p.qty.toStringAsFixed(0),
            textAlign: TextAlign.end,
          ),
        ),
        SortableColumn(
          title: 'Avg',
          sortBy: (p) => p.avg,
          textAlign: TextAlign.end,
          builder: (p) => Text(
            p.avg > 0 ? fmt.format(p.avg) : '—',
            textAlign: TextAlign.end,
          ),
        ),
        SortableColumn(
          title: 'LTP',
          sortBy: (p) => p.ltp,
          textAlign: TextAlign.end,
          builder: (p) => Text(
            p.ltp > 0 ? fmt.format(p.ltp) : '—',
            textAlign: TextAlign.end,
          ),
        ),
        SortableColumn(
          title: 'P&L',
          sortBy: (p) => p.unrealized,
          textAlign: TextAlign.end,
          builder: (p) => Text(
            '₹${fmt.format(p.unrealized)}',
            textAlign: TextAlign.end,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: _pnlColor(context, p.unrealized),
                  fontWeight: FontWeight.w700,
                ),
          ),
        ),
        SortableColumn(
          title: 'P&L %',
          sortBy: (p) => p.unrealizedPct,
          textAlign: TextAlign.end,
          builder: (p) => Text(
            '${p.unrealizedPct.toStringAsFixed(2)}%',
            textAlign: TextAlign.end,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: _pnlColor(context, p.unrealizedPct),
                ),
          ),
        ),
        SortableColumn(
          title: 'Actions',
          textAlign: TextAlign.end,
          builder: (p) => Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: ModuleColors.market,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: () => _handleTradeAction(context, p, 'BUY'),
                child: const Text('Buy'),
              ),
              const SizedBox(width: 4),
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: colors.marketNegativeIndicator,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: () => _handleTradeAction(context, p, 'SELL'),
                child: const Text('Sell'),
              ),
              const SizedBox(width: 4),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  side: BorderSide(color: colors.divider),
                  foregroundColor: colors.textPrimary,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: () => _handleExit(context, p),
                child: const Text('Exit'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCard(BuildContext context, _PosRow p, int index) {
    return PaperPositionMobileCard(
      symbol: p.symbol,
      qty: p.qty,
      avg: p.avg,
      ltp: p.ltp,
      unrealized: p.unrealized,
      unrealizedPct: p.unrealizedPct,
      onBuy: () => _handleTradeAction(context, p, 'BUY'),
      onSell: () => _handleTradeAction(context, p, 'SELL'),
      onExit: () => _handleExit(context, p),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fmt = NumberFormat('#,##0.00');
    final isMobile = MediaQuery.sizeOf(context).width < 720;

    return BlocConsumer<PaperOmsCubit, PaperOmsState>(
      listenWhen: (p, c) => p.positions != c.positions || p.orders != c.orders,
      listener: (context, state) {
        _lastPosKey = null;
        _maybeRefreshLtps();
      },
      builder: (context, state) {
        final computed = _computeFromFills(state.orders);
        final rows = _rows(state);
        final unrealizedTotal =
            rows.fold<double>(0, (s, r) => s + r.unrealized);
        final todayPnl = computed.todayRealized + unrealizedTotal;

        Future<void> refresh() async {
          await context.read<PaperOmsCubit>().refreshBooks();
          _lastPosKey = null;
          _maybeRefreshLtps();
        }

        final pnlCard = Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.cardSurface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: colors.divider),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Today's P&L",
                      style: Theme.of(context)
                          .textTheme
                          .labelMedium
                          ?.copyWith(color: colors.textSecondary),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '₹${fmt.format(todayPnl)}',
                      style:
                          Theme.of(context).textTheme.headlineSmall?.copyWith(
                                color: _pnlColor(context, todayPnl),
                                fontWeight: FontWeight.w700,
                              ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'Realized ₹${fmt.format(computed.todayRealized)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Text(
                    'Unrealized ₹${fmt.format(unrealizedTotal)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ],
          ),
        );

        if (isMobile) {
          return RefreshIndicator(
            color: ModuleColors.market,
            onRefresh: refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              children: [
                pnlCard,
                const SizedBox(height: 12),
                if (_loadingLtp)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Center(
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ),
                if (state.loadingPositions)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  )
                else if (state.positionsError != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        state.positionsError!,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colors.statusError),
                      ),
                    ),
                  )
                else if (rows.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        'No open positions.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: colors.textSecondary,
                            ),
                      ),
                    ),
                  )
                else
                  for (var i = 0; i < rows.length; i++) ...[
                    if (i > 0) const SizedBox(height: 10),
                    _buildCard(context, rows[i], i),
                  ],
              ],
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
              child: Row(
                children: [
                  Text(
                    'Positions',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const Spacer(),
                  if (_loadingLtp)
                    const Padding(
                      padding: EdgeInsets.only(right: 8),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  else
                    IconButton(
                      tooltip: 'Refresh',
                      onPressed: refresh,
                      icon: const Icon(Icons.refresh),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: pnlCard,
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: AmAdaptiveTableCardView<_PosRow>(
                  items: rows,
                  breakpoint: 720,
                  spacing: 10,
                  emptyWidget: Center(
                    child: state.loadingPositions
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : state.positionsError != null
                            ? Text(
                                state.positionsError!,
                                textAlign: TextAlign.center,
                                style: TextStyle(color: colors.statusError),
                              )
                            : Text(
                                'No open positions.',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(
                                      color: colors.textSecondary,
                                    ),
                              ),
                  ),
                  tableBuilder: _buildTable,
                  cardBuilder: _buildCard,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
