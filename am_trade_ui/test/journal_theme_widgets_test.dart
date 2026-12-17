import 'package:am_design_system/am_design_system.dart';
import 'package:am_trade_ui/features/trade/presentation/journal/widgets/journal_entry_list_view.dart';
import 'package:am_trade_ui/features/trade/presentation/journal/widgets/journal_filter_bar.dart';
import 'package:am_trade_ui/features/trade/presentation/web/widgets/journal/components/journal_form_header.dart';
import 'package:am_trade_ui/features/trade/presentation/web/widgets/journal/sections/behavior_tracking_section.dart';
import 'package:am_trade_ui/features/trade/presentation/web/widgets/journal/utils/journal_border_labeled_panel.dart';
import 'package:am_trade_ui/features/trade/presentation/web/widgets/journal_filters_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'Journal theme chrome renders cleanly under SkyBlue and Dark themes without contrast or overflow bugs',
      (tester) async {
    tester.view.physicalSize = const Size(375, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final planningCtrl = TextEditingController();
    final midCtrl = TextEditingController();
    final endCtrl = TextEditingController();
    addTearDown(() {
      planningCtrl.dispose();
      midCtrl.dispose();
      endCtrl.dispose();
    });

    for (final theme in [AppTheme.skyBlueTheme, AppTheme.darkTheme]) {
      final expectedText = theme.extension<AppColorsTheme>()!.textPrimary;

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          themeAnimationDuration: Duration.zero,
          home: ModuleColorProvider(
            module: ModuleType.dashboard,
            child: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    JournalBorderLabeledPanel(
                      label: 'Notes',
                      required: true,
                      clipContent: true,
                      child: const SizedBox(height: 60),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    BehaviorTrackingSection(
                      planningBehaviorController: planningCtrl,
                      planningMood: null,
                      planningSentiment: null,
                      midBehaviorController: midCtrl,
                      midMood: null,
                      midSentiment: null,
                      endBehaviorController: endCtrl,
                      endMood: null,
                      endSentiment: null,
                      onPlanningMoodChanged: (_) {},
                      onPlanningSentimentChanged: (_) {},
                      onMidMoodChanged: (_) {},
                      onMidSentimentChanged: (_) {},
                      onEndMoodChanged: (_) {},
                      onEndSentimentChanged: (_) {},
                      selectedTags: const <String>{},
                      onTagToggled: (_) {},
                      isEditMode: true,
                      compact: true,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    JournalFormHeader(
                      entryDate: DateTime(2026, 12, 7),
                      isEditMode: true,
                      onDateSelect: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Entry Date calendar icon uses inherited ModuleColorProvider accent (dashboard).
      final calendarIcon = tester.widget<Icon>(
        find.byIcon(Icons.calendar_today_outlined),
      );
      expect(calendarIcon.color, ModuleColors.dashboard);

      // Open Mood dropdown and ensure readable textPrimary labels (not yellow/border-color text).
      await tester.tap(find.text('Mood'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Anxious'), findsOneWidget);
      final anxiousText = tester.widget<Text>(find.text('Anxious'));
      expect(anxiousText.style?.color, expectedText);

      await tester.tapAt(const Offset(5, 5));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }
  });

  testWidgets(
      'JournalFiltersBar uses themed cardSurface dropdowns across SkyBlue and Dark themes',
      (tester) async {
    tester.view.physicalSize = const Size(375, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final theme in [AppTheme.skyBlueTheme, AppTheme.darkTheme]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          themeAnimationDuration: Duration.zero,
          home: ModuleColorProvider(
            module: ModuleType.trade,
            child: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: JournalFiltersBar(
                  selectedMoodFilter: null,
                  selectedSentimentFilter: null,
                  selectedTagFilters: const <String>{},
                  selectedYear: 2026,
                  selectedMonth: 3,
                  showLast20: false,
                  filterLogic: 'AND',
                  showAdvancedFilters: true,
                  onMoodChanged: (_) {},
                  onSentimentChanged: (_) {},
                  onTagChanged: (_, __) {},
                  onYearChanged: (_) {},
                  onMonthChanged: (_) {},
                  onShowLast20Changed: (_) {},
                  onFilterLogicChanged: (_) {},
                  onToggleAdvancedFilters: () {},
                  onClearFilters: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final monthDropdown = tester.widget<DropdownButton<String>>(
        find.byType(DropdownButton<String>).last,
      );
      expect(
        monthDropdown.dropdownColor,
        theme.extension<AppColorsTheme>()!.cardSurface,
      );
    }
  });

  testWidgets(
      'JournalCreateModeToggle and JournalFilterBar use design-system AppButton and CustomDropdown cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          themeAnimationDuration: Duration.zero,
          home: ModuleColorProvider(
            module: ModuleType.trade,
            child: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    JournalCreateModeToggle(
                      selected: true,
                      onLogDay: () {},
                      onTradeJournal: () {},
                    ),
                    const SizedBox(height: AppSpacing.md),
                    JournalFilterBar(
                      embeddedInList: true,
                      selectedFolder: 'ALL_NOTES',
                      onFolderChanged: (_) {},
                      selectedTagId: null,
                      onTagChanged: (_) {},
                      selectedOutcome: null,
                      onOutcomeChanged: (_) {},
                      sortOrder: JournalSortOrder.latestFirst,
                      onSortChanged: (_) {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final buttons = find.byType(AppButton);
      expect(buttons, findsNWidgets(2));
      expect(tester.getSize(buttons.at(0)).height, 40.0);
      expect(tester.getSize(buttons.at(1)).height, 40.0);
      expect(find.byType(CustomDropdown<String>), findsOneWidget);
      expect(find.byType(CustomDropdown<String?>), findsNWidgets(2));
      expect(find.byType(CustomDropdown<JournalSortOrder>), findsOneWidget);
    }
  });
}
