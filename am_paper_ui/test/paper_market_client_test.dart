import 'package:am_paper_ui/data/paper_market_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('paper quote POST uses the 1D depth-capable contract', () {
    final uri = PaperMarketClient.quotesUriFor(
      baseUrl: 'https://am-dev.asrax.in/market',
    );

    expect(uri.path, '/market/v1/market-data/quotes');
    expect(uri.queryParameters, isEmpty);
    expect(
      PaperMarketClient.quotesRequestBodyFor(
        symbol: 'NSE_EQ:TCS',
        exchange: 'NSE_EQ',
      ),
      {
        'symbols': ['NSE_EQ:TCS'],
        'exchange': 'NSE',
        'timeFrame': '1D',
        'forceRefresh': false,
      },
    );
  });
}
