import 'package:flutter_test/flutter_test.dart';
import 'package:am_paper_ui/presentation/widgets/paper_position_quote_merge.dart';

void main() {
  test('normalizes provider-qualified position symbols to one key', () {
    expect(canonicalPaperPositionSymbol('NSE:RELIANCE'), 'RELIANCE');
    expect(canonicalPaperPositionSymbol('NSE_EQ:RELIANCE'), 'RELIANCE');
    expect(canonicalPaperPositionSymbol('NSE|RELIANCE'), 'RELIANCE');
    expect(canonicalPaperPositionSymbol('RELIANCE'), 'RELIANCE');
  });

  test('preserves F&O instrument keys intact and uppercased', () {
    expect(canonicalPaperPositionSymbol('NSE_FO|58626'), 'NSE_FO|58626');
    expect(canonicalPaperPositionSymbol(' nse_fo|58626 '), 'NSE_FO|58626');
    expect(canonicalPaperPositionSymbol('BSE_FO|12345'), 'BSE_FO|12345');
  });

  test('does not let a REST snapshot overwrite a live quote', () {
    final live = <String, double>{'RELIANCE': 1290.7};
    final liveKeys = <String>{'RELIANCE'};

    final merged = mergePaperPositionRestLtps(
      current: live,
      liveKeys: liveKeys,
      restLtps: {'NSE:RELIANCE': 1278.8, 'TCS': 2655.2},
    );

    expect(merged, {'RELIANCE': 1290.7, 'TCS': 2655.2});
    expect(liveKeys, {'RELIANCE'});
  });
}
