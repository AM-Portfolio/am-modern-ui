import 'package:am_common/am_common.dart';
import 'package:am_market_ui/features/f_o/providers/option_chain_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('mergeLiveOptionChain', () {
    test('merges previousClose, closePrice, change, and changePercent from live tick', () {
      final snapshot = <String, dynamic>{
        'underlyingLtp': 25700.0,
        'underlyingChange': 10.0,
        'underlyingPChange': 0.04,
        'strikes': [
          {
            'strikePrice': 25700.0,
            'call': {
              'instrumentKey': 'NSE_FO|12345',
              'ltp': 100.0,
              'closePrice': 90.0,
              'previousClose': 90.0,
              'change': 10.0,
              'changePercent': 11.11,
            },
            'put': {
              'instrumentKey': 'NSE_FO|12346',
              'ltp': 80.0,
            },
          },
        ],
      };

      final quotes = <String, QuoteChange>{
        'NIFTY 50': QuoteChange(
          lastPrice: 25728.55,
          change: 38.55,
          changePercent: 0.15,
        ),
        'NSE_FO|12345': QuoteChange(
          lastPrice: 108.0,
          previousClose: 90.0,
          change: 18.0,
          changePercent: 20.0,
        ),
        'NSE_FO|12346': QuoteChange(
          lastPrice: 75.0,
          previousClose: 85.0,
          change: -10.0,
          changePercent: -11.76,
        ),
      };

      final merged = mergeLiveOptionChain(snapshot, 'NIFTY', quotes);

      expect(merged['underlyingLtp'], 25728.55);
      expect(merged['underlyingChange'], 38.55);
      expect(merged['underlyingPChange'], 0.15);

      final row = (merged['strikes'] as List).first as Map<String, dynamic>;
      final call = row['call'] as Map<String, dynamic>;
      final put = row['put'] as Map<String, dynamic>;

      expect(call['ltp'], 108.0);
      expect(call['previousClose'], 90.0);
      expect(call['closePrice'], 90.0);
      expect(call['change'], 18.0);
      expect(call['changePercent'], 20.0);

      expect(put['ltp'], 75.0);
      expect(put['previousClose'], 85.0);
      expect(put['closePrice'], 85.0);
      expect(put['change'], -10.0);
      expect(put['changePercent'], -11.76);
    });

    test('does not overwrite non-null REST values with null live fields', () {
      final snapshot = <String, dynamic>{
        'underlyingLtp': 25700.0,
        'strikes': [
          {
            'strikePrice': 25700.0,
            'call': {
              'instrumentKey': 'NSE_FO|12345',
              'ltp': 100.0,
              'closePrice': 95.0,
              'previousClose': 95.0,
              'change': 5.0,
              'changePercent': 5.26,
            },
          },
        ],
      };

      final quotes = <String, QuoteChange>{
        'NSE_FO|12345': QuoteChange(
          lastPrice: 102.0,
        ),
      };

      final merged = mergeLiveOptionChain(snapshot, 'NIFTY', quotes);
      final row = (merged['strikes'] as List).first as Map<String, dynamic>;
      final call = row['call'] as Map<String, dynamic>;

      expect(call['ltp'], 102.0);
      expect(call['closePrice'], 95.0);
      expect(call['previousClose'], 95.0);
      expect(call['change'], 5.0);
      expect(call['changePercent'], 5.26);
    });
  });
}
