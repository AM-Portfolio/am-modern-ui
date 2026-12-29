import 'package:am_design_system/am_design_system.dart';
import 'package:am_market_ui/core/styles/market_theme_extension.dart';
import 'package:am_market_ui/features/f_o/fo_lot_size_config.dart';
import 'package:am_market_ui/features/f_o/presentation/widgets/futures_contract_details_card.dart';
import 'package:am_market_ui/features/f_o/providers/fo_provider.dart';
import 'package:am_market_ui/features/f_o/providers/futures_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class FuturesSelectedContractCard extends ConsumerWidget {
  const FuturesSelectedContractCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final marketTheme = context.marketTheme;
    final activeSymbol = ref.watch(foActiveSymbolProvider) ?? 'TCS';
    final selectedContract = ref.watch(activeFutureContractWithQuoteProvider);

    final tradingSymbol = selectedContract != null
        ? (selectedContract['trading_symbol'] ??
                selectedContract['tradingSymbol'] ??
                '$activeSymbol FUT')
            .toString()
        : '$activeSymbol FUT';

    final expiryStr = FuturesContractDetailsCard.formatExpiry(selectedContract);
    final ltp = (selectedContract?['ltp'] as num?)?.toDouble();
    final change = (selectedContract?['change'] as num?)?.toDouble();
    final pChange = (selectedContract?['pChange'] as num?)?.toDouble();
    final isPositive = (change ?? 0) >= 0;
    final deltaColor = isPositive ? marketTheme.positive : marketTheme.negative;
    final lotSize = FoLotSizeConfig.resolveLotSize(
      symbol: activeSymbol,
      contract: selectedContract,
    );

    final isIndex = tradingSymbol.contains('FUTIDX') ||
        tradingSymbol.startsWith('NIFTY') ||
        tradingSymbol.startsWith('BANKNIFTY') ||
        tradingSymbol.startsWith('FINNIFTY') ||
        tradingSymbol.startsWith('MIDCPNIFTY');

    final instType = isIndex ? 'FUTIDX' : 'FUTSTK';
    final instDesc = isIndex
        ? 'Instrument Type: Index Futures Contract'
        : 'Instrument Type: Stock Futures Contract';

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 320;
        final headingSize = isNarrow ? 15.0 : 18.0;
        final priceSize = isNarrow ? 20.0 : 24.0;
        final cardPadding = isNarrow ? 12.0 : 16.0;

        return Container(
          padding: EdgeInsets.all(cardPadding),
          decoration: BoxDecoration(
            color: colors.surface.withValues(alpha: 0.5),
            border: Border.all(color: colors.border.withValues(alpha: 0.5)),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Selected Contract',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: colors.textSecondary,
                      fontSize: isNarrow ? 11 : 12,
                      fontWeight: FontWeight.w500)),
              SizedBox(height: isNarrow ? 8 : 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    tradingSymbol,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: headingSize),
                  ),
                  _buildReadOnlyBadge(
                      context, instType, ModuleColors.market, instDesc),
                  _buildReadOnlyBadge(context, 'NSE_FO', colors.textSecondary,
                      'Exchange Segment: National Stock Exchange F&O'),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '$activeSymbol Futures - NSE Segment',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: colors.textSecondary, fontSize: isNarrow ? 11 : 12),
              ),
              SizedBox(height: isNarrow ? 10 : 14),

              // Price Readout
              Wrap(
                spacing: 8,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    ltp == null ? '—' : '₹${ltp.toStringAsFixed(2)}',
                    style: TextStyle(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: priceSize),
                  ),
                  if (change != null)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isPositive
                              ? Icons.arrow_drop_up
                              : Icons.arrow_drop_down,
                          color: deltaColor,
                          size: 20,
                        ),
                        Flexible(
                          child: Text(
                            '${change.toStringAsFixed(2)}${pChange == null ? '' : ' (${pChange.toStringAsFixed(2)}%)'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: deltaColor,
                                fontWeight: FontWeight.bold,
                                fontSize: isNarrow ? 12 : 14),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(formatFutureQuoteTimestamp(selectedContract),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colors.textSecondary, fontSize: 11)),
              SizedBox(height: isNarrow ? 10 : 14),

              // Expiry & Lot Size Footer
              Container(
                padding: EdgeInsets.symmetric(
                    horizontal: isNarrow ? 10 : 12, vertical: isNarrow ? 8 : 10),
                decoration: BoxDecoration(
                  color: colors.surface.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Expiry',
                              style: TextStyle(
                                  color: colors.textSecondary, fontSize: 11)),
                          const SizedBox(height: 2),
                          Text(expiryStr,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: colors.textPrimary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: isNarrow ? 12 : 13)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('Lot Size',
                              style: TextStyle(
                                  color: colors.textSecondary, fontSize: 11)),
                          const SizedBox(height: 2),
                          Text('$lotSize',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: colors.textPrimary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: isNarrow ? 12 : 13)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildReadOnlyBadge(
      BuildContext context, String label, Color color, String tooltipText) {
    final colors = context.colors;
    return Tooltip(
      message: tooltipText,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: ModuleColors.market.withValues(alpha: 0.6)),
      ),
      textStyle: TextStyle(color: colors.textPrimary, fontSize: 11),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          border: Border.all(color: color.withValues(alpha: 0.35)),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
              color: color, fontWeight: FontWeight.w600, fontSize: 10),
        ),
      ),
    );
  }
}
