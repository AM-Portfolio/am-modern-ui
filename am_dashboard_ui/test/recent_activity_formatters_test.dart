import 'package:am_dashboard_ui/data/repositories/dashboard_json_sanitizer.dart';
import 'package:am_dashboard_ui/domain/models/activity_item.dart';
import 'package:am_dashboard_ui/presentation/shared/widgets/recent_activity_formatters.dart';
import 'package:am_dashboard_ui/presentation/shared/widgets/activity_status_filter.dart';
import 'package:am_dashboard_ui/presentation/shared/widgets/recent_activity_mobile_card.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _ts = DateTime(2026, 8, 6);

void main() {
  group('formatActivityDate', () {
    test('formats as dd MMM yyyy', () {
      expect(formatActivityDate(_ts), '06 Aug 2026');
    });
  });

  group('formatAvgPriceAtQty', () {
    test('uses @ separator without currency symbol', () {
      expect(formatAvgPriceAtQty(5666.26, 5), '5,666.26 @ 5');
    });

    test('returns null when inputs missing', () {
      expect(formatAvgPriceAtQty(null, 5), isNull);
      expect(formatAvgPriceAtQty(100, null), isNull);
      expect(formatAvgPriceAtQty(0, 5), isNull);
    });
  });

  group('resolveTotalInvested', () {
    test('prefers investmentValue', () {
      final item = ActivityItem(
        id: '1',
        type: 'HOLDING',
        title: 'AARTIIND',
        timestamp: _ts,
        investmentValue: 28331.30,
        avgBuyingPrice: 100,
        quantity: 5,
      );
      expect(resolveTotalInvested(item), 28331.30);
    });

    test('falls back to avgBuyingPrice * quantity', () {
      final item = ActivityItem(
        id: '1',
        type: 'HOLDING',
        title: 'AARTIIND',
        timestamp: _ts,
        avgBuyingPrice: 5666.26,
        quantity: 5,
      );
      expect(resolveTotalInvested(item), closeTo(28331.3, 0.01));
    });

    test('treats zero cost as unknown and displays market value', () {
      final item = ActivityItem(
        id: '1',
        type: 'HOLDING',
        title: 'FUND',
        timestamp: _ts,
        quantity: 5,
        avgBuyingPrice: 0,
        investmentValue: 0,
        currentValue: 11055.21,
      );
      expect(resolveTotalInvested(item), isNull);
      expect(formatActivityValue(item), contains('11,055.21'));
    });
  });

  group('resolveStatus', () {
    test('uses explicit status when present', () {
      final item = ActivityItem(
        id: '1',
        type: 'HOLDING',
        title: 'X',
        timestamp: _ts,
        status: 'LOSS',
      );
      expect(resolveStatus(item), ActivityStatus.loss);
    });

    test('derives from profitLossPercent when status absent', () {
      final win = ActivityItem(
        id: '1',
        type: 'HOLDING',
        title: 'X',
        timestamp: _ts,
        profitLossPercent: 30.14,
      );
      final loss = ActivityItem(
        id: '2',
        type: 'HOLDING',
        title: 'X',
        timestamp: _ts,
        profitLossPercent: -4.83,
      );
      expect(resolveStatus(win), ActivityStatus.win);
      expect(resolveStatus(loss), ActivityStatus.loss);
    });
  });

  group('DashboardJsonSanitizer.activityItem', () {
    test('parses avgBuyingPrice and investmentValue', () {
      final json = DashboardJsonSanitizer.activityItem({
        'id': '1',
        'type': 'HOLDING',
        'title': 'AARTIIND',
        'timestamp': '2026-08-06T00:00:00',
        'avgBuyingPrice': '5666.26',
        'investmentValue': 28331.30,
        'quantity': '5',
      });
      final item = ActivityItem.fromJson(json);
      expect(item.avgBuyingPrice, 5666.26);
      expect(item.investmentValue, 28331.30);
      expect(item.quantity, 5);
    });

    test('uses a daily move when overall cost basis is missing', () {
      ActivityItem daily(String id, double change, String status) =>
          ActivityItem.fromJson(DashboardJsonSanitizer.activityItem({
            'id': id,
            'type': 'HOLDING',
            'title': 'Fund',
            'timestamp': '2026-12-14T00:00:00',
            'dayChange': change.toString(),
            'dayChangePercent': change.toString(),
            'status': status,
          }));
      final win = daily('win', 0.33, 'WIN');
      final loss = daily('loss', -0.06, 'LOSS');

      expect(win.profitLossPercent, isNull);
      expect(win.dayChangePercent, 0.33);
      expect(formatActivityPercent(win), '+0.33% today');
      expect(formatActivityPnlLine(loss), contains('Today'));
      expect(filterActivitiesByStatus([win, loss], ActivityStatusFilter.win),
          [win]);
      expect(filterActivitiesByStatus([win, loss], ActivityStatusFilter.loss),
          [loss]);
    });
  });

  group('RecentActivityMobileCard', () {
    testWidgets('shows letter avatar and WIN badge without arrow icons', (
      tester,
    ) async {
      final item = ActivityItem(
        id: '1',
        type: 'HOLDING',
        title: 'AARTIIND',
        symbol: 'AARTIIND',
        timestamp: _ts,
        avgBuyingPrice: 5666.26,
        quantity: 5,
        investmentValue: 28331.30,
        profitLoss: 4820,
        profitLossPercent: 30.14,
        status: 'WIN',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: SizedBox(
              width: 390,
              child: RecentActivityMobileCard(item: item),
            ),
          ),
        ),
      );

      expect(find.text('A'), findsOneWidget);
      expect(find.text('AARTIIND'), findsOneWidget);
      expect(find.text('WIN'), findsOneWidget);
      expect(find.textContaining('+30.14%'), findsOneWidget);
      expect(find.textContaining('5,666.26 @ 5'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_downward_rounded), findsNothing);
      expect(find.byIcon(Icons.arrow_upward_rounded), findsNothing);
    });

    testWidgets('labels a costless holding with its daily change', (
      tester,
    ) async {
      final item = ActivityItem(
        id: 'daily',
        type: 'HOLDING',
        title: 'Fund',
        timestamp: _ts,
        quantity: 5,
        currentPrice: 100,
        dayChange: -4.66,
        dayChangePercent: -0.06,
        status: 'LOSS',
        currentValue: 11055.21,
        investmentValue: 0,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: SizedBox(width: 320, child: RecentActivityMobileCard(item: item)),
          ),
        ),
      );

      expect(find.text('-0.06% today'), findsOneWidget);
      expect(find.textContaining('Today'), findsOneWidget);
      expect(find.text('LOSS'), findsOneWidget);
      expect(find.text('Value'), findsOneWidget);
      expect(find.textContaining('11,055.21'), findsOneWidget);
      expect(find.text('Invested'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
