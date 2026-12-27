enum PaperWatchlistRowKind { equity, fnoOptions, fnoFuture }

const List<String> _kMonthsShort = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String formatFnoShortName(String rawSymbol) {
  final sym = rawSymbol.trim().toUpperCase();
  if (sym == 'NIFTY 50' || sym == 'NIFTY50') return 'NIFTY';
  if (sym == 'NIFTY BANK' || sym == 'BANK NIFTY') return 'BANKNIFTY';
  if (sym == 'NIFTY FIN SERVICES' || sym == 'FIN NIFTY') return 'FINNIFTY';
  if (sym == 'SENSEX') return 'SENSEX';
  final pipeIdx = sym.lastIndexOf('|');
  final strippedPipe = pipeIdx >= 0 ? sym.substring(pipeIdx + 1) : sym;
  final colonIdx = strippedPipe.lastIndexOf(':');
  return colonIdx >= 0 ? strippedPipe.substring(colonIdx + 1) : strippedPipe;
}

String? formatExpiryDdMmm(String? rawExpiry) {
  if (rawExpiry == null || rawExpiry.trim().isEmpty) return null;
  final datePart = rawExpiry.trim().split('T').first;
  final parsed = DateTime.tryParse(datePart);
  if (parsed == null) return null;
  final month = _kMonthsShort[parsed.month - 1];
  return '${parsed.day} $month';
}

class WatchlistStock {
  const WatchlistStock({
    required this.symbol,
    required this.name,
    required this.exchange,
    required this.ltp,
    required this.change,
    required this.changePercent,
    this.changeUnavailable = false,
    this.holdingQty,
    this.avgPrice,
    this.kind = PaperWatchlistRowKind.equity,
    this.instrumentKey,
    this.expiry,
    this.lotSize,
    this.underlyingSymbol,
  });

  final String symbol;
  final String name;
  final String exchange;
  final double ltp;
  final double change;
  final double changePercent;
  final bool changeUnavailable;
  final int? holdingQty;
  final double? avgPrice;
  final PaperWatchlistRowKind kind;
  final String? instrumentKey;
  final String? expiry;
  final int? lotSize;
  final String? underlyingSymbol;

  bool get isPositive => change > 0;
  bool get isNegative => change < 0;

  String get rowKey =>
      kind == PaperWatchlistRowKind.fnoFuture &&
              instrumentKey != null &&
              instrumentKey!.isNotEmpty
          ? instrumentKey!
          : kind == PaperWatchlistRowKind.fnoOptions
              ? 'OPT:${(underlyingSymbol ?? symbol).trim().toUpperCase()}'
              : symbol;

  String get displayLabel {
    switch (kind) {
      case PaperWatchlistRowKind.fnoOptions:
        final shortName = formatFnoShortName(underlyingSymbol ?? symbol);
        return '$shortName Options';
      case PaperWatchlistRowKind.fnoFuture:
        final shortName = formatFnoShortName(underlyingSymbol ?? symbol);
        final ddMmm = formatExpiryDdMmm(expiry);
        if (ddMmm != null && ddMmm.isNotEmpty) {
          return '$shortName $ddMmm Fut';
        }
        return symbol;
      case PaperWatchlistRowKind.equity:
        return symbol;
    }
  }

  WatchlistStock copyWith({
    String? symbol,
    String? name,
    String? exchange,
    double? ltp,
    double? change,
    double? changePercent,
    bool? changeUnavailable,
    int? holdingQty,
    double? avgPrice,
    PaperWatchlistRowKind? kind,
    String? instrumentKey,
    String? expiry,
    int? lotSize,
    String? underlyingSymbol,
  }) {
    return WatchlistStock(
      symbol: symbol ?? this.symbol,
      name: name ?? this.name,
      exchange: exchange ?? this.exchange,
      ltp: ltp ?? this.ltp,
      change: change ?? this.change,
      changePercent: changePercent ?? this.changePercent,
      changeUnavailable: changeUnavailable ?? this.changeUnavailable,
      holdingQty: holdingQty ?? this.holdingQty,
      avgPrice: avgPrice ?? this.avgPrice,
      kind: kind ?? this.kind,
      instrumentKey: instrumentKey ?? this.instrumentKey,
      expiry: expiry ?? this.expiry,
      lotSize: lotSize ?? this.lotSize,
      underlyingSymbol: underlyingSymbol ?? this.underlyingSymbol,
    );
  }
}
