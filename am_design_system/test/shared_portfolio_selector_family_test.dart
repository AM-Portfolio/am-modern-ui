import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('family portfolio picker can select all portfolios',
      (tester) async {
    String? selectedId;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(extensions: const [AppColorsTheme.light]),
      home: Scaffold(
        body: FamilyAwarePortfolioPicker<String>(
          showFamilyFilter: false,
          familyFilterKey: '__all__',
          primaryLabel: 'You',
          members: const [],
          onFamilySelected: (_) {},
          currentPortfolioId: 'book-1',
          currentPortfolioName: 'Dhan',
          portfolios: const ['book-1', 'book-2'],
          onPortfolioSelected: (id, _) => selectedId = id,
          idExtractor: (id) => id,
          nameExtractor: (id) => id,
        ),
      ),
    ));

    await tester.tap(find.text('Dhan'));
    await tester.pumpAndSettle();
    expect(find.text('All portfolios'), findsOneWidget);
    await tester.tap(find.text('All portfolios'));
    await tester.pumpAndSettle();

    expect(selectedId, 'all');
  });

  testWidgets('does not duplicate an existing scoped all option',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(extensions: const [AppColorsTheme.light]),
      home: Scaffold(
        body: FamilyAwarePortfolioPicker<String>(
          showFamilyFilter: false,
          familyFilterKey: '__all__',
          primaryLabel: 'You',
          members: const [],
          onFamilySelected: (_) {},
          currentPortfolioId: 'all',
          currentPortfolioName: 'All household',
          portfolios: const ['all', 'book-1'],
          onPortfolioSelected: (_, __) {},
          idExtractor: (id) => id,
          nameExtractor: (id) => id == 'all' ? 'All household' : id,
        ),
      ),
    ));

    await tester.tap(find.text('All household').first);
    await tester.pumpAndSettle();
    expect(find.text('All portfolios'), findsNothing);
    expect(find.text('All household'), findsNWidgets(2));
  });
}
