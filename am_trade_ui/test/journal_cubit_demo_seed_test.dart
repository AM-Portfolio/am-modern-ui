import 'dart:async';

import 'package:am_trade_ui/features/trade/internal/data/dtos/journal_entry_dto.dart';
import 'package:am_trade_ui/features/trade/internal/domain/entities/journal_entry.dart';
import 'package:am_trade_ui/features/trade/internal/domain/repositories/journal_repository.dart';
import 'package:am_trade_ui/features/trade/internal/domain/usecases/create_journal_entry_usecase.dart';
import 'package:am_trade_ui/features/trade/internal/domain/usecases/delete_journal_entry_usecase.dart';
import 'package:am_trade_ui/features/trade/internal/domain/usecases/get_journal_entries_usecase.dart';
import 'package:am_trade_ui/features/trade/internal/domain/usecases/seed_demo_journal_entries_usecase.dart';
import 'package:am_trade_ui/features/trade/internal/domain/usecases/update_journal_entry_usecase.dart';
import 'package:am_trade_ui/features/trade/presentation/cubit/journal/journal_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeJournalRepository implements JournalRepository {
  List<JournalEntry> stored = [];
  List<JournalEntry> seedResult = [];
  int seedCalls = 0;
  final List<Map<String, dynamic>?> capturedQueries = [];
  Future<List<JournalEntry>> Function()? onSeed;
  Future<List<JournalEntry>> Function(Map<String, dynamic>? query)? onGetByUser;

  @override
  Future<List<JournalEntry>> getJournalEntriesByUser({
    Map<String, dynamic>? query,
  }) async {
    capturedQueries.add(query);
    if (onGetByUser != null) {
      return onGetByUser!(query);
    }
    return List<JournalEntry>.from(stored);
  }

  @override
  Future<List<JournalEntry>> seedDemoEntries() async {
    seedCalls++;
    if (onSeed != null) {
      return onSeed!();
    }
    stored = [...seedResult, ...stored];
    return List<JournalEntry>.from(seedResult);
  }

  @override
  Future<JournalSummaryDto> getSummary(
    DateTime startDate,
    DateTime endDate, {
    String? portfolioId,
  }) async =>
      const JournalSummaryDto();

  @override
  Future<JournalAdherenceDto> getAdherence(
    DateTime startDate,
    DateTime endDate, {
    String? portfolioId,
  }) async =>
      const JournalAdherenceDto();

  @override
  Future<void> deleteJournalEntry(String entryId) async {
    stored = stored.where((e) => e.id != entryId).toList();
  }

  @override
  Future<int> bulkDelete(List<String> entryIds) async {
    final ids = entryIds.toSet();
    final before = stored.length;
    stored = stored.where((e) => !ids.contains(e.id)).toList();
    return before - stored.length;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

JournalCubit _buildCubit(_FakeJournalRepository repo) => JournalCubit(
      getJournalEntries: GetJournalEntriesUseCase(repo),
      createJournalEntry: CreateJournalEntryUseCase(repo),
      updateJournalEntry: UpdateJournalEntryUseCase(repo),
      deleteJournalEntry: DeleteJournalEntryUseCase(repo),
      seedDemoJournalEntries: SeedDemoJournalEntriesUseCase(repo),
      repository: repo,
    );

JournalEntry _entry({
  required String id,
  required String title,
  required DateTime entryDate,
  String entryType = 'DAILY',
  bool demo = false,
}) =>
    JournalEntry(
      id: id,
      userId: 'user-1',
      title: title,
      entryDate: entryDate,
      createdAt: entryDate,
      updatedAt: entryDate,
      entryType: entryType,
      journalStatus: 'COMPLETED',
      customFields: demo ? {'demo': true} : const {},
    );

void main() {
  final now = DateTime.now();
  final demoLog = _entry(
    id: 'demo-log',
    title: 'Sample Log Day — how daily notes work',
    entryDate: now,
    entryType: 'DAILY',
    demo: true,
  );
  final demoTrade = _entry(
    id: 'demo-trade',
    title: 'Sample Trade Journal — Pre → Execute → Post',
    entryDate: now.subtract(const Duration(days: 1)),
    entryType: 'TRADE_JOURNAL',
    demo: true,
  );

  test(
      'seeds demo Log Day and Trade Journal on web load with selected portfolio and default date range',
      () async {
    final repo = _FakeJournalRepository()..seedResult = [demoLog, demoTrade];
    final cubit = _buildCubit(repo);
    addTearDown(cubit.close);

    cubit.setPortfolioId('Zerodha', reload: false);
    cubit.setFilters(
      startDate: DateTime(now.year - 1, now.month, now.day),
      endDate: DateTime(now.year, now.month, now.day).add(
        const Duration(days: 1),
      ),
      reload: false,
    );

    await cubit.loadJournalEntries();

    expect(repo.seedCalls, 1);
    expect(repo.capturedQueries.single?['portfolioId'], 'Zerodha');
    expect(cubit.currentEntries.map((e) => e.id), ['demo-log', 'demo-trade']);
  });

  test('seeds demos once even when non-demo entries already exist', () async {
    final realEntry = _entry(
      id: 'real-1',
      title: 'Real trade note',
      entryDate: now.subtract(const Duration(days: 2)),
      entryType: 'TRADE_JOURNAL',
    );
    final repo = _FakeJournalRepository()
      ..stored = [realEntry]
      ..seedResult = [demoLog, demoTrade];
    final cubit = _buildCubit(repo);
    addTearDown(cubit.close);

    cubit.setPortfolioId('Zerodha', reload: false);
    await cubit.loadJournalEntries();

    expect(repo.seedCalls, 1);
    expect(
      cubit.currentEntries.map((e) => e.id),
      ['demo-log', 'demo-trade', 'real-1'],
    );
  });

  test('skips seed-demo when a demo entry is already present', () async {
    final repo = _FakeJournalRepository()..stored = [demoLog, demoTrade];
    final cubit = _buildCubit(repo);
    addTearDown(cubit.close);

    cubit.setPortfolioId('Zerodha', reload: false);
    await cubit.loadJournalEntries();
    await cubit.loadJournalEntries();

    expect(repo.seedCalls, 0);
    expect(cubit.currentEntries.map((e) => e.id), ['demo-log', 'demo-trade']);
  });

  test(
      'attempts seed-demo at most once per session when backend marker returns empty',
      () async {
    final repo = _FakeJournalRepository()..seedResult = [];
    final cubit = _buildCubit(repo);
    addTearDown(cubit.close);

    await cubit.loadJournalEntries();
    await cubit.loadJournalEntries();

    expect(repo.seedCalls, 1);
    expect(cubit.currentEntries, isEmpty);
  });

  test('skips seeding under active search or historical date range, then seeds once cleared',
      () async {
    final repo = _FakeJournalRepository()..seedResult = [demoLog, demoTrade];
    final cubit = _buildCubit(repo);
    addTearDown(cubit.close);

    cubit.setFilters(searchQuery: 'NIFTY', reload: false);
    await cubit.loadJournalEntries();
    expect(repo.seedCalls, 0);

    cubit.setFilters(
      searchQuery: '',
      startDate: DateTime(2024, 1, 1),
      endDate: DateTime(2024, 12, 31),
      reload: false,
    );
    await cubit.loadJournalEntries();
    expect(repo.seedCalls, 0);

    cubit.setFilters(
      startDate: DateTime(now.year - 1, now.month, now.day),
      endDate: DateTime(now.year, now.month, now.day).add(
        const Duration(days: 1),
      ),
      reload: false,
    );
    await cubit.loadJournalEntries();
    expect(repo.seedCalls, 1);
    expect(cubit.currentEntries.map((e) => e.id), ['demo-log', 'demo-trade']);
  });

  test('normalizes "all" portfolio sentinel to null in queries', () async {
    final repo = _FakeJournalRepository()..seedResult = [demoLog, demoTrade];
    final cubit = _buildCubit(repo);
    addTearDown(cubit.close);

    cubit.setPortfolioId('all', reload: false);
    await cubit.loadJournalEntries();

    expect(cubit.portfolioId, isNull);
    expect(repo.capturedQueries.single?.containsKey('portfolioId'), isFalse);
  });

  test('preserves seeded demos when a concurrent portfolio load supersedes the first load',
      () async {
    final seedCompleter = Completer<List<JournalEntry>>();
    final repo = _FakeJournalRepository()
      ..onGetByUser = ((_) async => [])
      ..onSeed = (() => seedCompleter.future);
    final cubit = _buildCubit(repo);
    addTearDown(cubit.close);

    final firstLoad = cubit.loadJournalEntries();
    await Future<void>.delayed(Duration.zero);

    cubit.setPortfolioId('Zerodha', reload: false);
    final secondLoad = cubit.loadJournalEntries();
    await Future<void>.delayed(Duration.zero);

    seedCompleter.complete([demoLog, demoTrade]);
    await Future.wait([firstLoad, secondLoad]);

    expect(repo.seedCalls, 1);
    expect(cubit.currentEntries.map((e) => e.id), ['demo-log', 'demo-trade']);
  });

  test('does not resurrect a deleted demo on reload after delete', () async {
    final repo = _FakeJournalRepository()..seedResult = [demoLog, demoTrade];
    final cubit = _buildCubit(repo);
    addTearDown(cubit.close);

    await cubit.loadJournalEntries();
    expect(cubit.currentEntries, hasLength(2));

    await cubit.removeJournalEntry(demoLog.id);

    expect(cubit.currentEntries.map((e) => e.id), ['demo-trade']);
  });
}
