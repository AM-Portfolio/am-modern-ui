import 'dart:async';

import 'package:am_common/am_common.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../journal_providers.dart';
import '../analysis/widgets/analysis_shared_widgets.dart';
import '../cubit/journal/journal_cubit.dart';
import '../cubit/journal/journal_state.dart';
import '../journal/models/journal_folder_filter.dart';
import '../journal/pages/journal_insights_page.dart';
import '../journal/pages/weekly_review_page.dart';
import '../journal_template/pages/template_browser_mobile_page.dart';
import '../../internal/domain/entities/journal_entry.dart';
import 'journal/pages/journal_log_day_mobile_page.dart';
import 'journal/pages/journal_trade_workflow_mobile_page.dart';

enum _JournalMobileTab { entries, playbooks, insights, weekly }

_JournalMobileTab _journalMobileTabFromSlug(String slug) =>
    switch (slug.toLowerCase()) {
      'playbooks' || 'templates' => _JournalMobileTab.playbooks,
      'insights' => _JournalMobileTab.insights,
      'weekly' => _JournalMobileTab.weekly,
      _ => _JournalMobileTab.entries,
    };

/// Journal hub (mobile): Entries | Playbooks | Insights (| Weekly when flagged).
///
/// Log day / Trade journal open **inline** on Entries (list disappears); no new route.
class JournalMobilePage extends ConsumerStatefulWidget {
  const JournalMobilePage({
    super.key,
    this.portfolioId,
    this.embedded = false,
    this.initialTab = 'entries',
    this.mobilePortfolioPicker,
  });

  final String? portfolioId;
  final bool embedded;

  /// `entries` | `playbooks` | `insights` | `weekly` (also accepts `templates` → playbooks)
  final String initialTab;
  final Widget? mobilePortfolioPicker;

  @override
  ConsumerState<JournalMobilePage> createState() => _JournalMobilePageState();
}

class _JournalMobilePageState extends ConsumerState<JournalMobilePage> {
  bool _showFab = true;
  Timer? _fabHideTimer;
  late _JournalMobileTab _tab;

  /// `false` Log day, `true` Trade journal — always one highlighted (web parity).
  bool _createTradeMode = true;

  /// Inline composer on Entries (replaces the list — no Navigator.push).
  bool _composerOpen = false;
  bool _composerIsTrade = true;
  JournalEntry? _composerEntry;
  int _composerNonce = 0;

  final _playbooksKey = GlobalKey<TemplateBrowserMobilePageState>();
  final _logComposerKey = GlobalKey<JournalLogDayMobilePageState>();
  final _tradeComposerKey = GlobalKey<JournalTradeWorkflowMobilePageState>();

  @override
  void initState() {
    super.initState();
    _tab = _journalMobileTabFromSlug(widget.initialTab);
    _resetFabHideTimer();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final cubit = await ref.read(journalCubitProvider.future);
      if (!mounted) return;
      cubit.setPortfolioId(widget.portfolioId, reload: false);
      cubit.loadJournalEntries();
      JournalSearchBridge.bind(
        applySearchQuery: (q) {
          if (!mounted) return;
          cubit.setFilters(searchQuery: q);
        },
      );
    });
  }

  @override
  void didUpdateWidget(covariant JournalMobilePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab) {
      final next = _journalMobileTabFromSlug(widget.initialTab);
      if (next != _tab) setState(() => _tab = next);
    }
    if (widget.portfolioId != oldWidget.portfolioId) {
      ref.read(journalCubitProvider.future).then((cubit) {
        if (!mounted) return;
        cubit.setPortfolioId(widget.portfolioId, reload: true);
      });
    }
  }

  void _resetFabHideTimer() {
    if (!_showFab) setState(() => _showFab = true);
    _fabHideTimer?.cancel();
    _fabHideTimer = Timer(const Duration(seconds: 5), () {
      if (mounted && _showFab) setState(() => _showFab = false);
    });
  }

  @override
  void dispose() {
    _fabHideTimer?.cancel();
    JournalSearchBridge.unbind();
    super.dispose();
  }

  Future<void> _openComposer({
    required bool trade,
    JournalEntry? entry,
  }) async {
    // Tap the already-open mode (new create) → flush draft then return to list.
    if (_composerOpen &&
        _composerIsTrade == trade &&
        entry == null &&
        _composerEntry == null) {
      final leave = await _confirmLeaveComposer();
      if (!leave || !mounted) return;
      final cubit = await ref.read(journalCubitProvider.future);
      if (!mounted) return;
      await _closeComposer(cubit: cubit, reload: true);
      return;
    }

    setState(() {
      _tab = _JournalMobileTab.entries;
      _createTradeMode = trade;
      _composerIsTrade = trade;
      _composerEntry = entry;
      _composerOpen = true;
      _composerNonce++;
      _showFab = false;
    });
  }

  /// Flushes autosave draft, then allows leave. Empty composers leave cleanly.
  Future<bool> _confirmLeaveComposer() async {
    if (!_composerOpen) return true;
    if (_composerIsTrade) {
      return _tradeComposerKey.currentState?.confirmLeaveIfUnsaved() ?? true;
    }
    return _logComposerKey.currentState?.confirmLeaveIfUnsaved() ?? true;
  }

  Future<void> _closeComposer({
    required JournalCubit cubit,
    required bool reload,
  }) async {
    setState(() {
      _composerOpen = false;
      _composerEntry = null;
      _showFab = true;
    });
    if (reload) await cubit.loadJournalEntries();
  }

  String _tabLabel(_JournalMobileTab tab) => switch (tab) {
        _JournalMobileTab.entries => 'Entries',
        _JournalMobileTab.playbooks => 'Playbooks',
        _JournalMobileTab.insights => 'Insights',
        _JournalMobileTab.weekly => 'Weekly',
      };

  bool get _weeklyReviewEnabled =>
      ref.watch(journalWeeklyReviewEnabledProvider);

  List<_JournalMobileTab> get _visibleTabs => [
        _JournalMobileTab.entries,
        _JournalMobileTab.playbooks,
        _JournalMobileTab.insights,
        if (_weeklyReviewEnabled) _JournalMobileTab.weekly,
      ];

  _JournalMobileTab get _activeTab =>
      (_tab == _JournalMobileTab.weekly && !_weeklyReviewEnabled)
          ? _JournalMobileTab.entries
          : _tab;

  @override
  Widget build(BuildContext context) {
    final cubitAsync = ref.watch(journalCubitProvider);

    return cubitAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => Center(child: Text('Error: $error')),
      data: (cubit) => BlocProvider.value(
        value: cubit,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) {
            if (!_composerOpen) _resetFabHideTimer();
          },
          onPointerMove: (_) {
            if (!_composerOpen) _resetFabHideTimer();
          },
          child: _buildShell(context, cubit),
        ),
      ),
    );
  }

  Color _contrastOn(Color background, Color preferredFg) {
    final bgBrightness = ThemeData.estimateBrightnessForColor(background);
    if (ThemeData.estimateBrightnessForColor(preferredFg) != bgBrightness) {
      return preferredFg;
    }
    return bgBrightness == Brightness.dark ? Colors.white : Colors.black87;
  }

  Widget _buildShell(BuildContext context, JournalCubit cubit) {
    final accent =
        ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade;
    final onAccent = _contrastOn(accent, context.colors.actionPrimaryFg);
    final showFab = _activeTab == _JournalMobileTab.entries && !_composerOpen;
    // Tabs + Log day | Trade journal stay on screen; form/list swaps beneath.
    final content = AnalysisAmbientBackdrop(
      accent: accent,
      child: Column(
        children: [
          _buildSubnav(context, cubit, onAccent: onAccent),
          Expanded(child: _buildTabBody(cubit)),
        ],
      ),
    );

    final fab = showFab
        ? AnimatedScale(
            duration: const Duration(milliseconds: 400),
            scale: _showFab ? 1.0 : 0.0,
            child: FloatingActionButton.extended(
              onPressed: () => _openComposer(trade: _createTradeMode),
              backgroundColor: accent,
              foregroundColor: onAccent,
              icon: Icon(
                _createTradeMode
                    ? Icons.candlestick_chart_outlined
                    : Icons.add_rounded,
              ),
              label: Text(_createTradeMode ? 'Trade journal' : 'Log day'),
            ),
          )
        : null;

    if (widget.embedded) {
      final navReserve = PlatformConstants.globalBottomNavReserve(context);
      return Stack(
        children: [
          content,
          if (fab != null)
            ValueListenableBuilder<double>(
              valueListenable: GlobalBottomNavVisibility.factor,
              builder: (context, navFactor, _) {
                final t = navFactor.clamp(0.0, 1.0);
                final fabBottom = AppSpacing.sm + (navReserve * t);
                return Positioned(
                  right: AppSpacing.md,
                  bottom: fabBottom,
                  child: fab,
                );
              },
            ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Trade Journal')),
      floatingActionButton: fab,
      body: content,
    );
  }

  Widget _buildSubnav(
    BuildContext context,
    JournalCubit cubit, {
    required Color onAccent,
  }) {
    final accent =
        ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade;

    Future<void> onTabTap(_JournalMobileTab tab) async {
      if (tab == _activeTab) return;
      if (_composerOpen && tab != _JournalMobileTab.entries) {
        final leave = await _confirmLeaveComposer();
        if (!leave || !mounted) return;
        // Draft already flushed; keep list current when leaving Entries.
        unawaited(cubit.loadJournalEntries());
      }
      if (_activeTab == _JournalMobileTab.playbooks &&
          (_playbooksKey.currentState?.isUsingTemplateInline ?? false)) {
        final leave =
            await _playbooksKey.currentState!.confirmLeaveInlineUse();
        if (!leave || !mounted) return;
      }
      setState(() {
        _tab = tab;
        if (tab != _JournalMobileTab.entries && _composerOpen) {
          _composerOpen = false;
          _composerEntry = null;
          _showFab = true;
        }
      });
      if (tab == _JournalMobileTab.entries) {
        cubit.setFilters(status: 'ALL', reload: true);
      }
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: AnalysisGlassSurface(
        padding: const EdgeInsets.all(AppSpacing.sm),
        borderRadius: AppRadii.card,
        accentTint: accent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final pickerWidth =
                    (constraints.maxWidth * 0.32).clamp(94.0, 114.0);
                return Row(
                  children: [
                    if (widget.mobilePortfolioPicker != null) ...[
                      SizedBox(
                        width: pickerWidth,
                        child: widget.mobilePortfolioPicker,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                    ],
                    Expanded(
                      child: SizedBox(
                        height: 36,
                        child: AnalysisGlassSurface(
                          isNested: true,
                          borderRadius: AppRadii.chip,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 3,
                            vertical: 2,
                          ),
                          child: Center(
                            widthFactor: 1,
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (var i = 0;
                                      i < _visibleTabs.length;
                                      i++) ...[
                                    if (i > 0)
                                      const SizedBox(width: AppSpacing.xs),
                                    AmToggleChip(
                                      label: _tabLabel(_visibleTabs[i]),
                                      selected: _activeTab == _visibleTabs[i],
                                      compact: true,
                                      filled: true,
                                      accentColor: accent,
                                      borderRadius: AppRadii.chip,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        horizontal: AppSpacing.sm + 3,
                                        vertical: 5,
                                      ),
                                      onTap: () => onTabTap(_visibleTabs[i]),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            if (_activeTab == _JournalMobileTab.entries) ...[
              const SizedBox(height: AppSpacing.sm + 2),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      text: 'Log day',
                      icon: Icons.add_rounded,
                      height: 40,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                      ),
                      type: !_createTradeMode
                          ? AppButtonType.primary
                          : AppButtonType.secondary,
                      isOutlined: _createTradeMode,
                      backgroundColor: !_createTradeMode ? accent : null,
                      textColor: !_createTradeMode ? onAccent : accent,
                      onPressed: () => _openComposer(trade: false),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: AppButton(
                      text: 'Trade journal',
                      icon: Icons.candlestick_chart_outlined,
                      height: 40,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                      ),
                      type: _createTradeMode
                          ? AppButtonType.primary
                          : AppButtonType.secondary,
                      isOutlined: !_createTradeMode,
                      backgroundColor: _createTradeMode ? accent : null,
                      textColor: _createTradeMode ? onAccent : accent,
                      onPressed: () => _openComposer(trade: true),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTabBody(JournalCubit cubit) {
    return IndexedStack(
      index: _activeTab.index,
      children: [
        // Entries: list OR form directly under the Log day | Trade journal toggle.
        _composerOpen ? _buildInlineComposer(cubit) : _buildEntries(cubit),
        TemplateBrowserMobilePage(
          key: _playbooksKey,
          embedded: true,
          onTemplateSelected: (_) async {
            await cubit.loadJournalEntries();
            if (!mounted) return;
            await _openComposer(trade: true);
            if (!mounted) return;
            final snackAccent =
                ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade;
            final snackFg = _contrastOn(
              snackAccent,
              context.colors.actionPrimaryFg,
            );
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Playbook applied — continue below',
                  style: TextStyle(color: snackFg),
                ),
                backgroundColor: snackAccent,
              ),
            );
          },
        ),
        JournalInsightsPage(journalCubit: cubit),
        WeeklyReviewPage(journalCubit: cubit),
      ],
    );
  }

  Future<void> _confirmDeleteEntry(
    JournalCubit cubit,
    JournalEntry entry,
    bool isTrade,
  ) async {
    final title = entry.title.trim().isNotEmpty
        ? entry.title.trim()
        : (entry.symbol?.trim().isNotEmpty == true
            ? entry.symbol!.trim()
            : 'Untitled');
    final kind = isTrade ? 'Trade journal' : 'Log';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final colors = ctx.colors;
        return AlertDialog(
          backgroundColor: colors.cardSurface,
          title: Text('Delete $kind?'),
          content: Text('“$title” will be permanently removed.'),
          actions: [
            AppButton(
              text: 'Cancel',
              type: AppButtonType.text,
              textColor: colors.textSecondary,
              onPressed: () => Navigator.pop(ctx, false),
            ),
            AppButton(
              text: 'Delete',
              backgroundColor: colors.statusError,
              textColor: _contrastOn(
                colors.statusError,
                colors.actionPrimaryFg,
              ),
              onPressed: () => Navigator.pop(ctx, true),
            ),
          ],
        );
      },
    );
    if (ok != true || !mounted) return;
    await cubit.removeJournalEntry(entry.id);
  }

  /// Form only — no second page chrome. Toggle above stays from [_buildSubnav].
  Widget _buildInlineComposer(JournalCubit cubit) {
    return KeyedSubtree(
      key: ValueKey('composer-$_composerNonce-$_composerIsTrade'),
      child: _composerIsTrade
          ? JournalTradeWorkflowMobilePage(
              key: _tradeComposerKey,
              journalCubit: cubit,
              portfolioId: widget.portfolioId,
              initialEntry: _composerEntry,
              embedded: true,
              initialReadOnly: _composerEntry != null &&
                  JournalFolderFilter.isCompletedTradeJournal(_composerEntry!),
              onDone: () => _closeComposer(cubit: cubit, reload: true),
              onCancel: () async {
                final leave = await _confirmLeaveComposer();
                if (!leave || !mounted) return;
                await _closeComposer(cubit: cubit, reload: true);
              },
            )
          : JournalLogDayMobilePage(
              key: _logComposerKey,
              journalCubit: cubit,
              portfolioId: widget.portfolioId,
              initialEntry: _composerEntry,
              embedded: true,
              onDone: () => _closeComposer(cubit: cubit, reload: true),
              onCancel: () async {
                final leave = await _confirmLeaveComposer();
                if (!leave || !mounted) return;
                await _closeComposer(cubit: cubit, reload: true);
              },
            ),
    );
  }

  Widget _buildEntries(JournalCubit cubit) {
    final colors = context.colors;
    return BlocBuilder<JournalCubit, JournalState>(
      builder: (context, state) => state.when(
        initial: () => const SizedBox.shrink(),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (message) => Center(child: Text('Error: $message')),
        success: (_) => const Center(child: CircularProgressIndicator()),
        loaded: (entries, summary, adherence, status, folder, tags, q, setup) {
          if (entries.isEmpty) {
            return _EmptyMobileEntries(
              onOpenTemplates: () {
                setState(() => _tab = _JournalMobileTab.playbooks);
              },
            );
          }
          final bottomPad =
              PlatformConstants.globalBottomNavReserve(context) + 72;
          return ListView.separated(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.md,
              bottomPad,
            ),
            itemCount: entries.length,
            separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
            itemBuilder: (context, index) {
              final entry = entries[index];
              final isTrade =
                  JournalFolderFilter.shouldOpenTradeWorkflow(entry);
              final title = (entry.title.trim().isNotEmpty)
                  ? entry.title
                  : (entry.symbol?.trim().isNotEmpty == true
                      ? entry.symbol!
                      : 'Untitled');
              final subtitle = entry.postTradeReview?.lessonLearned ??
                  entry.setup ??
                  entry.content;
              final locale = Localizations.localeOf(context).toString();
              final dateLabel =
                  DateFormat('MMM d, yyyy', locale).format(entry.entryDate);
              final status = (entry.journalStatus ?? '').trim();

              return Material(
                color: Colors.transparent,
                borderRadius: AppRadii.card,
                child: InkWell(
                  borderRadius: AppRadii.card,
                  onTap: () => _openComposer(trade: isTrade, entry: entry),
                  child: AnalysisGlassSurface(
                    borderRadius: AppRadii.card,
                    accentTint: isTrade
                        ? (ModuleColorProvider.maybeOf(context) ??
                            ModuleColors.trade)
                        : null,
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.sm + AppSpacing.xs,
                      AppSpacing.xs,
                      AppSpacing.sm + AppSpacing.xs,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: colors.textPrimary,
                                    ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Wrap(
                                spacing: AppSpacing.xs,
                                runSpacing: AppSpacing.xs,
                                children: [
                                  _EntryTypeChip(
                                    label: isTrade ? 'Trade journal' : 'Log',
                                    trade: isTrade,
                                  ),
                                  if (_isDemoJournalEntry(entry))
                                    const _EntryTypeChip(
                                      label: 'Demo',
                                      trade: false,
                                      info: true,
                                    ),
                                  if (_draftStatusLabel(status) != null)
                                    _EntryTypeChip(
                                      label: _draftStatusLabel(status)!,
                                      trade: false,
                                      muted: true,
                                    ),
                                ],
                              ),
                              if (subtitle != null &&
                                  subtitle.trim().isNotEmpty) ...[
                                const SizedBox(height: AppSpacing.xs),
                                Text(
                                  subtitle.trim(),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(color: colors.textSecondary),
                                ),
                              ],
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                dateLabel,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(color: colors.textTertiary),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Delete',
                          icon: Icon(
                            Icons.delete_outline,
                            color: colors.textSecondary,
                          ),
                          onPressed: () =>
                              _confirmDeleteEntry(cubit, entry, isTrade),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

bool _isDemoJournalEntry(JournalEntry entry) {
  final raw = entry.customFields['demo'];
  return raw == true || raw?.toString().toLowerCase() == 'true';
}

String? _draftStatusLabel(String rawStatus) {
  final status = rawStatus.trim().toUpperCase();
  if (status == 'DRAFT' || status == 'PLANNED') return 'Draft';
  if (status == 'OPEN') return 'Open';
  return null;
}

class _EntryTypeChip extends StatelessWidget {
  const _EntryTypeChip({
    required this.label,
    required this.trade,
    this.muted = false,
    this.info = false,
  });

  final String label;
  final bool trade;
  final bool muted;
  final bool info;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent =
        ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade;
    final Color bg;
    final Color fg;
    if (info) {
      bg = colors.statusInfo.withValues(alpha: 0.16);
      fg = colors.statusInfo;
    } else if (muted) {
      bg = colors.border.withValues(alpha: 0.25);
      fg = colors.textSecondary;
    } else if (trade) {
      bg = accent.withValues(alpha: 0.14);
      fg = accent;
    } else {
      bg = colors.statusNeutral.withValues(alpha: 0.18);
      fg = colors.textSecondary;
    }
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm - AppSpacing.xxs,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: AppRadii.chip,
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: fg,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

class _EmptyMobileEntries extends StatelessWidget {
  const _EmptyMobileEntries({
    required this.onOpenTemplates,
  });

  final VoidCallback onOpenTemplates;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: AnalysisGlassSurface(
            accentTint: accent,
            glow: true,
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                    border: Border.all(color: accent.withValues(alpha: 0.28)),
                  ),
                  child: Icon(
                    Icons.menu_book_outlined,
                    size: 28,
                    color: accent,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'No journal entries yet',
                  style: context.text.sectionTitle(compact: true).copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.textPrimary,
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Start with a Log day note, a Trade journal, or pick a template.',
                  textAlign: TextAlign.center,
                  style: context.text.bodyMuted(compact: true).copyWith(
                        color: colors.textSecondary,
                      ),
                ),
                const SizedBox(height: AppSpacing.lg),
                AppButton(
                  text: 'Browse Templates',
                  icon: Icons.description_outlined,
                  type: AppButtonType.primary,
                  backgroundColor: accent,
                  textColor: colors.actionPrimaryFg,
                  height: 40,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                  ),
                  onPressed: onOpenTemplates,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
