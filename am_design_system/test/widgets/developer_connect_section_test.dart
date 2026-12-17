import 'dart:io';

import 'package:am_design_system/shared/widgets/account/am_user_account_view.dart';
import 'package:am_design_system/shared/widgets/account/developer_connect_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const url = 'https://mcp-dev.asrax.in/mcp';

Future<void> show(WidgetTester tester, Widget child, {Size size = const Size(900, 900)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child))));
}

Finder tool(String name) => find.byKey(ValueKey('mcp-client-$name'));

String shownText(WidgetTester tester) => tester
    .widgetList<SelectableText>(find.byType(SelectableText))
    .map((t) => t.data ?? '')
    .join('\n');

const names = ['Claude', 'ChatGPT', 'Claude Code', 'Cursor', 'VS Code'];

Future<void> open(WidgetTester tester, String name) async {
  await tester.tap(tool(name));
  await tester.pumpAndSettle();
}

String everything(WidgetTester tester) => '${shownText(tester)}\n'
    '${tester.widgetList<Text>(find.byType(Text)).map((t) => t.data ?? '').join('\n')}';

void main() {
  testWidgets('lists the tools as a 3-column desktop grid', (tester) async {
    await show(tester, const DeveloperConnectSection(mcpUrl: url));
    for (final name in names) {
      expect(tool(name), findsOneWidget);
      final icons = tester.widgetList<Icon>(
          find.descendant(of: tool(name), matching: find.byType(Icon)));
      expect(icons.map((i) => i.size), everyElement(20), reason: name);
      expect(tester.getSize(tool(name)).height, inInclusiveRange(44, 80), reason: name);
      expect(tester.getSize(tool(name)).width, inInclusiveRange(200, 320), reason: name);
    }
    expect(find.byType(SelectableText), findsNothing);
  });

  testWidgets('adapts to 2 columns on tablet widths without overflow', (tester) async {
    await show(tester, const DeveloperConnectSection(mcpUrl: url), size: const Size(520, 700));
    for (final name in names) {
      expect(tester.getSize(tool(name)).width, inInclusiveRange(200, 260), reason: name);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('each tool shows its own logo at the size of the page icons', (tester) async {
    await show(tester, const DeveloperConnectSection(mcpUrl: url));
    const logos = {
      'Claude': 'claude.png',
      'ChatGPT': 'chatgpt.webp',
      'Claude Code': 'claude.png',
      'Cursor': 'cursor.png',
      'VS Code': 'vscode.png',
    };
    for (final entry in logos.entries) {
      final image = tester.widget<Image>(
          find.descendant(of: tool(entry.key), matching: find.byType(Image)));
      final asset = image.image as AssetImage;
      expect(asset.assetName, endsWith('brands/${entry.value}'), reason: entry.key);
      expect(asset.package, 'am_design_system');
      expect(image.width, 20);
      // The file is really in the package.
      expect(File(asset.assetName).existsSync(), isTrue, reason: asset.assetName);
    }
  });

  testWidgets('each tool opens its own setup, all with this address', (tester) async {
    await show(tester, const DeveloperConnectSection(mcpUrl: url));
    const expected = {
      'Claude': 'Add custom connector',
      'ChatGPT': 'Developer mode',
      'Claude Code': 'claude mcp add --transport http asrax $url',
      'Cursor': '"mcpServers"',
      'VS Code': '"type": "http"',
    };
    for (final entry in expected.entries) {
      await open(tester, entry.key);
      expect(everything(tester), contains(entry.value), reason: entry.key);
      expect(shownText(tester), contains(url), reason: entry.key);
      expect(find.byType(SelectableText), findsOneWidget, reason: 'one open at a time');
    }
  });

  testWidgets('tapping the open tool closes it', (tester) async {
    await show(tester, const DeveloperConnectSection(mcpUrl: url));
    await open(tester, 'Cursor');
    await open(tester, 'Cursor');
    expect(find.byType(SelectableText), findsNothing);
  });

  testWidgets('copy puts the shown setup on the clipboard', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform,
        (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    await show(tester, const DeveloperConnectSection(mcpUrl: url));
    await open(tester, 'Claude Code');
    await tester.tap(find.byTooltip('Copy setup'));
    await tester.pump();
    expect(copied, 'claude mcp add --transport http asrax $url');
    expect(find.byTooltip('Copied'), findsOneWidget);
  });

  testWidgets('says so when this environment has no MCP server', (tester) async {
    await show(tester, const DeveloperConnectSection(mcpUrl: null));
    expect(find.textContaining('not available here'), findsOneWidget);
    expect(tool('Claude'), findsNothing);
  });

  testWidgets('rows are buttons that say whether they are open', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester, const DeveloperConnectSection(mcpUrl: url));
    await open(tester, 'Claude');
    expect(tester.getSemantics(tool('Claude')), containsSemantics(isButton: true, isExpanded: true));
    expect(tester.getSemantics(tool('Cursor')), containsSemantics(isButton: true, isExpanded: false));
    handle.dispose();
  });

  testWidgets('a tool can be opened with the keyboard', (tester) async {
    await show(tester, const DeveloperConnectSection(mcpUrl: url));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.textContaining('Developer mode'), findsWidgets);
  });

  testWidgets('fits a phone screen', (tester) async {
    await show(tester, const DeveloperConnectSection(mcpUrl: url), size: const Size(360, 700));
    await open(tester, 'Cursor');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the account page has it under Developer', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      home: AmUserAccountView(showScaffold: true, mcpUrl: url, initialSectionId: 'apps'),
    ));
    expect(find.text('Developer'), findsWidgets);
    expect(find.byType(DeveloperConnectSection), findsOneWidget);
  });
}
