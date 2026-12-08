import 'package:am_design_system/am_design_system.dart';
import 'package:am_portfolio_ui/features/basket/domain/models/basket_opportunity.dart';
import 'package:am_portfolio_ui/features/basket/presentation/pages/manual_basket_creator_page.dart';
import 'package:am_portfolio_ui/features/basket/presentation/providers/basket_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'ManualBasketCreatorPage desktop header renders Tooltip inside Expanded without layout errors',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final errors = <FlutterErrorDetails>[];
    final prevOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      errors.add(details);
    };

    const opportunity = BasketOpportunity(
      etfIsin: 'INF204KB14I2',
      etfName: 'Nippon India ETF PSU Bank BeES',
      etfSymbol: 'PSUBNKBEES',
      replicaScore: 0.0,
      investmentAmount: 100000.0,
      minimumInvestmentAmount: 100000.0,
      actualInvestmentCost: 0.0,
      budgetVariance: 0.0,
      composition: [
        BasketItem(
          stockSymbol: 'SBIN',
          isin: 'INE062A01020',
          sector: 'Financial Services',
          status: ItemStatus.missing,
          etfWeight: 34.0,
          targetQuantity: 40.0,
          buyQuantity: 40.0,
          lastPrice: 850.0,
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          calculateBasketQuantitiesProvider.overrideWith(
            (ref, request) async => opportunity,
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const ManualBasketCreatorPage(
            opportunity: opportunity,
            userId: 'test-user',
            portfolioId: 'test-portfolio',
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    FlutterError.onError = prevOnError;

    final parentDataErrors = errors.where(
      (e) => e.exceptionAsString().contains('ParentDataWidget'),
    );
    expect(parentDataErrors, isEmpty);
    final headerText = find.text('Allocation\n(Target | of budget)');
    expect(headerText, findsOneWidget);
    expect(
      find.ancestor(of: headerText, matching: find.byType(Tooltip)),
      findsOneWidget,
    );
    expect(
      find.ancestor(
        of: find.ancestor(of: headerText, matching: find.byType(Tooltip)),
        matching: find.byWidgetPredicate((w) => w is Expanded && w.flex == 10),
      ),
      findsOneWidget,
    );
    expect(find.text('SBIN'), findsAtLeastNWidgets(1));
  });
}
