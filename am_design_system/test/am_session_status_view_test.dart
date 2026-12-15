import 'package:am_design_system/shared/widgets/feedback/am_session_status_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // The app shell stacks this view outside any Material, where Flutter's
  // fallback text style draws a double yellow underline.
  testWidgets('has no fallback underline without a Material ancestor',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AmSessionStatusView(title: 'Title', subtitle: 'Subtitle'),
      ),
    );

    for (final text in ['Title', 'Subtitle']) {
      final rich = tester.widget<RichText>(
        find.descendant(of: find.text(text), matching: find.byType(RichText)),
      );
      expect(
        rich.text.style?.decoration,
        isNot(TextDecoration.underline),
        reason: text,
      );
    }
  });
}
