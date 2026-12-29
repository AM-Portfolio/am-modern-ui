import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../paper_oms_cubit.dart';
import 'paper_order_ticket.dart';
import '../../../data/oms_models.dart';

/// Compact Buy/Sell ticket as a half-height bottom sheet (narrow / mobile).
Future<void> showPaperOrderTicketSheet({
  required BuildContext context,
  required String symbol,
  required String side,
  required ValueChanged<String> onSymbolChanged,
  required ValueChanged<String> onSideChanged,
  String? initialQuantity,
  bool lockQuantity = false,
  PaperOrderContract? contract,
  VoidCallback? onOrderPlaced,
  OmsOrder? editOrder,
  PaperOmsCubit? cubit,
}) async {
  final colors = context.colors;
  // Modal routes sit above the desk tree — re-provide the same cubit.
  final resolvedCubit = cubit ?? context.read<PaperOmsCubit>();
  GlobalBottomNavVisibility.pushModalLock();
  try {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: colors.scaffoldBackground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.lg)),
      ),
      builder: (sheetContext) {
        final media = MediaQuery.of(sheetContext);
        final height = media.size.height;
        final keyboardInset = media.viewInsets.bottom;
        final maxSheetHeight =
            (height - keyboardInset - 16).clamp(0.0, height * 0.9).toDouble();
        return BlocProvider<PaperOmsCubit>.value(
          value: resolvedCubit,
          child: Padding(
            padding: EdgeInsets.only(bottom: keyboardInset),
            child: SafeArea(
              top: false,
              child: AnimatedSize(
                alignment: Alignment.bottomCenter,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxSheetHeight),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: AppSpacing.sm),
                      Center(
                        child: Container(
                          width: 36,
                          height: AppSpacing.xs,
                          decoration: BoxDecoration(
                            color: colors.divider,
                            borderRadius: BorderRadius.circular(AppRadii.pill),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      PaperOrderTicket(
                        symbol: symbol,
                        side: side,
                        initialQuantity: initialQuantity,
                        lockQuantity: lockQuantity,
                        contract: contract,
                        editOrder: editOrder,
                        compact: true,
                        floating: false,
                        onSymbolChanged: onSymbolChanged,
                        onSideChanged: onSideChanged,
                        onCloseFloat: () => Navigator.of(sheetContext).pop(),
                        onOrderPlaced: () {
                          onOrderPlaced?.call();
                          if (sheetContext.mounted) {
                            Navigator.of(sheetContext).pop();
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  } finally {
    GlobalBottomNavVisibility.popModalLock();
  }
}
