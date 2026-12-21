import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:am_ai_ui/data/ai_intent_response.dart';
import 'package:am_ai_ui/presentation/widgets/ai_widget_factory.dart';

Widget _wrap(Widget child) => ProviderScope(
      child: MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );

void main() {
  group('ACTION_CONFIRM widget (Phase 3.2)', () {
    testWidgets('renders T1 low-risk tier badge, summary, amount, and Cancel works',
        (WidgetTester tester) async {
      final response = AiIntentResponse(
        message: '',
        widgetId: 'ACTION_CONFIRM',
        widgetParams: const {
          'riskTier': 'T1',
          'tool': 'place_paper_order',
          'summary': 'Paper BUY 10 shares of TCS',
          'amount': 39124.0,
          'confirmToken': 'tok-t1-001',
          'userId': 'u-1',
        },
        sessionId: 's',
        toolsUsed: const ['place_paper_order'],
        traceId: 't-1',
      );

      await tester.pumpWidget(_wrap(AiWidgetFactory.build(response)));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ai_confirm_card_T1')), findsOneWidget);
      expect(find.text('T1 · Low Risk'), findsOneWidget);
      expect(find.text('Paper BUY 10 shares of TCS'), findsOneWidget);
      expect(find.textContaining('₹'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Confirm Action'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('Action Cancelled'), findsOneWidget);
      expect(find.text('Confirm Action'), findsNothing);
    });

    testWidgets('renders T2 portfolio change badge', (WidgetTester tester) async {
      final response = AiIntentResponse(
        message: '',
        widgetId: 'ACTION_CONFIRM',
        widgetParams: const {
          'riskTier': 'T2',
          'tool': 'rename_portfolio',
          'summary': 'Rename portfolio to Core Growth',
          'confirmToken': 'tok-t2-001',
          'userId': 'u-1',
        },
        sessionId: 's',
        toolsUsed: const ['rename_portfolio'],
        traceId: 't-2',
      );

      await tester.pumpWidget(_wrap(AiWidgetFactory.build(response)));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ai_confirm_card_T2')), findsOneWidget);
      expect(find.text('T2 · Portfolio Change'), findsOneWidget);
      expect(find.text('Confirm Change'), findsOneWidget);
    });

    testWidgets('renders T3 high-risk real-money badge and formatted INR amount',
        (WidgetTester tester) async {
      final response = AiIntentResponse(
        message: '',
        widgetId: 'ACTION_CONFIRM',
        widgetParams: const {
          'riskTier': 'T3',
          'tool': 'place_order',
          'summary': 'BUY 5 shares of RELIANCE @ MARKET',
          'amount': 125000.50,
          'confirmToken': 'tok-t3-001',
          'userId': 'u-1',
        },
        sessionId: 's',
        toolsUsed: const ['place_order'],
        traceId: 't-3',
      );

      await tester.pumpWidget(_wrap(AiWidgetFactory.build(response)));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ai_confirm_card_T3')), findsOneWidget);
      expect(find.text('T3 · High Risk · Real Money'), findsOneWidget);
      expect(find.text('₹1,25,000.50'), findsOneWidget);
      expect(find.text('Confirm Order'), findsOneWidget);
    });
  });
}
