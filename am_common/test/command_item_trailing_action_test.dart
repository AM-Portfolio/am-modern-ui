import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:am_common/src/widgets/search/am_command_palette.dart';
import 'package:am_common/src/widgets/search/mobile_global_search_overlay.dart';

void main() {
  test('CommandItem accepts an optional trailing action builder', () {
    final item = CommandItem(
      title: 'RELIANCE',
      subtitle: 'Reliance Industries',
      icon: Icons.show_chart,
      category: 'Market',
      onSelected: () {},
      trailingBuilder: (_) => const SizedBox.shrink(),
    );

    expect(item.trailingBuilder, isNotNull);
  });

  testWidgets('trailing action does not select the result row', (tester) async {
    var selected = false;
    final item = CommandItem(
      title: 'RELIANCE',
      subtitle: 'Reliance Industries',
      icon: Icons.show_chart,
      category: 'Market',
      onSelected: () => selected = true,
      trailingBuilder: (_) => IconButton(
        key: const Key('watchlist-star'),
        onPressed: () {},
        icon: const Icon(Icons.star_border),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AmCommandPalette(globalItems: [item])),
      ),
    );

    await tester.tap(find.byKey(const Key('watchlist-star')));
    expect(selected, isFalse);
  });

  testWidgets('mobile trailing action does not close the search overlay', (
    tester,
  ) async {
    var closed = false;
    final item = CommandItem(
      title: 'RELIANCE',
      subtitle: 'Reliance Industries',
      icon: Icons.show_chart,
      category: 'Market',
      onSelected: () {},
      trailingBuilder: (_) => IconButton(
        key: const Key('mobile-watchlist-star'),
        onPressed: () {},
        icon: const Icon(Icons.star_border),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: MobileGlobalSearchOverlay(
          onClose: () => closed = true,
          liveSearch: (query, emit) async => emit([item]),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('mobile-watchlist-star')));
    expect(closed, isFalse);
  });
}
