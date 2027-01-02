import 'package:am_dashboard_ui/presentation/layout/dashboard_layout_provider.dart';
import 'package:am_dashboard_ui/presentation/layout/dashboard_layout_renderer.dart';
import 'package:am_dashboard_ui/presentation/providers/dashboard_paper_wallet_provider.dart';
import 'package:am_dashboard_ui/presentation/providers/dashboard_portfolio_list_provider.dart';
import 'package:am_dashboard_ui/presentation/providers/dashboard_portfolio_scope.dart';
import 'package:am_dashboard_ui/presentation/providers/dashboard_provider.dart';
import 'package:am_dashboard_ui/presentation/providers/dashboard_timeframe_provider.dart';
import 'package:am_dashboard_ui/presentation/providers/has_demo_portfolio_provider.dart';
import 'package:am_dashboard_ui/presentation/widgets/dashboard_paper_summary_view.dart';
import 'package:am_dashboard_ui/presentation/widgets/dashboard_portfolio_selector.dart';
import 'package:am_dashboard_ui/presentation/widgets/dashboard_toolbar.dart';
import 'package:am_common/am_common.dart';
import 'package:am_design_system/am_design_system.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

bool _dashboardDataMarkedMobile = false;

/// Pixel-perfect Lumina mobile dashboard screen with Glassmorphism and Dark Theme.
class DashboardMobileScreen extends ConsumerStatefulWidget {
  final String userId;
  final VoidCallback? onOpenDocIntel;
  final VoidCallback? onOpenPaper;
  final VoidCallback? onOpenUsers;
  final ValueChanged<GlobalAddActionKind>? onQuickAdd;
  final VoidCallback? onProfileTap;
  final Widget? profileLeading;
  final String brandLabel;

  const DashboardMobileScreen({
    super.key,
    required this.userId,
    this.onOpenDocIntel,
    this.onOpenPaper,
    this.onOpenUsers,
    this.onQuickAdd,
    this.onProfileTap,
    this.profileLeading,
    this.brandLabel = 'AM Investment',
  });

  @override
  ConsumerState<DashboardMobileScreen> createState() =>
      _DashboardMobileScreenState();
}

class _DashboardMobileScreenState extends ConsumerState<DashboardMobileScreen> {
  late final PageController _pageController;
  bool _searchOpen = false;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _listenDashboardFirstData(WidgetRef ref, String tfCode) {
    void markIfReady(AsyncValue<dynamic> next) {
      if (!_dashboardDataMarkedMobile && next.hasValue) {
        _dashboardDataMarkedMobile = true;
        BootTrace.instance.mark('dashboard_first_data');
      }
    }

    ref.listen(
      dashboardStreamProvider(widget.userId),
      (_, next) => markIfReady(next),
    );
    ref.listen(
      moversStreamProvider(widget.userId, timeFrame: tfCode),
      (_, next) => markIfReady(next),
    );
    ref.listen(
      recentActivityProvider(widget.userId, page: 0, size: 10),
      (_, next) => markIfReady(next),
    );
    ref.listen(
      portfolioOverviewsProvider(widget.userId),
      (_, next) => markIfReady(next),
    );
  }

  Widget _buildStickyHeader({required Color onSurface}) {
    final scope = MobileSearchScope.maybeOf(context);
    final shellHandlesSearch = scope?.liveSearch != null;
    if (_searchOpen && !shellHandlesSearch) {
      return MobileInlineSearchField(
        items: MobileSearchScope.itemsOf(context),
        onClose: () {
          MobileSearchScope.setOpen(context, false);
          setState(() => _searchOpen = false);
        },
      );
    }

    return DashboardToolbar(
      userId: widget.userId,
      onSurface: onSurface,
      brandLabel: widget.brandLabel,
      profileLeading: widget.profileLeading,
      onProfileTap: widget.onProfileTap,
      onOpenPaper: widget.onOpenPaper,
      onOpenUsers: widget.onOpenUsers,
      onQuickAdd: widget.onQuickAdd,
      onSearch: () {
        if (MobileSearchScope.tryOpenGlobalSearch(context)) return;
        MobileSearchScope.setOpen(context, true);
        setState(() => _searchOpen = true);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final userId = widget.userId;
    ref.watch(dashboardStreamingSessionProvider(userId));
    ref.listen(appTimeFrameProvider, (previous, next) {
      if (previous != next) {
        onDashboardTimeFrameChanged(ref, userId, next);
      }
    });
    final timeFrame = ref.watch(appTimeFrameProvider);
    final tfCode = timeFrame.code;

    final layout = ref.watch(dashboardLayoutProvider);

    final selectedPortfolioId = context.selectedPortfolioId ??
        ref.watch(dashboardPortfolioScopeProvider);
    final paperWallet = ref.watch(dashboardPaperWalletProvider).asData?.value;
    final paperPortfolioIds = (ref
                .watch(dashboardPortfolioChoicesProvider)
                .asData
                ?.value ??
            const <DashboardPortfolioChoice>[])
        .where((c) => c.isPaper)
        .map((c) => c.id);
    final isPaperSelected = isPaperDashboardSelection(
      selectedPortfolioId: selectedPortfolioId,
      paperWallet: paperWallet,
      paperPortfolioIds: paperPortfolioIds,
    );

    if (!isPaperSelected) {
      ref.watch(dashboardParallelKickoffProvider(userId, timeFrame: tfCode));
      _listenDashboardFirstData(ref, tfCode);
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bgColor = Theme.of(context).colorScheme.surface;
    final onSurface = Theme.of(context).colorScheme.onSurface;

    Future<void> refresh() async {
      if (isPaperSelected) {
        ref.invalidate(dashboardPaperWalletProvider);
        if (paperWallet != null && paperWallet.walletId.isNotEmpty) {
          ref.invalidate(dashboardPaperPositionsProvider(paperWallet.walletId));
        }
        return;
      }
      retryDashboardSummary(ref, userId);
      ref.invalidate(accountsHubProvider(userId));
      ref.invalidate(portfolioOverviewsProvider(userId));
      ref.invalidate(dashboardPortfolioListRawProvider);
      ref.invalidate(hasDemoPortfolioProvider);
      ref.invalidate(dashboardPortfolioChoicesProvider);
    }

    return Scaffold(
      backgroundColor: bgColor,
      body: Stack(
        children: [
          if (isDark) ...[
            Positioned(
              top: -100,
              left: -100,
              child: Container(
                width: 300,
                height: 300,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      context.colors.actionPrimaryBg.withValues(alpha: 0.15),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: -50,
              right: -50,
              child: Container(
                width: 400,
                height: 400,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      context.colors.actionPrimaryBg.withValues(alpha: 0.1),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ],
          SafeArea(
            child: Column(
              children: [
                // Sticky top: Sync / paper / timeframe
                _buildStickyHeader(onSurface: onSurface),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: refresh,
                    color: ModuleColors.dashboard,
                    backgroundColor: context.colors.surface,
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: BouncingScrollPhysics(),
                      ),
                      padding: EdgeInsets.fromLTRB(
                        16,
                        8,
                        16,
                        PlatformConstants.globalBottomNavReserve(context) + 16,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (isPaperSelected)
                            DashboardPaperSummaryView(
                              onOpenPaper: widget.onOpenPaper,
                              compact: true,
                            )
                          else
                            DashboardLayoutRenderer(
                              userId: userId,
                              layout: layout,
                              timeFrameCode: tfCode,
                              onOpenDocIntel: widget.onOpenDocIntel,
                              onOpenPaper: widget.onOpenPaper,
                              onOpenUsers: widget.onOpenUsers,
                              compactBreakpoint: 99999,
                              chartHeight: 350,
                              mobileChartHeight: 350,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
