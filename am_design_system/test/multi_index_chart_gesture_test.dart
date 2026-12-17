import 'package:am_design_system/am_design_system.dart';
import 'package:am_design_system/shared/widgets/charts/multi_index_chart.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('horizontal drag stays inside the chart timeline',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 260));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final rows = [
      for (var i = 0; i < 120; i++)
        {
          'time': DateTime(2024, 1, 1).add(Duration(days: i)).toIso8601String(),
          'close': 100.0 + i,
        },
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 340,
            height: 240,
            child: MultiIndexChart.fromLegacyMaps(
              historicalData: {'NIFTY 50': rows},
              selectedIndices: const ['NIFTY 50'],
              embedMode: true,
              timeFrameCode: '1Y',
              showExpandButton: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scrollable =
        tester.state<ScrollableState>(find.byType(Scrollable).last);
    expect(scrollable.position.pixels, 0);

    await tester.drag(find.byType(LineChart), const Offset(-120, 0));
    await tester.pump();

    expect(scrollable.position.pixels, greaterThan(0));
  });
}
