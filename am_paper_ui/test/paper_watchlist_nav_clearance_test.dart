import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('floating nav clearance follows slide, Android inset and search', () {
    final searchOpen = ValueNotifier(false);
    addTearDown(searchOpen.dispose);
    for (final inset in [18.0, 36.0]) {
      GlobalBottomNavScope scope(double? progress) => GlobalBottomNavScope(
            animation:
                progress == null ? null : AlwaysStoppedAnimation(progress),
            searchOpen: searchOpen,
            safeBottom: inset,
            child: const SizedBox(),
          );
      final fullHeight = GlobalBottomNavigation.chromeHeight +
          GlobalBottomNavigation.bottomGap +
          inset;
      expect(scope(1).visibleHeight, fullHeight);
      expect(scope(0.5).visibleHeight, closeTo(fullHeight * 0.425, 0.001));
      expect(scope(0).visibleHeight, 0);
      expect(scope(null).visibleHeight, 0);
      searchOpen.value = true;
      expect(scope(1).visibleHeight, 0);
      searchOpen.value = false;
    }
  });
}
