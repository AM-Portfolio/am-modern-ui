import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:am_design_system/am_design_system.dart';

import 'package:am_common/am_common.dart';
import '../../providers/trade_controller_providers.dart';
import '../../providers/portfolio_overview_providers.dart';
import '../../providers/trade_internal_providers.dart';
import '../../trade_calendar_providers.dart';
import '../components/templates/trade_portfolio_discovery_template.dart';
import '../cubit/trade_controller_cubit.dart';
import '../models/trade_portfolio_view_model.dart';
import '../../internal/data/portfolio_book_merge.dart';
import '../paper/paper_portfolio.dart';
import '../paper/paper_wallet_banner.dart';
import '../../providers/oms_providers.dart';
import 'pages/add_trade_mobile_page.dart';
import 'pages/trade_calendar_analytics_mobile_page.dart';
import 'pages/trade_holdings_dashboard_mobile_page.dart';
import 'journal_mobile_page.dart';
import '../analysis/trade_analysis_page.dart';
import 'package:am_portfolio_ui/features/portfolio/presentation/mobile/widgets/portfolio_form_modal.dart';
import 'package:am_portfolio_ui/features/portfolio/internal/data/dtos/portfolio_update_request_dto.dart';
import 'package:am_portfolio_ui/features/portfolio/internal/domain/entities/portfolio_list.dart';
import 'package:am_portfolio_ui/features/portfolio/providers/accounts_hub_provider.dart';
import 'package:am_portfolio_ui/features/portfolio/providers/portfolio_providers.dart';

/// Trade view types for mobile navigation.
///
/// Indices 0–3 stay aligned with [TradeResponsiveLayout] / web mapping
/// (`addTrade` remains index 3). Journal / analysis (Metrics pill) follow after.
enum MobileTradeViewType {
  portfolios,
  holdings,
  calendar,
  addTrade,
  journal,
  analysis,
}

/// Mobile-specific trade screen with bottom tab navigation
class TradeMobileScreen extends ConsumerStatefulWidget {
  const TradeMobileScreen({
    super.key,
    this.selectedPortfolioId,
    this.selectedPortfolioName,
    this.initialView = MobileTradeViewType.portfolios,
    this.initialTabIndex,
    this.initialJournalTab = 'entries',
    this.onBack,
    this.onTabChanged,
    this.onPortfolioChanged,
    this.onQuickAdd,
  });

  final String? selectedPortfolioId;
  final String? selectedPortfolioName;
  final MobileTradeViewType initialView;

  /// Override initial view via a raw tab index (for cross-layout sync)
  final int? initialTabIndex;

  /// Journal hub sub-tab: `entries` | `playbooks` | `insights` | `weekly`
  final String initialJournalTab;

  final VoidCallback? onBack;

  /// Called when the active view changes (for cross-layout state sync)
  final void Function(int index)? onTabChanged;

  /// Called when a portfolio is selected (for cross-layout state sync)
  final void Function(String id, String name)? onPortfolioChanged;

  /// Sync / more_vert quick actions (Upload, Add Trade, …).
  final ValueChanged<GlobalAddActionKind>? onQuickAdd;

  @override
  ConsumerState<TradeMobileScreen> createState() => _TradeMobileScreenState();
}

class _TradeMobileScreenState extends ConsumerState<TradeMobileScreen> {
  late MobileTradeViewType _selectedView;
  String? _currentPortfolioId;
  String? _currentPortfolioName;

  @override
  void initState() {
    super.initState();
    GlobalAddActionsBus.instance.addListener(_onGlobalAddAction);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onGlobalAddAction());

    // Prefer explicit mobile view; fall back to web-index mapping.
    if (widget.initialView != MobileTradeViewType.portfolios ||
        widget.initialTabIndex == null) {
      _selectedView = widget.initialView;
    } else {
      final index = widget.initialTabIndex!;
      if (index == 9) {
        _selectedView = MobileTradeViewType.addTrade;
      } else if (index == 0) {
        _selectedView = MobileTradeViewType.portfolios;
      } else if (index == 1) {
        _selectedView = MobileTradeViewType.holdings;
      } else if (index == 2) {
        _selectedView = MobileTradeViewType.calendar;
      } else if (index == 4) {
        _selectedView = MobileTradeViewType.journal;
      } else if (index == MobileTradeViewType.analysis.index) {
        _selectedView = MobileTradeViewType.analysis;
      } else {
        _selectedView = widget.selectedPortfolioId != null
            ? MobileTradeViewType.holdings
            : MobileTradeViewType.portfolios;
      }
    }

    _currentPortfolioId = widget.selectedPortfolioId;
    _currentPortfolioName = widget.selectedPortfolioName;

    AppLogger.info(
      'TradeMobileScreen initialized with view: $_selectedView',
      tag: 'TradeMobileScreen',
    );
  }

  @override
  void didUpdateWidget(covariant TradeMobileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialView != oldWidget.initialView &&
        widget.initialView != _selectedView) {
      setState(() => _selectedView = widget.initialView);
    }
    if (widget.selectedPortfolioId != oldWidget.selectedPortfolioId) {
      _currentPortfolioId = widget.selectedPortfolioId;
      _currentPortfolioName = widget.selectedPortfolioName;
    }
  }

  @override
  void dispose() {
    GlobalAddActionsBus.instance.removeListener(_onGlobalAddAction);
    super.dispose();
  }

  void _onGlobalAddAction() {
    if (!mounted) return;
    final bus = GlobalAddActionsBus.instance;
    if (!bus.tryConsume(GlobalAddActionKind.addTrade)) return;
    _onViewChanged(MobileTradeViewType.addTrade);
  }

  void _handleQuickAdd(GlobalAddActionKind kind) {
    if (widget.onQuickAdd != null) {
      widget.onQuickAdd!(kind);
      return;
    }
    GlobalAddActionsBus.instance.request(kind);
    if (kind == GlobalAddActionKind.addTrade) {
      _onViewChanged(MobileTradeViewType.addTrade);
    }
  }

  void _onViewChanged(MobileTradeViewType viewType) {
    // Fall back to inherited selection from context if local state is null.
    final effectiveId = _currentPortfolioId ?? context.selectedPortfolioId;
    if (_currentPortfolioId == null && effectiveId != null) {
      _currentPortfolioId = effectiveId;
      _currentPortfolioName = context.selectedPortfolioName;
    }

    // Don't allow switching to holdings/calendar/addTrade/analysis if no portfolio is selected
    if ((viewType == MobileTradeViewType.holdings ||
            viewType == MobileTradeViewType.calendar ||
            viewType == MobileTradeViewType.addTrade ||
            viewType == MobileTradeViewType.analysis) &&
        effectiveId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a portfolio first'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    setState(() {
      _selectedView = viewType;
    });

    // Notify parent for cross-layout sync
    widget.onTabChanged?.call(viewType.index);

    AppLogger.info(
      'Trade view changed to: $viewType',
      tag: 'TradeMobileScreen',
    );
  }

  void _onPortfolioSelected(String portfolioId, String portfolioName,
      {bool autoSelect = false}) {
    setState(() {
      _currentPortfolioId = portfolioId;
      _currentPortfolioName = portfolioName;
      // Automatically switch to holdings view when portfolio is selected
      if (!autoSelect) _selectedView = MobileTradeViewType.holdings;
    });

    // Notify parent for cross-layout sync
    widget.onPortfolioChanged?.call(portfolioId, portfolioName);
    if (!autoSelect)
      widget.onTabChanged?.call(MobileTradeViewType.holdings.index);

    AppLogger.info(
      'Portfolio selected: $portfolioName ($portfolioId)',
      tag: 'TradeMobileScreen',
    );
  }

  void _leaveAddTrade() {
    setState(() => _selectedView = MobileTradeViewType.holdings);
    widget.onTabChanged?.call(MobileTradeViewType.holdings.index);
  }

  @override
  Widget build(BuildContext context) {
    final portfolios =
        ref.watch(tradePortfoliosStreamProvider).asData?.value ?? const [];
    if (portfolios.isNotEmpty &&
        isDemoBookName(_currentPortfolioName) &&
        portfolios.every((book) => book.id != _currentPortfolioId)) {
      final replacement = portfolios.first;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && isDemoBookName(_currentPortfolioName)) {
          _onPortfolioSelected(replacement.id, replacement.name,
              autoSelect: true);
        }
      });
    }
    final isAddTrade = _selectedView == MobileTradeViewType.addTrade;
    final onSurface = context.colors.textPrimary;
    final accent = ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade;

    return UnifiedSidebarScaffold(
      module: ModuleType.trade,
      title: isAddTrade ? 'Add Trade' : 'Trade',
      showAppBarOnMobile: isAddTrade,
      showMobileMenuButton: false,
      showModuleBottomNavigation: false,
      autoHideMobileTabsOnScroll: true,
      onBackToGlobal: widget.onBack,
      mobilePillTrailing: isAddTrade
          ? null
          : SyncQuickActionsControl(
              accentColor: accent,
              iconColor: onSurface,
              actions: buildGlobalAddMenuActions(_handleQuickAdd),
              showSubtitles: false,
            ),
      // Hide Portfolios/Holdings/Calendar pills on add-trade — one clean top bar.
      items: isAddTrade
          ? const <SecondarySidebarItem>[]
          : [
              SecondarySidebarItem(
                title: 'Portfolios',
                icon: Icons.account_balance_wallet,
                isSelected: _selectedView == MobileTradeViewType.portfolios,
                accentColor: accent,
                onTap: () => _onViewChanged(MobileTradeViewType.portfolios),
              ),
              SecondarySidebarItem(
                title: 'Holdings',
                icon: Icons.dashboard_outlined,
                isSelected: _selectedView == MobileTradeViewType.holdings,
                accentColor: accent,
                onTap: () => _onViewChanged(MobileTradeViewType.holdings),
              ),
              SecondarySidebarItem(
                title: 'Calendar',
                icon: Icons.calendar_today_outlined,
                isSelected: _selectedView == MobileTradeViewType.calendar,
                accentColor: accent,
                onTap: () => _onViewChanged(MobileTradeViewType.calendar),
              ),
              SecondarySidebarItem(
                title: 'Journal',
                icon: Icons.book_outlined,
                isSelected: _selectedView == MobileTradeViewType.journal,
                accentColor: accent,
                onTap: () => _onViewChanged(MobileTradeViewType.journal),
              ),
              if (ref.watch(tradeMetricsMobileEnabledProvider))
                SecondarySidebarItem(
                  title: 'Analysis',
                  icon: Icons.analytics_outlined,
                  isSelected: _selectedView == MobileTradeViewType.analysis,
                  accentColor: accent,
                  onTap: () => _onViewChanged(MobileTradeViewType.analysis),
                ),
            ],
      body: isAddTrade ||
              _selectedView == MobileTradeViewType.journal ||
              (_selectedView == MobileTradeViewType.analysis &&
                  _currentPortfolioId != null &&
                  _currentPortfolioId != 'all')
          ? _buildMainContent(context)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildMobileFamilyPortfolioBar(),
                Expanded(child: _buildMainContent(context)),
              ],
            ),
    );
  }

  /// Household left of portfolio — visible on mobile (sidebar picker is desktop-only).
  Widget _buildMobileFamilyPortfolioBar() {
    return _buildMobileFamilyPortfolioBarContent(padded: true);
  }

  Widget _buildMobileFamilyPortfolioBarContent({required bool padded}) {
    final portfoliosAsync = ref.watch(enrichedTradePortfoliosProvider);
    return portfoliosAsync.when(
      data: (source) {
        final omsCubit = ref.watch(omsCubitProvider).asData?.value;
        final paper = omsCubit?.state.paperWallet;
        final merged = mergePaperWallet(source, paper);
        final picker = _buildFamilyAwareMobilePicker(
          merged,
          showFamilyControl: padded,
        );
        return padded
            ? Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                child: picker,
              )
            : picker;
      },
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
    );
  }

  Widget _buildFamilyAwareMobilePicker(
    List<TradePortfolioViewModel> source, {
    bool showFamilyControl = true,
  }) {
    final hub = ref.watch(accountsHubProvider).asData?.value;
    final familyByPortfolioId = <String, String?>{
      for (final portfolio in hub?.portfolios ?? const [])
        if ((portfolio.portfolioId?.trim().isNotEmpty ?? false))
          portfolio.portfolioId!.trim(): portfolio.familyMemberId,
    };
    final members = <({String id, String name})>[
      for (final m in hub?.familyMembers ?? const [])
        if ((m.id?.trim().isNotEmpty ?? false))
          (
            id: m.id!.trim(),
            name: (m.name?.trim().isNotEmpty ?? false)
                ? m.name!.trim()
                : m.id!.trim(),
          ),
    ];
    final showFamily = showFamilyPortfolioFilter(
      members.map((m) => (id: m.id, name: m.name)),
    );
    final filterKey = ref.watch(familyPortfolioFilterProvider);
    final portfolios =
        _filterTradePortfolios(source, members, filterKey, familyByPortfolioId);

    if (portfolios.isEmpty && !showFamily) return const SizedBox.shrink();

    final currentId = _currentPortfolioId;
    final currentName = portfolios
            .where((p) => p.id == currentId)
            .map((p) => p.name)
            .firstOrNull ??
        _currentPortfolioName;

    final primaryName = hub?.identity?.name?.trim();
    final primaryLabel = (primaryName != null && primaryName.isNotEmpty)
        ? primaryName.split(RegExp(r'\s+')).first
        : 'You';

    return FamilyAwarePortfolioPicker<TradePortfolioViewModel>(
      showFamilyFilter: showFamily && showFamilyControl,
      familyFilterKey: filterKey,
      primaryLabel: primaryLabel,
      members: members,
      onFamilySelected: (key) {
        ref.read(familyPortfolioFilterProvider.notifier).select(key);
        final id = _currentPortfolioId;
        final staysInFamily = id == null ||
            id == 'all' ||
            matchesFamilyPortfolioFilter(
              familyMemberId: portfolios
                  .where((portfolio) => portfolio.id == id)
                  .map((portfolio) => portfolio.familyMemberId)
                  .firstOrNull,
              filterKey: key,
            );
        if (!staysInFamily) {
          _onPortfolioSelected(
              'all',
              allPortfoliosLabel(
                filterKey: key,
                memberName: members
                    .where((member) => member.id == key)
                    .map((member) => member.name)
                    .firstOrNull,
              ));
        }
      },
      layout: FamilyAwarePortfolioPickerLayout.row,
      compact: true,
      currentPortfolioId: currentId,
      currentPortfolioName: currentId == 'all'
          ? allPortfoliosLabel(
              filterKey: filterKey,
              memberName: members
                  .where((member) => member.id == filterKey)
                  .map((member) => member.name)
                  .firstOrNull,
            )
          : currentName,
      portfolios: portfolios,
      onPortfolioSelected: (id, name) {
        if (id == 'all') {
          setState(() {
            _currentPortfolioId = 'all';
            _currentPortfolioName = name;
            _selectedView = MobileTradeViewType.portfolios;
          });
          widget.onPortfolioChanged?.call('all', name);
          widget.onTabChanged?.call(MobileTradeViewType.portfolios.index);
          return;
        }
        _onPortfolioSelected(id, name);
      },
      idExtractor: (p) => p.id,
      nameExtractor: (p) => p.name,
      accentColor: ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade,
    );
  }

  /// Build main content based on selected view
  Widget _buildMainContent(BuildContext context) {
    if (_selectedView == MobileTradeViewType.analysis &&
        !ref.watch(tradeMetricsMobileEnabledProvider)) {
      return _buildPortfoliosView();
    }
    switch (_selectedView) {
      case MobileTradeViewType.portfolios:
        return _buildPortfoliosView();

      case MobileTradeViewType.holdings:
        if (_currentPortfolioId == null) {
          return _buildSelectPortfolioPrompt(MobileTradeViewType.holdings);
        }
        final paper =
            ref.watch(omsCubitProvider).asData?.value.state.paperWallet;
        final holdings = TradeHoldingsDashboardMobilePage(
          portfolioId: _currentPortfolioId!,
        );
        if (paper != null && _currentPortfolioId == paper.portfolioUuid) {
          return Column(
            children: [
              PaperWalletBanner(wallet: paper),
              Expanded(child: holdings),
            ],
          );
        }
        return holdings;

      case MobileTradeViewType.calendar:
        if (_currentPortfolioId == null) {
          return _buildSelectPortfolioPrompt(MobileTradeViewType.calendar);
        }
        return TradeCalendarAnalyticsMobilePage(
          portfolioId: _currentPortfolioId!,
        );

      case MobileTradeViewType.journal:
        return JournalMobilePage(
          portfolioId: _currentPortfolioId,
          embedded: true,
          initialTab: widget.initialJournalTab,
          mobilePortfolioPicker:
              _buildMobileFamilyPortfolioBarContent(padded: false),
        );

      case MobileTradeViewType.analysis:
        if (_currentPortfolioId == null || _currentPortfolioId == 'all') {
          return _buildSelectPortfolioPrompt(MobileTradeViewType.analysis);
        }
        return TradeAnalysisPage(
          portfolioId: _currentPortfolioId!,
          portfolioName: _currentPortfolioName,
          embedded: true,
          mobilePortfolioPicker:
              _buildMobileFamilyPortfolioBarContent(padded: false),
        );

      case MobileTradeViewType.addTrade:
        if (_currentPortfolioId == null || _currentPortfolioId == 'all') {
          return _buildSelectPortfolioPrompt(MobileTradeViewType.addTrade);
        }
        final tradeControllerCubitAsync =
            ref.watch(tradeControllerCubitProvider);

        return tradeControllerCubitAsync.when(
          data: (tradeControllerCubit) =>
              BlocProvider<TradeControllerCubit>.value(
            value: tradeControllerCubit,
            child: AddTradeMobilePage(
              portfolioId: _currentPortfolioId!,
              portfolioName: _currentPortfolioName,
              onTradeAdded: () {
                if (_currentPortfolioId != null) {
                  ref.invalidate(
                    tradeHoldingsStreamProvider(_currentPortfolioId!),
                  );

                  ref
                      .read(
                        tradeCalendarCubitProvider(_currentPortfolioId!).future,
                      )
                      .then(
                        (cubit) => cubit.loadTradeCalendar(
                          portfolioId: _currentPortfolioId!,
                          forceReload: true,
                        ),
                      );
                }
                setState(() => _selectedView = MobileTradeViewType.holdings);
                widget.onTabChanged?.call(MobileTradeViewType.holdings.index);
              },
              onCancel: _leaveAddTrade,
            ),
          ),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stack) => Center(
            child: Text('Error initializing trade controller: $error'),
          ),
        );
    }
  }

  /// Build portfolios view
  Widget _buildPortfoliosView() => Consumer(
        builder: (context, ref, child) {
          final portfoliosAsync = ref.watch(enrichedTradePortfoliosProvider);

          void handleRefresh() {
            ref.invalidate(tradePortfoliosStreamProvider);
            ref.invalidate(enrichedTradePortfoliosProvider);
          }

          return portfoliosAsync.when(
            data: (portfolios) {
              final omsCubit = ref.watch(omsCubitProvider).asData?.value;
              final paper = omsCubit?.state.paperWallet;
              final hub = ref.watch(accountsHubProvider).asData?.value;
              final filterKey = ref.watch(familyPortfolioFilterProvider);
              final members = <({String id, String name})>[
                for (final member in hub?.familyMembers ?? const [])
                  if ((member.id?.trim().isNotEmpty ?? false))
                    (
                      id: member.id!.trim(),
                      name: (member.name?.trim().isNotEmpty ?? false)
                          ? member.name!.trim()
                          : member.id!.trim(),
                    ),
              ];
              final familyByPortfolioId = <String, String?>{
                for (final item in hub?.portfolios ?? const [])
                  if ((item.portfolioId?.trim().isNotEmpty ?? false))
                    item.portfolioId!.trim(): item.familyMemberId,
              };
              final visiblePortfolios = _filterTradePortfolios(
                mergePaperWallet(portfolios, paper),
                members,
                filterKey,
                familyByPortfolioId,
              );
              return TradePortfolioDiscoveryTemplate(
                portfolios: visiblePortfolios,
                isLoading: false,
                hasPaperWallet: paper != null,
                onPortfolioSelected: (portfolio) {
                  _onPortfolioSelected(portfolio.id, portfolio.name);
                },
                onCreatePaperWallet: null,
                onCreatePortfolio: null,
                onEditPortfolio: (portfolio) {
                  if (portfolio.isPaper) return;
                  final portfolioItem = PortfolioItem(
                    portfolioId: portfolio.id,
                    portfolioName: portfolio.name,
                  );
                  PortfolioFormModal.show(
                    context: context,
                    portfolio: portfolioItem,
                    onSubmit: (name, desc) async {
                      final service = ref.read(portfolioServiceProvider).value;
                      if (service == null) {
                        throw Exception('Portfolio service not ready');
                      }

                      final request = PortfolioUpdateRequestDto(
                        name: name,
                        description: desc,
                        currency: 'INR',
                      );
                      await service.updatePortfolio(portfolio.id, request);
                      final repository =
                          ref.read(tradeRepositoryProvider).value;
                      repository?.updateCachedPortfolio(
                          portfolio.id, request.name, request.description);
                    },
                  );
                },
                onDeletePortfolio: (portfolio) async {
                  bool deleteTrades = false;
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (dialogContext) {
                      final colors = dialogContext.colors;
                      final textTheme = Theme.of(dialogContext).textTheme;
                      return StatefulBuilder(
                        builder: (ctx, setDialogState) => AlertDialog(
                          title: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color:
                                      colors.statusError.withValues(alpha: 0.1),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(Icons.delete_outline_rounded,
                                    color: colors.statusError, size: 20),
                              ),
                              const SizedBox(width: 12),
                              const Text('Delete Portfolio'),
                            ],
                          ),
                          content: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Are you sure you want to delete "${portfolio.name}"?',
                                style: textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'This action cannot be undone.',
                                style: textTheme.bodySmall?.copyWith(
                                  color: colors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 16),
                              CheckboxListTile(
                                value: deleteTrades,
                                onChanged: (v) => setDialogState(
                                    () => deleteTrades = v ?? false),
                                title: Text(
                                  'Also delete all associated trades',
                                  style: textTheme.bodyMedium,
                                ),
                                subtitle: Text(
                                  'If unchecked, trades remain in the database but will be unassigned.',
                                  style: textTheme.bodySmall,
                                ),
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                                activeColor: colors.statusError,
                                contentPadding: EdgeInsets.zero,
                                visualDensity: VisualDensity.compact,
                              ),
                            ],
                          ),
                          actions: [
                            AppButton(
                              text: 'Cancel',
                              type: AppButtonType.text,
                              textColor: colors.textSecondary,
                              height: 40,
                              onPressed: () => Navigator.of(ctx).pop(false),
                            ),
                            AppButton(
                              text: 'Delete',
                              icon: Icons.delete_rounded,
                              type: AppButtonType.primary,
                              backgroundColor: colors.statusError,
                              textColor: colors.actionPrimaryFg,
                              height: 40,
                              onPressed: () => Navigator.of(ctx).pop(true),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                  if (confirm == true && mounted) {
                    try {
                      final service =
                          await ref.read(portfolioServiceProvider.future);
                      if (!mounted) return;
                      await service.deletePortfolio(
                        portfolio.id,
                        deleteTrades: deleteTrades,
                      );
                      if (mounted) {
                        final repository =
                            ref.read(tradeRepositoryProvider).value;
                        repository?.removeCachedPortfolio(portfolio.id);
                        // Trade deletion is completed locally before the portfolio
                        // service consumes its Kafka delete event. Re-fetch after that
                        // propagation window to avoid restoring a stale source card.
                        Future<void>.delayed(const Duration(seconds: 2), () {
                          if (mounted) handleRefresh();
                        });
                        if (_currentPortfolioId == portfolio.id) {
                          setState(() {
                            _currentPortfolioId = null;
                            _currentPortfolioName = null;
                          });
                          widget.onPortfolioChanged?.call('', '');
                        }
                        handleRefresh();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('Portfolio deleted successfully')),
                        );
                      }
                    } catch (e) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Failed to delete portfolio: $e'),
                            backgroundColor: context.colors.statusError,
                          ),
                        );
                      }
                    }
                  }
                },
                onRefresh: handleRefresh,
                isWebView: false,
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, stack) => TradePortfolioDiscoveryTemplate(
              portfolios: const <TradePortfolioViewModel>[],
              isLoading: false,
              errorMessage: error.toString(),
              onPortfolioSelected: (_) {},
              onRefresh: handleRefresh,
              isWebView: false,
            ),
          );
        },
      );

  List<TradePortfolioViewModel> _filterTradePortfolios(
    List<TradePortfolioViewModel> source,
    List<({String id, String name})> members,
    String filterKey,
    Map<String, String?> familyByPortfolioId,
  ) {
    final memberNames = {for (final member in members) member.id: member.name};
    final enriched = source.map((portfolio) {
      final candidateId =
          (portfolio.familyMemberId ?? familyByPortfolioId[portfolio.id])
              ?.trim();
      final valid = candidateId != null && memberNames.containsKey(candidateId);
      return portfolio.copyWith(
        clearFamilyMember: !valid,
        familyMemberId: valid ? candidateId : null,
        familyMemberName: valid
            ? ((portfolio.familyMemberName?.trim().isNotEmpty ?? false)
                ? portfolio.familyMemberName!.trim()
                : memberNames[candidateId])
            : null,
      );
    }).toList();
    return applyFamilyPortfolioFilter<TradePortfolioViewModel>(
      items: enriched,
      filterKey: filterKey,
      showFamilyUi: members.isNotEmpty,
      familyMemberIdOf: (portfolio) => portfolio.familyMemberId,
      familyMemberNameOf: (portfolio) => portfolio.familyMemberName,
      baseNameOf: (portfolio) => portfolio.name,
      copyWithName: (portfolio, name) => portfolio.copyWith(name: name),
      alwaysKeep: (portfolio) => portfolio.id == 'all',
    );
  }

  /// Build prompt to select a portfolio
  Widget _buildSelectPortfolioPrompt(MobileTradeViewType viewType) {
    final colors = context.colors;
    final accent = ModuleColorProvider.maybeOf(context) ?? ModuleColors.trade;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              switch (viewType) {
                MobileTradeViewType.holdings => Icons.dashboard_outlined,
                MobileTradeViewType.analysis => Icons.analytics_outlined,
                _ => Icons.calendar_today_outlined,
              },
              size: 80,
              color: accent.withValues(alpha: 0.3),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'No Portfolio Selected',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.sm + AppSpacing.xs),
            Text(
              switch (viewType) {
                MobileTradeViewType.holdings =>
                  'Select a portfolio from the Portfolios tab to view detailed holdings and analytics',
                MobileTradeViewType.analysis =>
                  'Select a portfolio from the Portfolios tab to view metrics and analysis',
                _ =>
                  'Select a portfolio from the Portfolios tab to explore calendar analytics and trade events',
              },
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colors.textSecondary,
                  ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xl),
            AppButton(
              text: 'Browse Portfolios',
              icon: Icons.account_balance_wallet_outlined,
              type: AppButtonType.primary,
              backgroundColor: accent,
              textColor: colors.actionPrimaryFg,
              height: 42,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
              ),
              onPressed: () {
                setState(() {
                  _selectedView = MobileTradeViewType.portfolios;
                });
              },
            ),
          ],
        ),
      ),
    );
  }
}
