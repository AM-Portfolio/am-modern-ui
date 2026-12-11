import 'package:am_doc_intelligence_ui/features/import_process_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('ImportProcessBanner hides elapsed timer during active import',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ImportProcessBanner(
            phase: ImportProcessPhase.syncing,
            heading: 'Importing portfolios',
            message: 'Your portfolio is loading…',
            busyStartedAt: DateTime.now().subtract(const Duration(seconds: 42)),
            fraction: 0.5,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Importing portfolios'), findsOneWidget);
    expect(find.text('Your portfolio is loading…'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.textContaining('0:42'), findsNothing);
    expect(find.textContaining('0:43'), findsNothing);
  });
}
