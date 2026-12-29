import 'package:am_design_system/am_design_system.dart';
import 'package:am_paper_ui/presentation/widgets/empty_state/bull_bear_chess_painter.dart';
import 'package:am_paper_ui/presentation/widgets/empty_state/paper_trading_empty_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget buildSubject({bool disableAnimations = false}) {
    return MaterialApp(
      theme: AppTheme.darkTheme,
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: const Scaffold(
          body: PaperTradingEmptyState(),
        ),
      ),
    );
  }

  testWidgets('renders exact heading and supporting text without CTAs',
      (tester) async {
    await tester.pumpWidget(buildSubject());

    expect(find.text("It's quiet here..."), findsOneWidget);
    expect(
      find.text('Bull and Bear are playing chess until you pick a stock.'),
      findsOneWidget,
    );
    expect(find.byType(ElevatedButton), findsNothing);
    expect(find.byType(TextButton), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
    expect(find.byType(RepaintBoundary), findsWidgets);

    final customPaint = tester.widget<CustomPaint>(
      find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is BullBearChessPainter,
      ),
    );
    expect(customPaint.painter, isA<BullBearChessPainter>());
  });

  testWidgets('advances animation smoothly and disposes cleanly',
      (tester) async {
    await tester.pumpWidget(buildSubject());

    // Advance across all animation phases using bounded pump durations.
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 3));

    expect(find.text("It's quiet here..."), findsOneWidget);

    // Unmount and confirm clean disposal with no lingering ticker errors.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('respects MediaQuery disableAnimations', (tester) async {
    await tester.pumpWidget(buildSubject(disableAnimations: true));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text("It's quiet here..."), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
