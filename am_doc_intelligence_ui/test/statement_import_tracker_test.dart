import 'dart:async';

import 'package:am_common/am_common.dart';
import 'package:am_doc_intelligence_ui/services/statement_import_tracker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('restores the same pending import and refreshes once when ready',
      () async {
    SharedPreferences.setMockInitialValues({});
    final progress = PortfolioDataRefresh.instance;
    final initialGeneration = progress.generation;
    final original = StatementImportTracker(readStatus: (_) async => null);
    await original.setUser('owner');
    final id = await original.begin();
    final started = progress.importStartedAt;
    await original.setUser(null);

    final response = Completer<Map<String, dynamic>?>();
    final restored = StatementImportTracker(readStatus: (requestedId) {
      expect(requestedId, id);
      return response.future;
    });
    await restored.setUser('other-owner');
    expect(progress.importActive, isFalse);
    await restored.setUser('owner');
    expect(progress.importActive, isTrue);
    expect(progress.importStartedAt, started);
    expect(progress.generation, initialGeneration);

    final finished = restored.waitForReady(id);
    response.complete({'status': 'READY', 'stage': 'HOLDINGS_READY'});
    expect(await finished, isTrue);
    expect(progress.importActive, isFalse);
    expect(progress.generation, initialGeneration + 1);

    await restored.setUser(null);
    await original.setUser('owner');
    expect(progress.importActive, isFalse);
    await original.setUser(null);
    progress.clearImport();
  });
}
