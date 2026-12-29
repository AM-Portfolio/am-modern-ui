import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../paper_oms_cubit.dart';
import '../../paper_oms_state.dart';
import '../../../data/oms_models.dart';
import 'mobile/paper_order_ticket_mobile.dart';
import 'order_ticket_controller.dart';
import 'web/paper_order_ticket_web.dart';
import '../paper_position_quote_merge.dart';

/// Groww-like order panel — theme / market tokens only; places via PaperOmsCubit.
class PaperOrderTicket extends StatefulWidget {
  const PaperOrderTicket({
    super.key,
    required this.symbol,
    this.contract,
    this.side = 'BUY',
    this.initialQuantity,
    this.lockQuantity = false,
    this.onSymbolChanged,
    this.onSideChanged,
    this.onOrderPlaced,
    this.editOrder,
    this.compact = false,
    this.floating = false,
    this.onToggleFloat,
    this.onCloseFloat,
    this.onHeaderDragUpdate,
    this.onHeaderDragEnd,
  });

  final String symbol;
  final PaperOrderContract? contract;
  final String side;
  final String? initialQuantity;
  final bool lockQuantity;
  final ValueChanged<String>? onSymbolChanged;
  final ValueChanged<String>? onSideChanged;

  /// Called after a successful place (filled or working), before toast.
  final VoidCallback? onOrderPlaced;
  final OmsOrder? editOrder;

  /// Mobile half-sheet: denser layout, fewer chrome blocks.
  final bool compact;

  /// When true, show float/close controls and enable header drag.
  final bool floating;
  final VoidCallback? onToggleFloat;
  final VoidCallback? onCloseFloat;
  final GestureDragUpdateCallback? onHeaderDragUpdate;
  final GestureDragEndCallback? onHeaderDragEnd;

  @override
  State<PaperOrderTicket> createState() => _PaperOrderTicketState();
}

class _PaperOrderTicketState extends State<PaperOrderTicket> {
  late final OrderTicketController _controller;

  @override
  void initState() {
    super.initState();
    _controller = OrderTicketController();
    _syncCallbacks();
    if (widget.editOrder != null) {
      _controller.initEdit(order: widget.editOrder!, compact: widget.compact);
    } else {
      _controller.init(
        compact: widget.compact,
        side: widget.side,
        symbol: widget.symbol,
        initialQuantity: widget.initialQuantity,
        contract: widget.contract,
        lockQuantity: widget.lockQuantity,
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.editOrder == null) {
        _controller.loadFavorite(context);
      }
    });
  }

  @override
  void didUpdateWidget(covariant PaperOrderTicket oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncCallbacks();
    _controller.lockQuantity = widget.lockQuantity;
    _controller.syncFromWidget(
      symbol: widget.symbol,
      side: widget.side,
      contract: widget.contract,
      initialQuantity: widget.initialQuantity,
    );
  }

  void _syncCallbacks() {
    _controller.onSideChanged = widget.onSideChanged;
    _controller.onOrderPlaced = widget.onOrderPlaced;
  }

  @override
  void dispose() {
    _controller.dispose();
    _controller.disposeControllers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PaperOmsCubit, PaperOmsState>(
      builder: (context, state) {
        _controller.availableBalance =
            state.wallet == null ? null : double.tryParse(state.wallet!.available);
        final symKey = canonicalPaperPositionSymbol(widget.symbol);
        double? heldQty;
        if (widget.contract == null && symKey.isNotEmpty) {
          for (final p in state.positions) {
            if (p.option == null &&
                p.future == null &&
                canonicalPaperPositionSymbol(p.symbol) == symKey) {
              heldQty = double.tryParse(p.qty);
              break;
            }
          }
        }
        _controller.heldEquityQty = heldQty;
        return ListenableBuilder(
          listenable: _controller,
          builder: (context, _) {
            if (widget.compact) {
              return PaperOrderTicketMobile(
                controller: _controller,
                symbol: widget.symbol,
                wallet: state.wallet,
                submitting: state.submitting,
                onCloseFloat: widget.onCloseFloat,
              );
            }
            return PaperOrderTicketWeb(
              controller: _controller,
              symbol: widget.symbol,
              wallet: state.wallet,
              submitting: state.submitting,
              floating: widget.floating,
              onToggleFloat: widget.onToggleFloat,
              onCloseFloat: widget.onCloseFloat,
              onHeaderDragUpdate: widget.onHeaderDragUpdate,
              onHeaderDragEnd: widget.onHeaderDragEnd,
            );
          },
        );
      },
    );
  }
}
