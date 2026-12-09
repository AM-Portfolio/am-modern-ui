import 'package:am_common/core/portfolio/portfolio_data_refresh.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('tracks parsing, fan-out progress, and holdings-ready transition', () {
    final refresh = PortfolioDataRefresh.instance;
    var notifications = 0;
    void listener() => notifications++;
    refresh.addListener(listener);
    addTearDown(() => refresh.removeListener(listener));

    refresh.beginImport(message: 'Reading your statement…');
    expect(refresh.importActive, isTrue);
    expect(refresh.importStage, 'PARSING');

    refresh.updateImport(
      stage: 'SAVING_PORTFOLIOS',
      message: 'Saving portfolios: 2 of 4…',
      importId: 'job-1',
      completedPortfolios: 2,
      expectedPortfolios: 4,
    );
    expect(refresh.activeImportId, 'job-1');
    expect(refresh.completedPortfolios, 2);
    expect(refresh.expectedPortfolios, 4);

    refresh.finishImport(message: 'Your portfolios are ready.');
    expect(refresh.importActive, isFalse);
    expect(refresh.importStage, 'HOLDINGS_READY');
    expect(refresh.importMessage, 'Your portfolios are ready.');
    expect(notifications, 3);
  });
}
