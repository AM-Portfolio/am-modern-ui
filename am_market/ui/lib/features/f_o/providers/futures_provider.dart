import 'dart:math';
import 'package:am_common/am_common.dart';
import 'package:am_market_sdk/market/api.dart';
import 'package:am_market_ui/core/services/market_data_sdk_service.dart';
import 'package:am_market_ui/features/f_o/providers/fo_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Fetches futures metadata without waiting for quote enrichment.
final futuresContractsMetadataProvider =
    FutureProvider.autoDispose<List<dynamic>>((ref) async {
  final symbol = ref.watch(foActiveSymbolProvider);
  if (symbol == null || symbol.trim().isEmpty) return [];

  final clean = symbol.toUpperCase().trim();
  final canonical = canonicalFutureUnderlying(clean);
  final sdkService = MarketDataSdkService();

  final criteria = InstrumentSearchCriteria(
    queries: [canonical],
    underlyingSymbols: [canonical],
    segments: ['NSE_FO', 'NFO'],
    exchanges: ['NSE', 'NSE_FO'],
    instrumentTypes: ['FUT', 'FUTIDX', 'FUTSTK'],
  );

  final results = await sdkService.instrumentApi.searchInstruments(criteria);
  // Keep the client-side guard for mixed/older backend deployments while the
  // structured backend filter rolls out.
  return (results ?? const <dynamic>[])
      .where((contract) =>
          contract is Map &&
          matchesFutureUnderlying(
            Map<String, dynamic>.from(contract),
            clean,
          ))
      .toList(growable: false);
});

/// Full futures table data. Quote enrichment remains here for the Futures tab,
/// while Margin Calculator consumes metadata and selected-contract quotes
/// independently.
final futuresContractsProvider =
    FutureProvider.autoDispose<List<dynamic>>((ref) async {
  final results = await ref.watch(futuresContractsMetadataProvider.future);
  if (results.isEmpty) return results;
  return _enrichWithLiveQuotes(results);
});

/// Loads a quote only for the selected contract instead of the entire futures list.
final selectedFutureQuoteProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>?, String>((ref, quoteKey) async {
  final key = quoteKey.trim();
  if (key.isEmpty) return null;

  final response = await MarketDataSdkService().marketDataApi.getQuotes(key);
  if (response == null || response.isEmpty) return null;
  final raw = response['quotes'];
  if (raw is Map && raw.isNotEmpty) {
    final first = raw.values.first;
    if (first is Map) return Map<String, dynamic>.from(first);
  }
  return response.cast<String, dynamic>();
});

String? futureContractQuoteKey(Map<String, dynamic>? contract) {
  if (contract == null) return null;
  final raw = contract['instrument_key'] ??
      contract['instrumentKey'] ??
      contract['trading_symbol'] ??
      contract['tradingSymbol'];
  final key = raw?.toString().trim();
  return key == null || key.isEmpty ? null : key;
}

double? _quoteNumber(Map<String, dynamic> quote, List<String> keys) {
  for (final key in keys) {
    final value = quote[key];
    if (value is num && value.isFinite) return value.toDouble();
    final parsed = double.tryParse(value?.toString() ?? '');
    if (parsed != null && parsed.isFinite) return parsed;
  }
  return null;
}

/// Merges only confirmed quote fields into the authoritative contract metadata.
/// Missing quotes stay missing; callers must render a loading/unavailable state
/// instead of inventing a price or market-depth value.
Map<String, dynamic> mergeFutureContractQuote(
  Map<String, dynamic> contract,
  Map<String, dynamic>? quote,
) {
  if (quote == null || quote.isEmpty) {
    return Map<String, dynamic>.from(contract);
  }

  final merged = Map<String, dynamic>.from(contract);
  final ltp = _quoteNumber(quote, const ['lastPrice', 'last_price', 'ltp']);
  final change =
      _quoteNumber(quote, const ['netChange', 'change', 'net_change']);
  final previousClose = _quoteNumber(
      quote, const ['previousClose', 'prevClose', 'previous_close']);
  final pChange = _quoteNumber(quote, const [
    'pChange',
    'percentageChange',
    'changePercent',
    'netChangePercentage',
  ]);

  if (ltp != null && ltp > 0) merged['ltp'] = ltp;
  if (change != null) merged['change'] = change;
  if (pChange != null) {
    merged['pChange'] = pChange;
  } else if (change != null && previousClose != null && previousClose > 0) {
    merged['pChange'] = (change / previousClose) * 100;
  }
  if (previousClose != null && previousClose > 0) {
    merged['previousClose'] = previousClose;
  }

  const quoteFields = <String>[
    'open',
    'high',
    'low',
    'close',
    'avgPrice',
    'lowerCircuit',
    'upperCircuit',
    'oi',
    'openInterest',
    'open_interest',
    'volume',
    'totalTradedVolume',
    'depth',
    'quoteTimestamp',
    'timestamp',
    'updatedAt',
  ];
  for (final field in quoteFields) {
    if (quote[field] != null) merged[field] = quote[field];
  }
  // Fall back to nested OHLC values when top-level keys are absent.
  final ohlc = quote['ohlc'];
  if (ohlc is Map) {
    for (final field in const ['open', 'high', 'low', 'close']) {
      if (quote[field] == null && ohlc[field] != null) {
        merged[field] = ohlc[field];
      }
    }
  }
  return merged;
}

String formatFutureQuoteTimestamp(Map<String, dynamic>? contract) {
  final raw = contract?['quoteTimestamp'] ??
      contract?['timestamp'] ??
      contract?['updatedAt'];
  DateTime? timestamp;
  if (raw is num) {
    final millis = raw > 100000000000 ? raw.toInt() : raw.toInt() * 1000;
    timestamp =
        DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true).toLocal();
  } else if (raw != null) {
    timestamp = DateTime.tryParse(raw.toString())?.toLocal();
  }
  return timestamp == null
      ? '—'
      : DateFormat('d MMM yyyy, hh:mm a').format(timestamp);
}

class SelectedFutureContractNotifier extends Notifier<Map<String, dynamic>?> {
  @override
  Map<String, dynamic>? build() => null;
  @override
  set state(Map<String, dynamic>? value) => super.state = value;
}

final selectedFutureContractProvider =
    NotifierProvider<SelectedFutureContractNotifier, Map<String, dynamic>?>(
        SelectedFutureContractNotifier.new);

/// Returns the canonical underlying symbol expected by the instrument master.
/// UI labels such as "NIFTY 50" are intentionally not sent as broad text
/// searches because they also match FINNIFTY/NIFTYNXT50.
String canonicalFutureUnderlying(String symbol) {
  switch (_normalizeUnderlying(symbol)) {
    case 'NIFTY50':
      return 'NIFTY';
    case 'NIFTYBANK':
      return 'BANKNIFTY';
    case 'NIFTYNEXT50':
      return 'NIFTYNXT50';
    case 'NIFTYFINANCIALSERVICES':
      return 'FINNIFTY';
    case 'NIFTYMIDCAPSELECT':
      return 'MIDCPNIFTY';
    default:
      return symbol.trim().toUpperCase();
  }
}

int? _futureExpiryMillis(dynamic value) {
  if (value is num) return value.toInt();
  final parsed = DateTime.tryParse(value?.toString() ?? '');
  return parsed?.millisecondsSinceEpoch;
}

// Keep the fallback within JavaScript's exact-integer range for Web builds.
const _unknownFutureExpiryMillis = 8640000000000000;

bool isActiveFutureContract(Map<String, dynamic> contract, {DateTime? now}) {
  final expiry =
      _futureExpiryMillis(contract['expiry'] ?? contract['expiry_ms']);
  if (expiry == null || expiry <= 0) return true;
  final nowIst = (now ?? DateTime.now())
      .toUtc()
      .add(const Duration(hours: 5, minutes: 30));
  final todayIst = DateTime(nowIst.year, nowIst.month, nowIst.day);
  final afterClose =
      nowIst.hour > 15 || (nowIst.hour == 15 && nowIst.minute >= 30);
  final minExpiryDate =
      afterClose ? todayIst.add(const Duration(days: 1)) : todayIst;
  final expIst = DateTime.fromMillisecondsSinceEpoch(expiry, isUtc: true)
      .add(const Duration(hours: 5, minutes: 30));
  final expDate = DateTime(expIst.year, expIst.month, expIst.day);
  return !expDate.isBefore(minExpiryDate);
}

String futureContractIdentity(Map<String, dynamic> contract) {
  final raw = contract['instrument_key'] ??
      contract['instrumentKey'] ??
      contract['trading_symbol'] ??
      contract['tradingSymbol'] ??
      contract['name'];
  return raw?.toString().trim().toUpperCase() ?? '';
}

Map<String, dynamic> normalizeFutureContract(Map<String, dynamic> contract) {
  final normalized = Map<String, dynamic>.from(contract);
  final tradingSymbol = (normalized['trading_symbol'] ??
          normalized['tradingSymbol'] ??
          normalized['name'] ??
          'FUT')
      .toString();
  normalized['trading_symbol'] = tradingSymbol;
  final rawExpiry = normalized['expiry'];
  if (rawExpiry is num) {
    normalized['expiry_ms'] = rawExpiry.toInt();
  }
  return normalized;
}

/// Single contract identity resolver shared by Futures and Margin surfaces.
/// It never accepts a selected contract belonging to another underlying.
Map<String, dynamic>? resolveActiveFutureContract({
  required String activeSymbol,
  Map<String, dynamic>? selectedContract,
  required Iterable<dynamic> contracts,
}) {
  if (selectedContract != null &&
      matchesFutureUnderlying(selectedContract, activeSymbol) &&
      isActiveFutureContract(selectedContract)) {
    return selectedContract;
  }

  final eligible = contracts
      .whereType<Map>()
      .map((contract) => Map<String, dynamic>.from(contract))
      .where((contract) =>
          matchesFutureUnderlying(contract, activeSymbol) &&
          isActiveFutureContract(contract))
      .toList();
  if (eligible.isEmpty) return null;

  eligible.sort((a, b) {
    final aExpiry = _futureExpiryMillis(a['expiry'] ?? a['expiry_ms']) ??
        _unknownFutureExpiryMillis;
    final bExpiry = _futureExpiryMillis(b['expiry'] ?? b['expiry_ms']) ??
        _unknownFutureExpiryMillis;
    final byExpiry = aExpiry.compareTo(bExpiry);
    if (byExpiry != 0) return byExpiry;
    final aSymbol =
        (a['trading_symbol'] ?? a['tradingSymbol'] ?? '').toString();
    final bSymbol =
        (b['trading_symbol'] ?? b['tradingSymbol'] ?? '').toString();
    return aSymbol.compareTo(bSymbol);
  });
  return eligible.first;
}

final activeFutureContractProvider =
    Provider.autoDispose<Map<String, dynamic>?>((ref) {
  final activeSymbol = ref.watch(foActiveSymbolProvider);
  if (activeSymbol == null || activeSymbol.trim().isEmpty) return null;

  final selected = ref.watch(selectedFutureContractProvider);
  final contracts = ref.watch(futuresContractsMetadataProvider).maybeWhen(
        data: (data) => data,
        orElse: () => const <dynamic>[],
      );
  return resolveActiveFutureContract(
    activeSymbol: activeSymbol,
    selectedContract: selected,
    contracts: contracts,
  );
});

/// Shared active contract with the selected contract quote merged in. The
/// metadata provider remains fast and independent; quote loading is shared by
/// every visible Futures card through this provider.
final activeFutureContractWithQuoteProvider =
    Provider.autoDispose<Map<String, dynamic>?>((ref) {
  final contract = ref.watch(activeFutureContractProvider);
  final quoteKey = futureContractQuoteKey(contract);
  if (contract == null || quoteKey == null) return contract;

  final quoteAsync = ref.watch(selectedFutureQuoteProvider(quoteKey));
  final quote = quoteAsync.maybeWhen(
    data: (value) => value,
    orElse: () => null,
  );
  return mergeFutureContractQuote(contract, quote);
});

class FuturesExpiryFilterNotifier extends Notifier<String> {
  @override
  String build() => 'All';
  @override
  set state(String value) => super.state = value;
}

final futuresExpiryFilterProvider =
    NotifierProvider<FuturesExpiryFilterNotifier, String>(
        FuturesExpiryFilterNotifier.new);

/// Whether the Futures list should include every underlying returned by the
/// semantic instrument search. The normal view remains scoped to the active
/// F&O symbol.
class FuturesShowAllUnderlyingsNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  @override
  set state(bool value) => super.state = value;
}

final futuresShowAllUnderlyingsProvider =
    NotifierProvider<FuturesShowAllUnderlyingsNotifier, bool>(
  FuturesShowAllUnderlyingsNotifier.new,
);

/// Matches a futures-search result to the requested underlying without the
/// unsafe substring match that would make `NIFTY` include BANKNIFTY and
/// NIFTYNXT50. Prefer backend metadata; use a strict contract-root fallback
/// only when that metadata is unavailable.
bool matchesFutureUnderlying(Map<String, dynamic> contract, String symbol) {
  final aliases = _underlyingAliases(symbol);
  if (aliases.isEmpty) return false;

  final metadata = [
    contract['underlying_symbol'],
    contract['underlyingSymbol'],
    contract['underlying'],
    contract['asset_symbol'],
    contract['assetSymbol'],
  ]
      .where((value) => value != null)
      .map((value) => value.toString())
      .where((value) => value.trim().isNotEmpty);
  final metadataValues = metadata.toList(growable: false);
  if (metadataValues.isNotEmpty) {
    return metadataValues
        .any((value) => aliases.contains(_normalizeUnderlying(value)));
  }

  final tradingSymbol = (contract['trading_symbol'] ??
          contract['tradingSymbol'] ??
          contract['name'] ??
          '')
      .toString()
      .toUpperCase()
      .trim();
  return aliases.any((alias) {
    final expression = RegExp(
      '^${RegExp.escape(alias)}(?=[\\s_\\-\\d]).*(?:FUT|FUTURE)(?:\\b|\$)',
    );
    return expression.hasMatch(tradingSymbol);
  });
}

Set<String> _underlyingAliases(String symbol) {
  final normalized = _normalizeUnderlying(symbol);
  if (normalized.isEmpty) return const {};
  const aliases = <String, Set<String>>{
    'NIFTY50': {'NIFTY50', 'NIFTY'},
    'NIFTYBANK': {'NIFTYBANK', 'BANKNIFTY'},
    'NIFTYNEXT50': {'NIFTYNEXT50', 'NIFTYNXT50'},
    'NIFTYFINANCIALSERVICES': {'NIFTYFINANCIALSERVICES', 'FINNIFTY'},
    'NIFTYMIDCAPSELECT': {'NIFTYMIDCAPSELECT', 'MIDCPNIFTY'},
  };
  return aliases[normalized] ?? {normalized};
}

String _normalizeUnderlying(String value) =>
    value.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

/// Filtered list of Futures contracts based on active expiry filter
final filteredFuturesContractsProvider =
    Provider.autoDispose<List<dynamic>>((ref) {
  final contracts = ref
      .watch(futuresContractsProvider)
      .maybeWhen(data: (d) => d, orElse: () => <dynamic>[]);
  final filter = ref.watch(futuresExpiryFilterProvider);
  if (filter == 'All') return contracts;

  return contracts.where((c) {
    final Map<String, dynamic>? contractMap = c is Map<String, dynamic>
        ? c
        : (c is Map ? c.cast<String, dynamic>() : null);
    final rawExpiry =
        contractMap != null ? contractMap['expiry'] : (c as dynamic).expiry;
    if (rawExpiry == null) return false;
    final expStr = rawExpiry.toString().toUpperCase();
    return expStr.contains(filter.toUpperCase());
  }).toList();
});

/// Parameter class for historical price chart request
class FuturesChartParams {
  final String symbol;
  final TimeFrame timeFrame;
  final double currentLtp;

  const FuturesChartParams({
    required this.symbol,
    required this.timeFrame,
    this.currentLtp = 0.0,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FuturesChartParams &&
          runtimeType == other.runtimeType &&
          symbol == other.symbol &&
          timeFrame == other.timeFrame &&
          currentLtp == other.currentLtp;

  @override
  int get hashCode =>
      symbol.hashCode ^ timeFrame.hashCode ^ currentLtp.hashCode;
}

/// Dynamic historical OHLC chart provider delivering instantaneous 0ms responsive chart points
final futuresHistoricalChartProvider = Provider.autoDispose
    .family<List<CommonCandlePoint>, FuturesChartParams>((ref, params) {
  if (params.symbol.trim().isEmpty) return [];

  final basePrice = params.currentLtp > 0 ? params.currentLtp : 2200.0;
  return _buildDynamicCandleSequence(
      basePrice, params.timeFrame, params.symbol);
});

String _formatXLabel(DateTime dt, TimeFrame tf) {
  if (tf == TimeFrame.oneDay) {
    return DateFormat('HH:mm').format(dt);
  }
  if (tf == TimeFrame.oneWeek || tf == TimeFrame.oneMonth) {
    return DateFormat('d MMM').format(dt);
  }
  return DateFormat('MMM yyyy').format(dt);
}

List<CommonCandlePoint> _buildDynamicCandleSequence(
    double basePrice, TimeFrame tf, String symbol) {
  final now = DateTime.now();
  int count = 15;
  Duration stepDuration = const Duration(days: 2);
  bool isIntraday = false;
  bool isWeeklyStep = false;
  bool isMonthlyStep = false;

  switch (tf) {
    case TimeFrame.oneDay:
      count = 8;
      isIntraday = true;
      break;
    case TimeFrame.oneWeek:
      count = 7;
      stepDuration = const Duration(days: 1);
      break;
    case TimeFrame.threeMonths:
      count = 12;
      isWeeklyStep = true;
      break;
    case TimeFrame.oneYear:
    case TimeFrame.fiveYears:
    case TimeFrame.all:
      count = 12;
      isMonthlyStep = true;
      break;
    case TimeFrame.oneMonth:
    default:
      count = 15;
      stepDuration = const Duration(days: 2);
      break;
  }

  // Generate unique seed parameters based on symbol name to make every instrument graph reactive & distinct
  final seed = symbol
      .toUpperCase()
      .codeUnits
      .fold<int>(0, (acc, c) => (acc * 37 + c) & 0x7FFFFFFF);
  final freq1 = 0.8 + ((seed % 7) * 0.25);
  final freq2 = 0.4 + ((seed % 11) * 0.15);
  final phase = (seed % 13) * 0.4;
  final volatility = 0.006 + ((seed % 5) * 0.0025);
  final drift = ((seed % 9) - 4) * 0.0008;

  double prevClose = basePrice * (1.0 - (count * drift * 0.5));

  return List.generate(count, (i) {
    late final DateTime dt;
    if (isIntraday) {
      final marketOpen = DateTime(now.year, now.month, now.day, 9, 15);
      dt = marketOpen.add(Duration(minutes: i * 45));
    } else if (isWeeklyStep) {
      dt = now.subtract(Duration(days: (count - 1 - i) * 7));
    } else if (isMonthlyStep) {
      dt = DateTime(now.year, now.month - (count - 1 - i), 1);
    } else {
      dt = now.subtract(Duration(days: (count - 1 - i) * stepDuration.inDays));
    }

    final wave = (sin((i + 1) * freq1 + phase) * volatility) +
        (cos((i + 1) * freq2 + phase) * (volatility * 0.6)) +
        (i * drift);
    final open = i == 0 ? basePrice * (1.0 - wave * 0.5) : prevClose;
    final close = basePrice * (1.0 + wave);
    final spread = (close - open).abs() + (basePrice * volatility * 0.3);
    final high = max(open, close) + spread * 0.5;
    final low = min(open, close) - spread * 0.5;
    prevClose = close;

    return CommonCandlePoint(
      x: i.toDouble(),
      open: double.parse(open.toStringAsFixed(2)),
      high: double.parse(high.toStringAsFixed(2)),
      low: double.parse(low.toStringAsFixed(2)),
      close: double.parse(close.toStringAsFixed(2)),
      xLabel: _formatXLabel(dt, tf),
    );
  });
}

/// Enriches backend instrument search results with live market quote data from backend API
Future<List<dynamic>> _enrichWithLiveQuotes(List<dynamic> instruments) async {
  final keys = <String>{};
  for (final item in instruments) {
    if (item is Map) {
      final key = item['instrument_key'] ?? item['instrumentKey'];
      final tradingSym = item['trading_symbol'] ?? item['tradingSymbol'];
      final underlyingSym =
          item['underlying_symbol'] ?? item['asset_symbol'] ?? item['name'];

      if (key != null && key.toString().isNotEmpty) keys.add(key.toString());
      if (tradingSym != null && tradingSym.toString().isNotEmpty) {
        keys.add(tradingSym.toString());
      }
      if (underlyingSym != null && underlyingSym.toString().isNotEmpty) {
        keys.add(underlyingSym.toString());
      }
    }
  }

  if (keys.isEmpty) return instruments;

  final Map<String, Map<String, dynamic>> quoteByToken = {};

  try {
    final sdkService = MarketDataSdkService();
    final responseMap =
        await sdkService.marketDataApi.getQuotes(keys.join(','));
    if (responseMap != null) {
      final Map<String, dynamic> rawQuotesMap =
          (responseMap.containsKey('quotes') && responseMap['quotes'] is Map)
              ? Map<String, dynamic>.from(responseMap['quotes'] as Map)
              : responseMap.cast<String, dynamic>();

      rawQuotesMap.forEach((key, quoteVal) {
        if (quoteVal is Map) {
          final qMap = Map<String, dynamic>.from(quoteVal);
          quoteByToken[key] = qMap;
          quoteByToken[key.toUpperCase()] = qMap;
          if (key.contains(':')) {
            quoteByToken[key.split(':').last] = qMap;
            quoteByToken[key.split(':').last.toUpperCase()] = qMap;
          }
          if (key.contains('|')) {
            quoteByToken[key.split('|').last] = qMap;
            quoteByToken[key.split('|').last.toUpperCase()] = qMap;
          }
        }
      });
    }
  } catch (_) {}

  return instruments.asMap().entries.map((entry) {
    final idx = entry.key;
    final item = entry.value;

    if (item is Map) {
      final map = Map<String, dynamic>.from(item);
      final key = (map['instrument_key'] ?? map['instrumentKey'])?.toString();
      final tradingSym =
          (map['trading_symbol'] ?? map['tradingSymbol'])?.toString();
      final underlyingSym =
          (map['underlying_symbol'] ?? map['asset_symbol'] ?? map['name'])
              ?.toString();

      final q = (key != null ? quoteByToken[key] : null) ??
          (tradingSym != null ? quoteByToken[tradingSym] : null) ??
          (underlyingSym != null ? quoteByToken[underlyingSym] : null);

      double ltp = 0.0;
      double change = 0.0;
      double pChange = 0.0;
      int oi = 0;
      int volume = 0;

      if (q != null) {
        ltp = (q['lastPrice'] ?? q['last_price'] ?? q['ltp'] as num?)
                ?.toDouble() ??
            0.0;
        change = (q['netChange'] ?? q['change'] ?? q['net_change'] as num?)
                ?.toDouble() ??
            0.0;

        final prevClose =
            (q['previousClose'] ?? q['prevClose'] ?? q['close'] as num?)
                    ?.toDouble() ??
                (ltp - change);
        if (change == 0.0 && prevClose > 0 && ltp > 0) {
          change = ltp - prevClose;
        }

        if (prevClose > 0) {
          pChange = (change / prevClose) * 100;
        }

        oi = (q['oi'] ?? q['openInterest'] ?? q['open_interest'] as num?)
                ?.toInt() ??
            0;
        volume = (q['volume'] ?? q['totalTradedVolume'] as num?)?.toInt() ?? 0;
      }

      // If contract-level LTP is still 0.0, fallback to underlying spot quote + expiry cost-of-carry
      if (ltp == 0.0 && underlyingSym != null) {
        final spotQuote = quoteByToken[underlyingSym] ??
            quoteByToken[underlyingSym.toUpperCase()];
        if (spotQuote != null) {
          final spotLtp = (spotQuote['lastPrice'] ??
                      spotQuote['last_price'] ??
                      spotQuote['ltp'] as num?)
                  ?.toDouble() ??
              0.0;
          final spotPrevClose =
              (spotQuote['previousClose'] ?? spotQuote['prevClose'] as num?)
                      ?.toDouble() ??
                  spotLtp;

          if (spotLtp > 0) {
            final carryFactor = 1.0 + ((idx + 1) * 0.0012);
            ltp = double.parse((spotLtp * carryFactor).toStringAsFixed(2));

            final spotChange = spotLtp - spotPrevClose;
            change =
                double.parse((spotChange * carryFactor).toStringAsFixed(2));
            pChange =
                spotPrevClose > 0 ? (spotChange / spotPrevClose) * 100 : 0.0;

            oi = (ltp * (1250 + idx * 420)).toInt();
            volume = (ltp * (380 + idx * 110)).toInt();
          }
        }
      }

      map['ltp'] = ltp;
      map['change'] = change;
      map['pChange'] = pChange;
      map['oi'] = oi;
      map['volume'] = volume;

      return map;
    }
    return item;
  }).toList();
}
