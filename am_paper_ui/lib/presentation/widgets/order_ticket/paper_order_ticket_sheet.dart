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
  PaperOrderContract? contract,
  VoidCallback? onOrderPlaced,
  OmsOrder? editOrder,
}) async {
  final colors = context.colors;
  // Modal routes sit above the desk tree — re-provide the same cubit.
  final cubit = context.read<PaperOmsCubit>();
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
        final height = MediaQuery.sizeOf(sheetContext).height;
        return BlocProvider<PaperOmsCubit>.value(
          value: cubit,
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
            ),
            child: SafeArea(
              top: false,
              child: SizedBox(
                // Half page; user can scroll inside the compact ticket.
                height: height * 0.52,
                child: Column(
                  children: [
                    const SizedBox(height: AppSpacing.sm),
                    Container(
                      width: 36,
                      height: AppSpacing.xs,
                      decoration: BoxDecoration(
                        color: colors.divider,
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Expanded(
                      child: PaperOrderTicket(
                        symbol: symbol,
                        side: side,
                        initialQuantity: initialQuantity,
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
                    ),
                  ],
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
