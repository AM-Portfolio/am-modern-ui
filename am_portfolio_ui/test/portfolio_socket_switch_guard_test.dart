import 'package:am_portfolio_ui/features/portfolio/internal/data/dtos/portfolio_socket_update_dto.dart';
import 'package:am_portfolio_ui/features/portfolio/presentation/cubit/portfolio_socket_switch_guard.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const manjeet = 'manjeet-zerodha-id';
  const priyanshu = 'priyanshu-zerodha-id';

  test('rejects null portfolioId ticks that used to overwrite Total Balance', () {
    expect(
      acceptsPortfolioSocketUpdate(
        incomingPortfolioId: null,
        activePortfolioId: manjeet,
        subscribedPortfolioId: manjeet,
        loadedPortfolioId: manjeet,
      ),
      isFalse,
    );
  });

  test('rejects prior-book tick after dropdown switch', () {
    expect(
      acceptsPortfolioSocketUpdate(
        incomingPortfolioId: priyanshu,
        activePortfolioId: manjeet,
        subscribedPortfolioId: manjeet,
        loadedPortfolioId: manjeet,
      ),
      isFalse,
    );
  });

  test('rejects ticks while another book is loading', () {
    expect(
      acceptsPortfolioSocketUpdate(
        incomingPortfolioId: priyanshu,
        activePortfolioId: priyanshu,
        loadingPortfolioId: manjeet,
        subscribedPortfolioId: manjeet,
        loadedPortfolioId: priyanshu,
      ),
      isFalse,
    );
  });

  test('accepts matching live tick for the selected book', () {
    expect(
      acceptsPortfolioSocketUpdate(
        incomingPortfolioId: manjeet,
        activePortfolioId: manjeet,
        subscribedPortfolioId: manjeet,
        loadedPortfolioId: manjeet,
      ),
      isTrue,
    );
  });

  test('socket DTO keeps explicit portfolioId from payload', () {
    final dto = PortfolioSocketUpdateDto.fromJson({
      'portfolioId': manjeet,
      'currentValue': 13068913.69,
      'investmentValue': 10000000,
      'totalGainLoss': 3068913.69,
      'totalGainLossPercentage': 30.68,
      'todayGainLoss': 0,
      'todayGainLossPercentage': 0,
      'equities': [],
    });
    expect(dto.portfolioId, manjeet);
    expect(dto.currentValue, closeTo(13068913.69, 0.01));
  });
}
