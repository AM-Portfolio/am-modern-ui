import 'package:am_common/am_common.dart';
import 'package:am_dashboard_ui/domain/models/accounts_hub.dart';
import 'package:am_dashboard_ui/presentation/layout/dashboard_widget_id.dart';
import 'package:am_dashboard_ui/presentation/providers/dashboard_provider.dart';
import 'package:am_dashboard_ui/presentation/shared/widgets/dashboard_accounts_hub_widget.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

ThemeData _theme() {
  return ThemeData.dark().copyWith(
    extensions: const <ThemeExtension<dynamic>>[AppColorsTheme.dark],
  );
}

const _fixtureHub = AccountsHub(
  identity: AccountsIdentity(
    name: 'Test User',
    email: 'test@example.com',
  ),
  stats: AccountsStats(
    activeDematCount: 1,
    mfFolioCount: 2,
    brokerPortfolioCount: 1,
    npsLinked: true,
    overallXirrPct: 8.1,
    householdXirrPct: 10.2,
    primaryTotalValue: 400000,
    householdTotalValue: 1000000,
    familySharePct: 60,
  ),
  familyMembers: [
    FamilyMemberRow(
      id: 'fm1',
      name: 'Priyanshu',
      portfolioCount: 1,
      totalValue: 600000,
      xirrPct: 12.5,
    ),
  ],
  portfolios: [
    AccountsPortfolioRow(
      portfolioId: 'p1',
      displayName: 'Zerodha',
      brokerType: 'ZERODHA',
      current: 100000,
      assetCount: 3,
    ),
  ],
  dematAccounts: [
    DematAccountRow(
      accountNo: '123',
      accountType: 'demat',
      dpName: 'Zerodha DP',
      mappedBroker: 'ZERODHA',
      holdingValue: 100000,
      status: 'Active',
    ),
  ],
  nps: NpsMetaRow(
    pran: '123456789012',
    totalValue: 50000,
  ),
);

Future<ProviderContainer> _pumpUsers(WidgetTester tester) async {
  tester.view.physicalSize = const Size(480, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final container = ProviderContainer(
    overrides: [
      accountsHubProvider('u1').overrideWith((ref) async => _fixtureHub),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: _theme(),
        home: const Scaffold(
          body: SizedBox(
            width: 420,
            height: 700,
            child: DashboardUsersHubWidget(userId: 'u1'),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  test('accountsHub peer label is Users', () {
    expect(DashboardWidgetId.accountsHub.label, 'Users');
  });

  testWidgets('persona cards show All You and family; Family tab lists member',
      (tester) async {
    await _pumpUsers(tester);
    expect(find.text('User Hub'), findsOneWidget);
    expect(find.text('test@example.com'), findsNothing);
    expect(find.text('All'), findsWidgets);
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Family'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.textContaining('Family 60% of portfolio'), findsNothing);
    expect(find.textContaining('+10.2%'), findsOneWidget);
    expect(find.textContaining('+8.1%'), findsOneWidget);
    // Persona role icons removed on hub; Family tab still uses groups icon.
    expect(find.byIcon(Icons.work_outline_rounded), findsNothing);
    expect(find.text('Search mapped accounts...'), findsNothing);
    expect(find.textContaining('Mapped Accounts'), findsOneWidget);
    expect(find.textContaining('Nominee'), findsNothing);

    await tester.drag(
      find.byKey(const Key('persona-card-strip-scroll')),
      const Offset(-240, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('Priyanshu'), findsWidgets);
    expect(find.textContaining('+12.5%'), findsOneWidget);

    await tester.tap(find.text('Family'));
    await tester.pumpAndSettle();
    expect(find.text('Add'), findsOneWidget);
    expect(find.text('Priyanshu'), findsWidgets);
  });

  testWidgets('selecting persona card syncs familyPortfolioFilterProvider',
      (tester) async {
    final container = await _pumpUsers(tester);
    expect(
      container.read(familyPortfolioFilterProvider),
      FavoritePersonaStore.kAll,
    );

    await tester.drag(
      find.byKey(const Key('persona-card-strip-scroll')),
      const Offset(-240, 0),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Priyanshu').first);
    await tester.pumpAndSettle();
    expect(container.read(familyPortfolioFilterProvider), 'fm1');

    await tester.drag(
      find.byKey(const Key('persona-card-strip-scroll')),
      const Offset(240, 0),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('All').first);
    await tester.tap(find.text('All').first);
    await tester.pumpAndSettle();
    expect(
      container.read(familyPortfolioFilterProvider),
      FavoritePersonaStore.kAll,
    );
  });

  testWidgets('Overview shows Mapped Accounts without nominee section',
      (tester) async {
    await _pumpUsers(tester);
    expect(find.textContaining('Mapped Accounts (2)'), findsOneWidget);
    expect(find.text('Zerodha DP'), findsOneWidget);
    expect(find.text('NPS'), findsWidgets);
    expect(find.textContaining('Nominee details'), findsNothing);
    // Zerodha broker book matches Zerodha DP in directory so no duplicate Broker card renders.
    expect(find.text('Broker'), findsNothing);
  });

  testWidgets('Mapped Accounts sorts funded accounts above zero-balance demats and lifts matched book values',
      (tester) async {
    const hubWithZerosFirst = AccountsHub(
      identity: AccountsIdentity(name: 'You'),
      stats: AccountsStats(
        householdTotalValue: 2500000,
        primaryTotalValue: 0,
      ),
      familyMembers: [
        FamilyMemberRow(id: 'fm1', name: 'Member', totalValue: 2500000),
      ],
      portfolios: [
        AccountsPortfolioRow(
          portfolioId: 'upstox-1',
          displayName: 'Upstox',
          brokerType: 'UPSTOX',
          current: 500000,
          assetCount: 4,
          familyMemberId: 'fm1',
        ),
        AccountsPortfolioRow(
          portfolioId: 'zerodha-1',
          displayName: 'Zerodha',
          brokerType: 'ZERODHA',
          current: 2000000,
          assetCount: 10,
          familyMemberId: 'fm1',
        ),
      ],
      dematAccounts: [
        DematAccountRow(
          accountNo: '12010900',
          accountType: 'demat',
          dpName: 'MOTILAL OSWAL ZERO',
          boid: '12010900',
          holdingValue: 0,
          familyMemberId: 'fm1',
          status: 'Active',
        ),
        DematAccountRow(
          accountNo: '12081801',
          accountType: 'demat',
          dpName: 'UPSTOX SECURITIES',
          boid: '12081801',
          mappedBroker: 'UPSTOX',
          holdingValue: 0,
          familyMemberId: 'fm1',
          status: 'Active',
        ),
        DematAccountRow(
          accountNo: '12081600',
          accountType: 'demat',
          dpName: 'ZERODHA BROKING',
          boid: '12081600',
          mappedBroker: 'ZERODHA',
          holdingValue: 2000000,
          familyMemberId: 'fm1',
          status: 'Active',
        ),
      ],
    );

    tester.view.physicalSize = const Size(480, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: [
        accountsHubProvider('u2').overrideWith((ref) async => hubWithZerosFirst),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: _theme(),
          home: const Scaffold(
            body: SizedBox(
              width: 420,
              height: 900,
              child: DashboardUsersHubWidget(userId: 'u2'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Mapped Accounts (3)'), findsOneWidget);
    expect(find.text('Broker'), findsNothing);
    final zerodhaY = tester.getTopLeft(find.text('ZERODHA BROKING')).dy;
    final upstoxY = tester.getTopLeft(find.text('UPSTOX SECURITIES')).dy;
    final motilalY = tester.getTopLeft(find.text('MOTILAL OSWAL ZERO')).dy;
    expect(zerodhaY, lessThan(upstoxY));
    expect(upstoxY, lessThan(motilalY));
    // Lifted Upstox demat row shows ₹5,00,000 rather than ₹0.
    expect(find.text('₹500,000'), findsWidgets);
  });

  testWidgets('Mapped Accounts keeps unmatched running Broker cards alongside deduplicated directory rows',
      (tester) async {
    const hubWithStandaloneBroker = AccountsHub(
      identity: AccountsIdentity(name: 'You'),
      stats: AccountsStats(
        householdTotalValue: 150000,
        primaryTotalValue: 150000,
      ),
      portfolios: [
        AccountsPortfolioRow(
          portfolioId: 'zerodha-1',
          displayName: 'Zerodha',
          brokerType: 'ZERODHA',
          current: 100000,
          assetCount: 4,
        ),
        AccountsPortfolioRow(
          portfolioId: 'fyers-1',
          displayName: 'Fyers',
          brokerType: 'FYERS',
          current: 50000,
          assetCount: 2,
        ),
      ],
      dematAccounts: [
        DematAccountRow(
          accountNo: '12081600',
          accountType: 'demat',
          dpName: 'Zerodha DP',
          boid: '12081600',
          mappedBroker: 'ZERODHA',
          holdingValue: 100000,
          status: 'Active',
        ),
      ],
    );

    tester.view.physicalSize = const Size(480, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: [
        accountsHubProvider('u3').overrideWith((ref) async => hubWithStandaloneBroker),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: _theme(),
          home: const Scaffold(
            body: SizedBox(
              width: 420,
              height: 900,
              child: DashboardUsersHubWidget(userId: 'u3'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Mapped Accounts (2)'), findsOneWidget);
    expect(find.text('Zerodha DP'), findsOneWidget);
    expect(find.text('Fyers'), findsOneWidget);
    expect(find.text('Broker'), findsOneWidget);
    expect(find.text('Demat'), findsOneWidget);
  });
}
