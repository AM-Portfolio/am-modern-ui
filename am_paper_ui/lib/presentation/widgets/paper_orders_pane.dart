import 'package:am_common/am_common.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../data/oms_models.dart';
import '../paper_oms_cubit.dart';
import '../paper_oms_state.dart';
import 'paper_order_mobile_card.dart';
import 'order_ticket/paper_order_ticket_sheet.dart';

enum _OrdersFilter { all, pending, executed, failed }

const _typeOptions = <String>[
  'ALL',
  'MARKET',
  'LIMIT',
  'SUPER',
  'TRAIL',
  'STOP',
];

class _OrderRow {
  const _OrderRow({
    required this.order,
    required this.side,
    required this.symbol,
    required this.orderType,
    required this.qtyLabel,
    required this.price,
    required this.displayStatus,
    required this.statusBadge,
    required this.time,
    required this.timeLabel,
    required this.timeLabelShort,
  });

  final OmsOrder order;
  final String side;
  final String symbol;
  final String orderType;
  final String qtyLabel;
  final double price;
  final String displayStatus;
  final String statusBadge;
  final DateTime time;
  final String timeLabel;
  final String timeLabelShort;
}

/// Today's paper orders — compact chrome matching Orders target UI.
class PaperOrdersPane extends StatefulWidget {
  const PaperOrdersPane({super.key, this.onReorder});

  /// Opens ticket prefilled for Re-order / Retry.
  final void Function(OmsOrder order)? onReorder;

  @override
  State<PaperOrdersPane> createState() => _PaperOrdersPaneState();
}

class _PaperOrdersPaneState extends State<PaperOrdersPane> {
  static const _defaultPageSize = 25;
  static const _pageSizeOptions = <int>[25, 50];

  _OrdersFilter _filter = _OrdersFilter.all;
  String _typeFilter = 'ALL';
  String _symbolQuery = '';
  int _pageSize = _defaultPageSize;
  int _page = 0;
  String? _expandedOrderId;

  @override
  void initState() {
    super.initState();
    OrdersSearchBridge.bind(
      applySearchQuery: (q) {
        if (!mounted) return;
        setState(() {
          _symbolQuery = q.trim();
          _resetPage();
        });
      },
      focusOrder: (orderId) {
        if (!mounted) return;
        setState(() {
          _filter = _OrdersFilter.all;
          _typeFilter = 'ALL';
          _resetPage();
        });
        final state = context.read<PaperOmsCubit>().state;
        OmsOrder? match;
        for (final o in state.orders) {
          if (o.orderId == orderId) {
            match = o;
            break;
          }
        }
        if (match != null) {
          // Capture the promoted value before entering the post-frame callback;
          // Dart cannot retain promotion of a mutable nullable local in a closure.
          final matchedOrder = match;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            if (matchedOrder.isWorking ||
                matchedOrder.isRejected ||
                matchedOrder.isCancelled) {
              setState(() => _expandedOrderId = matchedOrder.orderId);
            } else {
              _showActionsSheet(context, state, matchedOrder);
            }
          });
        }
      },
    );
  }

  @override
  void dispose() {
    OrdersSearchBridge.unbind();
    super.dispose();
  }

  void _resetPage() => _page = 0;

  void _syncSearchIndex(List<_OrderRow> rows) {
    OrdersSearchBridge.updateIndex([
      for (final r in rows)
        OrdersSearchIndexEntry(
          id: r.order.orderId,
          title: r.symbol,
          subtitle: '${r.side} ${r.orderType} · ${r.statusBadge}',
          haystack: [
            r.symbol,
            r.side,
            r.orderType,
            r.displayStatus,
            r.statusBadge,
            r.order.orderId,
          ].join(' ').toLowerCase(),
        ),
    ]);
  }

  List<_OrderRow> _pageSlice(List<_OrderRow> rows) {
    if (rows.isEmpty) return const [];
    final pages = (rows.length / _pageSize).ceil().clamp(1, 0x7fffffff);
    final page = _page.clamp(0, pages - 1);
    final start = page * _pageSize;
    final end = (start + _pageSize).clamp(0, rows.length);
    return rows.sublist(start, end);
  }

  Widget _paginationFooter(BuildContext context, int totalItems) {
    if (totalItems == 0) return const SizedBox.shrink();
    final colors = context.colors;
    final totalPages = (totalItems / _pageSize).ceil().clamp(1, 0x7fffffff);
    final page = _page.clamp(0, totalPages - 1);
    final labelStyle = Theme.of(context).textTheme.labelSmall?.copyWith(
          color: colors.textSecondary,
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
      child: Row(
        children: [
          Text('${page + 1} / $totalPages', style: labelStyle),
          const Spacer(),
          Text('Rows', style: labelStyle),
          const SizedBox(width: 8),
          SizedBox(
            width: 88,
            child: CustomDropdown<int>(
              value: _pageSize,
              height: 32,
              fontSize: 12,
              iconSize: 16,
              borderRadius: 6,
              isExpanded: true,
              primaryColor: ModuleColors.market,
              backgroundColor: colors.cardSurface,
              borderColor: colors.divider,
              textColor: colors.textPrimary,
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              items: [
                for (final s in _pageSizeOptions)
                  s.toSimpleDropdownItem(text: '$s', fontSize: 12),
              ],
              onChanged: (v) {
                if (v == null) return;
                setState(() {
                  _pageSize = v;
                  _resetPage();
                });
              },
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_left, size: 20),
            onPressed: page > 0 ? () => setState(() => _page = page - 1) : null,
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right, size: 20),
            onPressed: page < totalPages - 1
                ? () => setState(() => _page = page + 1)
                : null,
          ),
        ],
      ),
    );
  }

  static String _statusBadgeFor(OmsOrder o) {
    if (o.isWorking) return 'Pending';
    if (o.isFilled) return 'Executed';
    if (o.isRejected || o.isCancelled) return 'Failed';
    return o.displayStatus;
  }

  List<_OrderRow> _todayRows(PaperOmsState state) {
    final timeFmt = DateFormat('HH:mm:ss');
    final shortFmt = DateFormat('h:mm:ss a');
    final today = state.orders.where((o) {
      if (!o.isCreatedToday) return false;
      return o.isFilled || o.isWorking || o.isRejected || o.isCancelled;
    }).toList()
      ..sort((a, b) {
        final ac = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bc = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bc.compareTo(ac);
      });

    return [
      for (final o in today)
        _OrderRow(
          order: o,
          side: o.side.toUpperCase(),
          symbol: o.symbol.trim().toUpperCase(),
          orderType: o.orderType.toUpperCase(),
          qtyLabel: o.qtyDisplayLabel,
          price: o.displayPrice,
          displayStatus: o.displayStatus,
          statusBadge: _statusBadgeFor(o),
          time: o.createdAtLocal ?? DateTime.fromMillisecondsSinceEpoch(0),
          timeLabel: o.createdAtLocal != null
              ? timeFmt.format(o.createdAtLocal!)
              : '—',
          timeLabelShort: o.createdAtLocal != null
              ? shortFmt.format(o.createdAtLocal!)
              : '—',
        ),
    ];
  }

  List<_OrderRow> _applyFilters(List<_OrderRow> rows) {
    final q = _symbolQuery.trim().toUpperCase();
    return rows.where((r) {
      switch (_filter) {
        case _OrdersFilter.all:
          break;
        case _OrdersFilter.pending:
          if (!r.order.isWorking) return false;
        case _OrdersFilter.executed:
          if (!r.order.isFilled) return false;
        case _OrdersFilter.failed:
          if (!r.order.isRejected && !r.order.isCancelled) return false;
      }
      if (_typeFilter != 'ALL' && r.orderType != _typeFilter) return false;
      if (q.isNotEmpty && !r.symbol.contains(q)) return false;
      return true;
    }).toList();
  }

  Color _sideColor(BuildContext context, String side) {
    final colors = context.colors;
    return side == 'SELL'
        ? colors.marketNegativeIndicator
        : ModuleColors.market;
  }

  Color _statusColor(BuildContext context, String displayStatus) {
    final colors = context.colors;
    switch (displayStatus) {
      case 'OPEN':
        return colors.statusWarning;
      case 'FILLED':
        return colors.marketPositiveIndicator;
      case 'REJECTED':
      case 'CANCELLED':
        return colors.statusError;
      default:
        return colors.textSecondary;
    }
  }

  Color _badgeColor(BuildContext context, String badge) {
    final colors = context.colors;
    switch (badge) {
      case 'Pending':
        return colors.statusWarning;
      case 'Executed':
        return colors.marketPositiveIndicator;
      case 'Failed':
        return colors.statusError;
      default:
        return colors.textSecondary;
    }
  }

  Widget _sideChip(BuildContext context, String side) {
    final c = _sideColor(context, side);
    return Text(
      side,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: c,
            fontWeight: FontWeight.w700,
          ),
    );
  }

  Widget _statusPill(BuildContext context, String displayStatus) {
    final c = _statusColor(context, displayStatus);
    return Text(
      displayStatus,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: c,
            fontWeight: FontWeight.w600,
          ),
    );
  }

  Widget _symbolCell(BuildContext context, String symbol) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: Text(
            symbol,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(
            color: context.colors.divider.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(3),
          ),
          child: Text(
            'NSE',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: context.colors.textSecondary,
                  fontSize: 10,
                ),
          ),
        ),
        const SizedBox(width: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(
            color: context.colors.divider.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(3),
          ),
          child: Text(
            'CNC',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: context.colors.textSecondary,
                  fontSize: 10,
                ),
          ),
        ),
      ],
    );
  }

  Widget _filterChip(
    BuildContext context, {
    required String label,
    required int count,
    required bool selected,
    required VoidCallback onTap,
    Color? countColor,
  }) {
    final colors = context.colors;
    final accent = ModuleColors.market;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? accent : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? accent : colors.divider),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (countColor != null && !selected) ...[
              Container(
                width: 6,
                height: 6,
                decoration:
                    BoxDecoration(color: countColor, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              '$label $count',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected
                        ? Colors.white
                        : (countColor ?? colors.textSecondary),
                  ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _actions(BuildContext context, PaperOmsState state, _OrderRow r) {
    final o = r.order;
    final busy = state.submitting;
    if (o.isWorking) {
      return TextButton(
        onPressed:
            busy ? null : () => context.read<PaperOmsCubit>().cancel(o.orderId),
        style: TextButton.styleFrom(
          foregroundColor: context.colors.statusError,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: const Text('Cancel'),
      );
    }
    if (o.isFilled) {
      return TextButton(
        onPressed: widget.onReorder == null ? null : () => widget.onReorder!(o),
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: const Text('Re-order'),
      );
    }
    if (o.isRejected || o.isCancelled) {
      final isExpanded = _expandedOrderId == o.orderId;
      final accent =
          ModuleColorProvider.maybeOf(context) ?? ModuleColors.market;
      return TextButton(
        onPressed: () => setState(() {
          _expandedOrderId = isExpanded ? null : o.orderId;
        }),
        style: TextButton.styleFrom(
          foregroundColor: accent,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Text(isExpanded ? 'Hide' : 'Details'),
      );
    }
    return const SizedBox.shrink();
  }

  Future<void> _showActionsSheet(
    BuildContext context,
    PaperOmsState state,
    OmsOrder o,
  ) async {
    final busy = state.submitting;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        final colors = ctx.colors;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${o.symbol.toUpperCase()} · ${o.side.toUpperCase()}',
                  style: Theme.of(ctx).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${o.orderType.toUpperCase()} · ${_statusBadgeFor(o)}',
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                        color: colors.textSecondary,
                      ),
                ),
                const SizedBox(height: 12),
                if (o.isWorking)
                  ListTile(
                    leading:
                        Icon(Icons.cancel_outlined, color: colors.statusError),
                    title: const Text('Cancel'),
                    enabled: !busy,
                    onTap: busy
                        ? null
                        : () {
                            Navigator.of(ctx).pop();
                            context.read<PaperOmsCubit>().cancel(o.orderId);
                          },
                  ),
                if (o.isFilled)
                  ListTile(
                    leading: const Icon(Icons.replay),
                    title: const Text('Re-order'),
                    enabled: widget.onReorder != null,
                    onTap: widget.onReorder == null
                        ? null
                        : () {
                            Navigator.of(ctx).pop();
                            widget.onReorder!(o);
                          },
                  ),
                if (o.isRejected)
                  ListTile(
                    leading: const Icon(Icons.info_outline),
                    title: const Text('Details'),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      setState(() => _expandedOrderId = o.orderId);
                    },
                  ),
                if (!o.isWorking && !o.isFilled && !o.isRejected)
                  ListTile(
                    leading: const Icon(Icons.close),
                    title: const Text('Close'),
                    onTap: () => Navigator.of(ctx).pop(),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTable(
      BuildContext context, PaperOmsState state, List<_OrderRow> items) {
    final fmt = NumberFormat('#,##0.00');
    final colors = context.colors;
    _OrderRow? expandedRow;
    if (_expandedOrderId != null) {
      for (final r in items) {
        if (r.order.orderId == _expandedOrderId &&
            (r.order.isRejected || r.order.isCancelled)) {
          expandedRow = r;
          break;
        }
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: PaginatedSortableTable<_OrderRow>(
            items: items,
            pageSize: _defaultPageSize,
            pageSizeOptions: _pageSizeOptions,
            initialSortColumnIndex: 0,
            initialSortDirection: SortDirection.descending,
            emptyMessage: 'No orders today.',
            columns: [
              SortableColumn(
                title: 'Time',
                textAlign: TextAlign.center,
                sortBy: (r) => r.time.millisecondsSinceEpoch,
                builder: (r) => Center(
                  child: Text(
                    r.timeLabel,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              SortableColumn(
                title: 'Side',
                textAlign: TextAlign.center,
                sortBy: (r) => r.side,
                builder: (r) => Center(
                  child: _sideChip(context, r.side),
                ),
              ),
              SortableColumn(
                title: 'Symbol',
                flex: 2,
                textAlign: TextAlign.center,
                sortBy: (r) => r.symbol,
                builder: (r) => _symbolCell(context, r.symbol),
              ),
              SortableColumn(
                title: 'Type',
                textAlign: TextAlign.center,
                sortBy: (r) => r.orderType,
                builder: (r) => Center(
                  child: Text(
                    r.orderType,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              SortableColumn(
                title: 'Qty',
                sortBy: (r) => r.order.quantityAsDouble,
                textAlign: TextAlign.center,
                builder: (r) => Center(
                  child: Text(
                    r.qtyLabel,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              SortableColumn(
                title: 'Price',
                sortBy: (r) => r.price,
                textAlign: TextAlign.center,
                builder: (r) => Center(
                  child: Text(
                    r.price > 0 ? '₹${fmt.format(r.price)}' : '—',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              SortableColumn(
                title: 'Status',
                textAlign: TextAlign.center,
                sortBy: (r) => r.displayStatus,
                builder: (r) => Center(
                  child: _statusPill(context, r.displayStatus),
                ),
              ),
              SortableColumn(
                title: 'Actions',
                textAlign: TextAlign.center,
                sortBy: (r) => r.displayStatus,
                builder: (r) => Center(
                  child: _actions(context, state, r),
                ),
              ),
            ],
          ),
        ),
        if (expandedRow != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: colors.statusError.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: colors.statusError.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.error_outline,
                  size: 16,
                  color: colors.statusError,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${expandedRow.symbol} · ${expandedRow.side} ${expandedRow.orderType} (${expandedRow.displayStatus})',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: colors.statusError,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        expandedRow.order.rejectReason == null ||
                                expandedRow.order.rejectReason!.isEmpty
                            ? 'No reject reason.'
                            : omsRejectMessage(expandedRow.order.rejectReason),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: colors.textPrimary,
                            ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: Icon(Icons.close, size: 16, color: colors.textSecondary),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  tooltip: 'Hide',
                  onPressed: () => setState(() => _expandedOrderId = null),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildCard(BuildContext context, PaperOmsState state, _OrderRow r) {
    final isFailed = r.order.isRejected || r.order.isCancelled;
    final canActInline = r.order.isWorking || isFailed;
    final failureReason = isFailed
        ? (r.order.rejectReason == null || r.order.rejectReason!.isEmpty
            ? 'No reject reason.'
            : omsRejectMessage(r.order.rejectReason))
        : null;
    return PaperOrderMobileCard(
      side: r.side,
      symbol: r.symbol,
      orderType: r.orderType,
      qtyLabel: r.qtyLabel,
      price: r.price,
      statusBadge: r.statusBadge,
      statusColor: _badgeColor(context, r.statusBadge),
      metaStatus: r.displayStatus,
      timeLabel: r.timeLabelShort,
      orderId: r.order.orderId,
      onTap: canActInline
          ? () => setState(() {
                _expandedOrderId = _expandedOrderId == r.order.orderId
                    ? null
                    : r.order.orderId;
              })
          : () => _showActionsSheet(context, state, r.order),
      actionsExpanded: r.order.isWorking && _expandedOrderId == r.order.orderId,
      onToggleActions: canActInline
          ? () => setState(() {
                _expandedOrderId = _expandedOrderId == r.order.orderId
                    ? null
                    : r.order.orderId;
              })
          : null,
      failureReason: failureReason,
      failureExpanded: isFailed && _expandedOrderId == r.order.orderId,
      enableSwipe: MediaQuery.sizeOf(context).width < 720 && r.order.isWorking,
      onCancel: () => context.read<PaperOmsCubit>().cancel(r.order.orderId),
      onEdit: () => _showEditTicket(context, r.order),
    );
  }

  Future<void> _showEditTicket(BuildContext context, OmsOrder order) {
    return showPaperOrderTicketSheet(
      context: context,
      symbol: order.symbol,
      side: order.side,
      editOrder: order,
      onSymbolChanged: (_) {},
      onSideChanged: (_) {},
      onOrderPlaced: () => context.read<PaperOmsCubit>().refreshBooks(),
    );
  }

  Widget _typeDropdown(BuildContext context) {
    final colors = context.colors;
    return SizedBox(
      width: 118,
      child: CustomDropdown<String>(
        value: _typeFilter,
        height: 32,
        fontSize: 12,
        iconSize: 16,
        borderRadius: 8,
        isExpanded: true,
        primaryColor: ModuleColors.market,
        backgroundColor: colors.cardSurface,
        borderColor: colors.divider,
        textColor: colors.textPrimary,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10),
        items: [
          for (final t in _typeOptions)
            t.toSimpleDropdownItem(
              text: t == 'ALL' ? 'Type' : t,
              fontSize: 12,
            ),
        ],
        onChanged: (v) {
          if (v == null) return;
          setState(() {
            _typeFilter = v;
            _resetPage();
          });
        },
      ),
    );
  }

  List<Widget> _filterChips(
    BuildContext context,
    int total,
    int pending,
    int filled,
    int failed,
  ) {
    final colors = context.colors;
    return [
      _filterChip(
        context,
        label: 'All',
        count: total,
        selected: _filter == _OrdersFilter.all,
        onTap: () => setState(() {
          _filter = _OrdersFilter.all;
          _resetPage();
        }),
      ),
      _filterChip(
        context,
        label: 'Pending',
        count: pending,
        countColor: colors.statusWarning,
        selected: _filter == _OrdersFilter.pending,
        onTap: () => setState(() {
          _filter = _OrdersFilter.pending;
          _resetPage();
        }),
      ),
      _filterChip(
        context,
        label: 'Executed',
        count: filled,
        countColor: colors.marketPositiveIndicator,
        selected: _filter == _OrdersFilter.executed,
        onTap: () => setState(() {
          _filter = _OrdersFilter.executed;
          _resetPage();
        }),
      ),
      _filterChip(
        context,
        label: 'Failed',
        count: failed,
        countColor: colors.statusError,
        selected: _filter == _OrdersFilter.failed,
        onTap: () => setState(() {
          _filter = _OrdersFilter.failed;
          _resetPage();
        }),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isMobile = MediaQuery.sizeOf(context).width < 720;

    return BlocBuilder<PaperOmsCubit, PaperOmsState>(
      builder: (context, state) {
        final all = _todayRows(state);
        _syncSearchIndex(all);
        final pending = all.where((r) => r.order.isWorking).length;
        final filled = all.where((r) => r.order.isFilled).length;
        final failed =
            all.where((r) => r.order.isRejected || r.order.isCancelled).length;
        final filtered = _applyFilters(all);
        final pageItems = _pageSlice(filtered);

        Future<void> refresh() => context.read<PaperOmsCubit>().refreshBooks();

        final fmt = NumberFormat('#,##0.00');
        final accent =
            ModuleColorProvider.maybeOf(context) ?? ModuleColors.market;
        final walletBalance = double.tryParse(state.wallet?.available ?? '') ?? 0;

        // No title / refresh — one scrollable row: All…Failed + Type + Wallet pill.
        final header = Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 0),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                if (pending > 0) ...[
                  TextButton(
                    onPressed: state.submitting
                        ? null
                        : () =>
                            context.read<PaperOmsCubit>().cancelAllPending(),
                    style: TextButton.styleFrom(
                      foregroundColor: colors.statusError,
                      disabledForegroundColor: colors.textMuted,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: const Text('Cancel all'),
                  ),
                  const SizedBox(width: 8),
                ],
                for (final chip in _filterChips(
                  context,
                  all.length,
                  pending,
                  filled,
                  failed,
                )) ...[
                  chip,
                  const SizedBox(width: 8),
                ],
                _typeDropdown(context),
                const SizedBox(width: 8),
                Container(
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: accent.withValues(alpha: 0.32)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.account_balance_wallet_outlined,
                        size: 14,
                        color: accent,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Paper Wallet ₹${fmt.format(walletBalance)}',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: accent,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ],
                  ),
                ),
                if (_symbolQuery.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  InputChip(
                    label: Text(_symbolQuery.toUpperCase()),
                    onDeleted: () => setState(() {
                      _symbolQuery = '';
                      _resetPage();
                    }),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ],
              ],
            ),
          ),
        );

        final empty = Center(
          child: state.loadingOrders
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : state.ordersError != null
                  ? Text(
                      state.ordersError!,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: colors.statusError,
                          ),
                    )
                  : filtered.isEmpty && all.isNotEmpty
                      ? Text(
                          'No orders match filters.',
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: colors.textSecondary,
                                  ),
                        )
                      : const PaperTradingEmptyState(),
        );

        if (isMobile) {
          return RefreshIndicator(
            color: ModuleColors.market,
            onRefresh: refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                header,
                const SizedBox(height: 8),
                if (filtered.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: empty,
                  )
                else ...[
                  for (final row in pageItems) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: _buildCard(context, state, row),
                    ),
                    const SizedBox(height: 8),
                  ],
                  _paginationFooter(context, filtered.length),
                ],
              ],
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            const SizedBox(height: 8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: AmAdaptiveTableCardView<_OrderRow>(
                  items: filtered,
                  breakpoint: 720,
                  spacing: 8,
                  emptyWidget: empty,
                  tableBuilder: (ctx, items) => _buildTable(ctx, state, items),
                  cardBuilder: (ctx, r, i) => _buildCard(ctx, state, r),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
