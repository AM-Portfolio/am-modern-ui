import 'package:am_design_system/am_design_system.dart';
import 'package:am_paper_ui/presentation/widgets/paper_order_mobile_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('tap reveals shared swipe-style actions and second tap hides them',
      (tester) async {
    var expanded = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark().copyWith(
          extensions: const <ThemeExtension<dynamic>>[AppColorsTheme.dark],
        ),
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            body: PaperOrderMobileCard(
              side: 'BUY',
              symbol: 'ADANIENT',
              orderType: 'LIMIT',
              qtyLabel: '1',
              price: 2000,
              statusBadge: 'Pending',
              statusColor: Colors.amber,
              metaStatus: 'OPEN',
              timeLabel: '5:33 PM',
              orderId: 'order-1',
              actionsExpanded: expanded,
              onToggleActions: () => setState(() => expanded = !expanded),
              onCancel: () {},
              onEdit: () {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('Cancel'), findsNothing);
    expect(find.text('Edit'), findsNothing);

    await tester.tap(find.text('ADANIENT'));
    await tester.pumpAndSettle();
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Cancel order'), findsNothing);
    expect(find.text('Edit order'), findsNothing);

    await tester.tap(find.text('ADANIENT'));
    await tester.pumpAndSettle();
    expect(find.text('Cancel'), findsNothing);
    expect(find.text('Edit'), findsNothing);
  });
}
