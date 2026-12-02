import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  List<AmRankedMarketItem> sampleItems() => const [
        AmRankedMarketItem(
          id: 'NIFTY 100',
          label: 'NIFTY 100',
          lastPrice: 26804.0,
          valueChange: 587.20,
          percentageChange: 2.24,
        ),
        AmRankedMarketItem(
          id: 'NIFTY PHARMA',
          label: 'NIFTY PHARMACEUTICALS',
          lastPrice: 29595.55,
          valueChange: -118.35,
          percentageChange: -0.40,
        ),
        AmRankedMarketItem(
          id: 'NIFTY AUTO',
          label: 'NIFTY AUTO',
          lastPrice: 28086.65,
          valueChange: -654.35,
          percentageChange: -2.28,
        ),
        AmRankedMarketItem(
          id: 'GLOBAL TEST',
          label: 'GLOBAL TEST INDEX',
          lastPrice: 0,
          valueChange: 0,
          percentageChange: 0,
          hasMovement: false,
        ),
      ];

  testWidgets('renders mobile compact width (360px) cleanly without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    AmRankedMarketItem? tapped;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 640),
            disableAnimations: true,
          ),
          child: Scaffold(
            body: SizedBox(
              width: 360,
              height: 520,
              child: AmRankedMarketOverview(
                items: sampleItems(),
                selectedId: 'NIFTY 100',
                listPadding: const EdgeInsets.only(bottom: 72),
                onItemSelected: (item) => tapped = item,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('NIFTY 100'), findsOneWidget);
    expect(find.text('NIFTY PHARMACEUTICALS'), findsOneWidget);
    expect(find.text('26,804.00'), findsOneWidget);
    expect(find.text('(+587.20)'), findsOneWidget);
    expect(find.text('+2.24%'), findsOneWidget);
    expect(find.text('(-654.35)'), findsOneWidget);
    expect(find.text('—'), findsAtLeastNWidgets(2));

    await tester.tap(find.text('NIFTY AUTO'));
    await tester.pump();
    expect(tapped?.id, 'NIFTY AUTO');
  });

  testWidgets('renders desktop drawer width (560px) cleanly without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(1280, 800),
            disableAnimations: true,
          ),
          child: Scaffold(
            body: SizedBox(
              width: 520,
              height: 600,
              child: AmRankedMarketOverview(
                items: sampleItems(),
                selectedId: 'NIFTY PHARMA',
                onItemSelected: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('26,804.00'), findsOneWidget);
    expect(find.text('(+587.20)'), findsOneWidget);
  });
}
