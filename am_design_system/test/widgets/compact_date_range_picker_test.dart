import 'package:am_design_system/am_design_system.dart';
import 'package:am_design_system/shared/widgets/calendar/year_calendar/components/calendar_day_cell.dart';
import 'package:am_design_system/shared/widgets/calendar/year_calendar/components/calendar_legend.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<DateTimeRange?> openPicker(
    WidgetTester tester, {
    required Size viewportSize,
    DateTimeRange? initialDateRange,
    Color? accentColor,
    DateTime? firstDate,
    DateTime? lastDate,
    DateTimeRange? allTimeRange,
    bool singleDate = false,
    String? title,
    ThemeData? theme,
  }) async {
    tester.view.physicalSize = viewportSize;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    DateTimeRange? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? ThemeData.dark(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  picked = await CompactDateRangePickerDialog.show(
                    context,
                    initialDateRange: initialDateRange,
                    accentColor: accentColor,
                    firstDate: firstDate,
                    lastDate: lastDate,
                    allTimeRange: allTimeRange,
                    singleDate: singleDate,
                    title: title,
                  );
                },
                child: const Text('Open Picker'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Picker'));
    await tester.pumpAndSettle();
    return picked;
  }

  testWidgets(
      'range picker renders without overflow on desktop and supports presets & Apply',
      (tester) async {
    final errors = <FlutterErrorDetails>[];
    final previousHandler = FlutterError.onError;
    FlutterError.onError = errors.add;
    addTearDown(() => FlutterError.onError = previousHandler);

    DateTimeRange? result;
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final customAllTime = DateTimeRange(
      start: DateTime(2023, 1, 1),
      end: DateTime(2026, 12, 7),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark().copyWith(
          extensions: const <ThemeExtension<dynamic>>[AppColorsTheme.dark],
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await CompactDateRangePickerDialog.show(
                    context,
                    accentColor: ModuleColors.trade,
                    allTimeRange: customAllTime,
                    initialDateRange: DateTimeRange(
                      start: DateTime(2025, 12, 7),
                      end: DateTime(2026, 12, 7),
                    ),
                  );
                },
                child: const Text('Open Picker'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Picker'));
    await tester.pumpAndSettle();

    expect(errors, isEmpty);
    expect(find.text('Presets'), findsOneWidget);
    expect(find.text('All time'), findsOneWidget);
    expect(find.text('December 2026'), findsOneWidget);
    expect(find.text('15'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Apply'), findsOneWidget);

    await tester.tap(find.text('Last 7 days'));
    await tester.pumpAndSettle();
    expect(errors, isEmpty);

    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.end.difference(result!.start).inDays + 1, 7);
    expect(errors, isEmpty);
  });

  testWidgets('range picker renders without overflow on narrow mobile viewport',
      (tester) async {
    final errors = <FlutterErrorDetails>[];
    final previousHandler = FlutterError.onError;
    FlutterError.onError = errors.add;
    addTearDown(() => FlutterError.onError = previousHandler);

    await openPicker(
      tester,
      viewportSize: const Size(360, 640),
      accentColor: ModuleColors.trade,
      theme: ThemeData.light().copyWith(
        extensions: const <ThemeExtension<dynamic>>[AppColorsTheme.light],
      ),
      initialDateRange: DateTimeRange(
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 7),
      ),
    );

    expect(errors, isEmpty);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('December 2026'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Apply'), findsOneWidget);
  });

  testWidgets(
      'compact desktop height scrolls year grid cleanly without overflow',
      (tester) async {
    final errors = <FlutterErrorDetails>[];
    final previousHandler = FlutterError.onError;
    FlutterError.onError = errors.add;
    addTearDown(() => FlutterError.onError = previousHandler);

    await openPicker(
      tester,
      viewportSize: const Size(800, 380),
      initialDateRange: DateTimeRange(
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 7),
      ),
    );

    expect(errors, isEmpty);

    await tester.tap(find.text('December 2026'));
    await tester.pumpAndSettle();
    expect(errors, isEmpty);

    await tester.ensureVisible(find.text('2025'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2025'));
    await tester.pumpAndSettle();
    expect(find.text('2025'), findsOneWidget);
    expect(find.text('Dec'), findsOneWidget);
    expect(errors, isEmpty);

    await tester.tap(find.text('Dec'));
    await tester.pumpAndSettle();
    expect(find.text('December 2025'), findsOneWidget);
    expect(errors, isEmpty);
  });

  testWidgets(
      'singleDate mode supports future expiry dates and returns DateTime',
      (tester) async {
    final errors = <FlutterErrorDetails>[];
    final previousHandler = FlutterError.onError;
    FlutterError.onError = errors.add;
    addTearDown(() => FlutterError.onError = previousHandler);

    DateTime? result;
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark().copyWith(
          extensions: const <ThemeExtension<dynamic>>[AppColorsTheme.dark],
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await CompactDateRangePickerDialog.showSingleDate(
                    context,
                    initialDate: DateTime(2026, 12, 7),
                    accentColor: ModuleColors.trade,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                    title: 'Expiry Date',
                  );
                },
                child: const Text('Open Single'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Single'));
    await tester.pumpAndSettle();

    expect(errors, isEmpty);
    expect(find.text('Presets'), findsNothing);
    expect(find.text('Expiry Date'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);

    await tester.tap(find.text('December 2026'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('2027'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2027'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    expect(result, DateTime(2027, 1, 15));
    expect(errors, isEmpty);
  });

  testWidgets(
      'respects firstDate/lastDate header navigation bounds and inherits ModuleColorProvider',
      (tester) async {
    final errors = <FlutterErrorDetails>[];
    final previousHandler = FlutterError.onError;
    FlutterError.onError = errors.add;
    addTearDown(() => FlutterError.onError = previousHandler);

    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark().copyWith(
          extensions: const <ThemeExtension<dynamic>>[AppColorsTheme.dark],
        ),
        home: ModuleColorProvider(
          module: ModuleType.dashboard,
          child: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    CompactDateRangePickerDialog.show(
                      context,
                      firstDate: DateTime(2024, 1, 1),
                      lastDate: DateTime(2026, 12, 7),
                      initialDateRange: DateTimeRange(
                        start: DateTime(2026, 12, 1),
                        end: DateTime(2026, 12, 7),
                      ),
                    );
                  },
                  child: const Text('Open Inherited'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Inherited'));
    await tester.pumpAndSettle();

    expect(errors, isEmpty);
    final dialog = tester.widget<CompactDateRangePickerDialog>(
      find.byType(CompactDateRangePickerDialog),
    );
    expect(dialog.accentColor, ModuleColors.dashboard);

    // Next month past lastDate (Dec 2026) is disabled; previous month is enabled.
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.chevron_right),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.chevron_left),
          )
          .onPressed,
      isNotNull,
    );

    // Jump to year grid -> select 2024 -> month grid prev-year chevron disabled at firstDate year.
    await tester.tap(find.text('December 2026'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.chevron_right),
          )
          .onPressed,
      isNull,
    );

    await tester.ensureVisible(find.text('2024'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2024'));
    await tester.pumpAndSettle();
    expect(find.text('2024'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.chevron_left),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.chevron_right),
          )
          .onPressed,
      isNotNull,
    );
    expect(errors, isEmpty);
  });

  testWidgets(
      'CalendarDayCell and CalendarLegend render in light and dark themes',
      (tester) async {
    final errors = <FlutterErrorDetails>[];
    final previousHandler = FlutterError.onError;
    FlutterError.onError = errors.add;
    addTearDown(() => FlutterError.onError = previousHandler);

    for (final brightness in [Brightness.light, Brightness.dark]) {
      final theme = brightness == Brightness.dark
          ? ThemeData.dark().copyWith(
              extensions: const <ThemeExtension<dynamic>>[AppColorsTheme.dark],
            )
          : ThemeData.light().copyWith(
              extensions: const <ThemeExtension<dynamic>>[AppColorsTheme.light],
            );

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Column(
              children: [
                CalendarDayCell(
                  dayNumber: 7,
                  month: 12,
                  dayData: CalendarDayData(
                    date: DateTime(2026, 12, 7),
                    status: TradeDayStatus.win,
                    pnl: 1250.0,
                    tradeCount: 3,
                  ),
                ),
                CalendarDayCell(
                  dayNumber: 8,
                  month: 12,
                  dayData: null,
                ),
                const CalendarLegend(),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Win'), findsOneWidget);
      expect(find.text('Loss'), findsOneWidget);
      expect(find.text('Breakeven'), findsOneWidget);
    }

    expect(errors, isEmpty);
  });
}
