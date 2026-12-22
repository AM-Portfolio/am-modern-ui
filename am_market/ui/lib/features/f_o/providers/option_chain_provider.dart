import 'package:am_market_ui/features/f_o/providers/fo_provider.dart';
import 'package:am_common/am_common.dart';
import 'package:am_market_ui/core/services/market_data_sdk_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Cache for option chain responses to ensure instant tab switching (< 10ms)
final _optionChainCache = <String, Map<String, dynamic>>{};

/// Fetches the option chain for the active symbol with instant cached responses.
final optionChainProvider = FutureProvider<Map<String, dynamic>?>((ref) async {
  final symbol = ref.watch(foActiveSymbolProvider);
  if (symbol == null || symbol.trim().isEmpty) return null;
  final expiryDate = ref.watch(foSelectedExpiryProvider);

  final cacheKey = '${symbol.toUpperCase().trim()}_${expiryDate ?? ''}';

  // Return cached result immediately if available to prevent UI delay
  if (_optionChainCache.containsKey(cacheKey)) {
    // Background refresh in un-blocking manner if needed
    _fetchAndCacheOptionChain(symbol, expiryDate, cacheKey);
    return _optionChainCache[cacheKey];
  }

  return await _fetchAndCacheOptionChain(symbol, expiryDate, cacheKey);
});

/// Merges the existing REST snapshot with ticks from the shared market STOMP
/// connection. The REST response remains the fallback for fields not present
/// in a live provider tick.
final liveOptionChainProvider =
    Provider<AsyncValue<Map<String, dynamic>?>>((ref) {
  final chain = ref.watch(optionChainProvider);
  final liveQuotes = ref.watch(priceStreamProvider).asData?.value ??
      const <String, QuoteChange>{};
  final activeSymbol = ref.watch(foActiveSymbolProvider) ?? '';
  return chain.whenData((data) => data == null
      ? null
      : mergeLiveOptionChain(data, activeSymbol, liveQuotes));
});

Map<String, dynamic> mergeLiveOptionChain(
  Map<String, dynamic> snapshot,
  String activeSymbol,
  Map<String, QuoteChange> quotes,
) {
  final result = Map<String, dynamic>.from(snapshot);
  final spot = _findSpotQuote(activeSymbol, quotes);
  if (spot != null) {
    final spotPrice = spot.lastPrice;
    if (spotPrice != null && spotPrice.isFinite && spotPrice > 0) {
      result['underlyingLtp'] = spotPrice;
    }
    if (spot.change != null) result['underlyingChange'] = spot.change;
    if (spot.changePercent != null) {
      result['underlyingPChange'] = spot.changePercent;
    }
  }

  final rows = snapshot['strikes'];
  if (rows is! List) return result;
  result['strikes'] = rows.map((row) {
    if (row is! Map) return row;
    final updatedRow = Map<String, dynamic>.from(row);
    for (final side in const ['call', 'put']) {
      final contract = row[side];
      if (contract is! Map) continue;
      final updated = Map<String, dynamic>.from(contract);
      final instrumentKey =
          (contract['instrumentKey'] ?? contract['instrument_key'])
              ?.toString()
              .trim()
              .toUpperCase();
      final quote = instrumentKey == null ? null : quotes[instrumentKey];
      if (quote == null) continue;
      final ltp = quote.lastPrice;
      if (ltp != null && ltp.isFinite && ltp > 0) updated['ltp'] = ltp;
      if (quote.oi != null) updated['oi'] = quote.oi;
      if (quote.volume != null) updated['volume'] = quote.volume;
      if (quote.averagePrice != null) {
        updated['averagePrice'] = quote.averagePrice;
      }
      if (quote.previousClose != null) {
        updated['previousClose'] = quote.previousClose;
        updated['closePrice'] = quote.previousClose;
      }
      if (quote.change != null) updated['change'] = quote.change;
      if (quote.changePercent != null) {
        updated['changePercent'] = quote.changePercent;
      }
      if (quote.greeks != null) updated['greeks'] = quote.greeks;
      final depth = quote.marketDepth;
      if (depth != null) {
        final bids = depth['buy'] as List<dynamic>? ?? const [];
        final asks = depth['sell'] as List<dynamic>? ?? const [];
        if (bids.isNotEmpty && bids.first is Map) {
          updated['bidPrice'] = (bids.first as Map)['price'];
        }
        if (asks.isNotEmpty && asks.first is Map) {
          updated['askPrice'] = (asks.first as Map)['price'];
        }
      }
      updatedRow[side] = updated;
    }
    return updatedRow;
  }).toList(growable: false);
  return result;
}

QuoteChange? _findSpotQuote(
  String activeSymbol,
  Map<String, QuoteChange> quotes,
) {
  final symbol = activeSymbol.trim().toUpperCase();
  final aliases = switch (symbol) {
    'NIFTY' || 'NIFTY 50' => const ['NIFTY 50', 'NIFTY'],
    'BANKNIFTY' || 'NIFTY BANK' => const ['NIFTY BANK', 'BANKNIFTY'],
    'FINNIFTY' || 'NIFTY FIN SERVICES' => const [
        'NIFTY FIN SERVICES',
        'NIFTY FIN SERVICE',
        'FINNIFTY'
      ],
    _ => [symbol],
  };
  for (final alias in aliases) {
    final quote = quotes[alias];
    if (quote != null) return quote;
  }
  return null;
}

Future<Map<String, dynamic>?> _fetchAndCacheOptionChain(
    String symbol, String? expiryDate, String cacheKey) async {
  try {
    final sdkService = MarketDataSdkService();
    final result = await sdkService.marketDataApi
        .getOptionChain(symbol, expiryDate: expiryDate);
    if (result != null && result.isNotEmpty) {
      final cleanSym = symbol.toUpperCase().trim();
      _optionChainCache[cacheKey] = result;
      _optionChainCache['${cleanSym}_'] = result;
      final retExp = result['expiry']?.toString();
      if (retExp != null && retExp.isNotEmpty) {
        _optionChainCache['${cleanSym}_$retExp'] = result;
      }
    }
    return result ?? _optionChainCache[cacheKey];
  } catch (_) {
    return _optionChainCache[cacheKey];
  }
}
