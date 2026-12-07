import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'CustomDropdown inherits ModuleColorProvider and AppColorsTheme across SkyBlue and Dark themes',
      (tester) async {
    for (final theme in [AppTheme.skyBlueTheme, AppTheme.darkTheme]) {
      final expectedCard = theme.extension<AppColorsTheme>()!.cardSurface;
      final expectedText = theme.extension<AppColorsTheme>()!.textPrimary;

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          themeAnimationDuration: Duration.zero,
          home: ModuleColorProvider(
            module: ModuleType.dashboard,
            child: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: SizedBox(
                  width: 160,
                  child: CustomDropdown<String>(
                    value: 'confident',
                    hint: 'Mood',
                    items: const [
                      DropdownMenuItem(
                        value: 'confident',
                        child: Text('Confident'),
                      ),
                      DropdownMenuItem(
                        value: 'anxious',
                        child: Text('Anxious'),
                      ),
                    ],
                    onChanged: (_) {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Confident'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Anxious'), findsOneWidget);
      final textStyle = tester
          .widget<DefaultTextStyle>(
            find
                .ancestor(
                  of: find.text('Anxious'),
                  matching: find.byType(DefaultTextStyle),
                )
                .first,
          )
          .style;
      expect(textStyle.color, expectedText);

      final menuContainer = tester.widget<Container>(
        find
            .ancestor(
              of: find.byType(SingleChildScrollView),
              matching: find.byType(Container),
            )
            .first,
      );
      final decoration = menuContainer.decoration! as BoxDecoration;
      expect(decoration.color, expectedCard);

      // Dismiss overlay before next iteration.
      await tester.tapAt(const Offset(5, 5));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }
  });

  testWidgets(
      'UnifiedSidebarScaffold mobile pill tabs fit Portfolios..Analysis without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.skyBlueTheme,
        home: UnifiedSidebarScaffold(
          module: ModuleType.trade,
          title: 'Trade',
          showAppBarOnMobile: false,
          showMobileMenuButton: false,
          showModuleBottomNavigation: false,
          mobilePillTrailing: const SizedBox(
            width: 36,
            height: 36,
            child: Icon(Icons.add),
          ),
          items: [
            SecondarySidebarItem(
              title: 'Portfolios',
              icon: Icons.account_balance_wallet,
              isSelected: false,
              onTap: () {},
            ),
            SecondarySidebarItem(
              title: 'Holdings',
              icon: Icons.dashboard_outlined,
              isSelected: false,
              onTap: () {},
            ),
            SecondarySidebarItem(
              title: 'Calendar',
              icon: Icons.calendar_today_outlined,
              isSelected: false,
              onTap: () {},
            ),
            SecondarySidebarItem(
              title: 'Journal',
              icon: Icons.book_outlined,
              isSelected: true,
              onTap: () {},
            ),
            SecondarySidebarItem(
              title: 'Analysis',
              icon: Icons.analytics_outlined,
              isSelected: false,
              onTap: () {},
            ),
          ],
          body: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Portfolios'), findsOneWidget);
    expect(find.text('Journal'), findsOneWidget);
  });

  testWidgets(
      'UnifiedSidebarScaffold mobile pill keeps high-contrast foreground under imperialGoldTheme',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.imperialGoldTheme,
        home: UnifiedSidebarScaffold(
          module: ModuleType.trade,
          title: 'Trade',
          showAppBarOnMobile: false,
          showMobileMenuButton: false,
          showModuleBottomNavigation: false,
          items: [
            SecondarySidebarItem(
              title: 'Portfolios',
              icon: Icons.account_balance_wallet,
              isSelected: false,
              onTap: () {},
            ),
            SecondarySidebarItem(
              title: 'Journal',
              icon: Icons.book_outlined,
              isSelected: true,
              onTap: () {},
            ),
          ],
          body: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final selectedLabel = tester.widget<Text>(find.text('Journal'));
    final selectedIcon = tester.widget<Icon>(find.byIcon(Icons.book_outlined));
    expect(
      ThemeData.estimateBrightnessForColor(selectedLabel.style!.color!),
      Brightness.light,
    );
    expect(
      ThemeData.estimateBrightnessForColor(selectedIcon.color!),
      Brightness.light,
    );
  });

  testWidgets(
      'AppButton primary keeps contrasting foreground across BrandConfig and theme fills',
      (tester) async {
    await tester.pumpWidget(
      DesignSystemProvider(
        config: BrandConfig.amDefault(),
        child: MaterialApp(
          theme: AppTheme.imperialGoldTheme,
          home: Scaffold(
            body: Column(
              children: [
                AppButton(
                  text: 'DefaultPrimary',
                  onPressed: () {},
                ),
                AppButton(
                  text: 'GoldPrimary',
                  backgroundColor: AppColorsTheme.imperialGold.actionPrimaryBg,
                  onPressed: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final defaultText = tester.widget<Text>(find.text('DefaultPrimary'));
    final goldText = tester.widget<Text>(find.text('GoldPrimary'));
    expect(
      ThemeData.estimateBrightnessForColor(defaultText.style!.color!),
      Brightness.light,
    );
    expect(
      goldText.style!.color,
      AppColorsTheme.imperialGold.actionPrimaryFg,
    );
  });
}
