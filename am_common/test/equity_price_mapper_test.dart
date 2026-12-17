import 'package:flutter_test/flutter_test.dart';
import 'package:am_common/core/models/equity_price_mapper.dart';

void main() {
  test('stockTopicDestination builds gateway topic path', () {
    expect(stockTopicDestination('NIFTY 50'), '/topic/stock/NIFTY 50');
  });

  test('quoteChangeFromEquityPriceJson does not use today OHLC close as a baseline', () {
    final quote = quoteChangeFromEquityPriceJson({
      'symbol': 'RELIANCE',
      'lastPrice': 2450.5,
      'ohlcv': {
        'open': 2440.0,
        'high': 2460.0,
        'low': 2435.0,
        'close': 2445.0,
      },
    });

    expect(quote.lastPrice, 2450.5);
    expect(quote.open, 2440.0);
    expect(quote.high, 2460.0);
    expect(quote.low, 2435.0);
    expect(quote.close, 2445.0);
    expect(quote.previousClose, isNull);
    expect(quote.change, isNull);
    expect(quote.changePercent, isNull);
  });

  test('quoteChangeFromEquityPriceJson keeps change pending without previous close', () {
    final quote = quoteChangeFromEquityPriceJson({
      'symbol': 'ITC',
      'lastPrice': 289.28,
      'ohlcv': {
        'open': 289.8,
        'high': 290.6,
        'low': 289.28,
        'close': 289.85,
      },
      'exchange': 'MOCK',
    });

    expect(quote.change, isNull);
    expect(quote.changePercent, isNull);
    expect(quote.previousClose, isNull);
  });

  test('quoteChangeFromEquityPriceJson uses explicit change fields when present', () {
    final quote = quoteChangeFromEquityPriceJson({
      'lastPrice': 100.0,
      'previousClose': 98.0,
      'change': 2.0,
      'changePercent': 2.04,
      'ohlcv': {'close': 98.0},
    });

    expect(quote.change, 2.0);
    expect(quote.changePercent, 2.04);
  });

  test('quoteChangeFromEquityPriceJson derives NIFTY 500 change from verified close', () {
    final quote = quoteChangeFromEquityPriceJson({
      'symbol': 'NIFTY 500',
      'lastPrice': 23852.55,
      'previousClose': 24000.0,
      'ohlcv': {'close': 23852.55},
    });

    expect(quote.previousClose, 24000.0);
    expect(quote.change, -147.45);
    expect(quote.changePercent, closeTo(-0.61, 0.01));
  });

  test('quoteChangeFromEquityPriceJson maps optional derivative fields', () {
    final quote = quoteChangeFromEquityPriceJson({
      'instrumentKey': 'NSE_FO|12345',
      'segment': 'NSE_FO',
      'expiry': '2026-12-31',
      'strike': 26000,
      'optionType': 'CE',
      'lastPrice': 125.5,
      'oi': 4200,
      'vtt': 900,
      'atp': 124.8,
      'tbq': 1000,
      'tsq': 1200,
      'marketDepth': {'buy': <dynamic>[], 'sell': <dynamic>[]},
      'greeks': {'delta': 0.42},
      'quoteTimestamp': '2026-12-18T10:00:00Z',
      'live': true,
      'source': 'UPSTOX',
    });

    expect(quote.instrumentKey, 'NSE_FO|12345');
    expect(quote.segment, 'NSE_FO');
    expect(quote.expiry, '2026-12-31');
    expect(quote.strike, 26000);
    expect(quote.optionType, 'CE');
    expect(quote.oi, 4200);
    expect(quote.volume, 900);
    expect(quote.averagePrice, 124.8);
    expect(quote.marketDepth, isNotNull);
    expect(quote.greeks?['delta'], 0.42);
    expect(quote.live, isTrue);
  });
}
