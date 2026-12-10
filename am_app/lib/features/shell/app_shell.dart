import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:am_auth_ui/am_auth_ui.dart';
import 'package:get_it/get_it.dart';
import 'package:am_common/am_common.dart' as common;
import 'package:am_library/am_library.dart';
import 'package:am_subscription_ui/am_subscription_ui.dart' as am_sub;
import 'package:am_user_ui/am_user_ui.dart' as user_ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/navigation/cross_module_section_sequence.dart';
import '../../core/navigation/cross_section_swipe_host.dart';
import '../../core/router/app_routes.dart';
import '../../core/router/share_url_builder.dart';
import '../search/search_context.dart';
import '../search/search_context_registry.dart';
import '../search/search_discovery_hint.dart';
import '../search/unified_search_engine.dart';
import 'global_add_action_request.dart';

part 'shell_nav.dart';
part 'shell_session.dart';
part 'shell_bottom_nav_chrome.dart';
part 'shell_security_alerts.dart';
part 'shell_global_add.dart';
part 'shell_search.dart';
part 'shell_sidebar_avatar.dart';
part 'shell_layout.dart';

/// Main application shell with navigation — hosts [ShellRoute] child pages.
class SearchIntent extends Intent {}

class AppShell extends StatefulWidget {
  const AppShell({required this.child, super.key});

  final Widget child;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell>
    with
        SingleTickerProviderStateMixin,
        ShellNav,
        ShellSessionOps,
        ShellBottomNavChrome,
        ShellSecurityAlerts,
        ShellGlobalAdd,
        ShellSearchOps,
        ShellLayout {
  bool _shellMarked = false;

  @override
  void initState() {
    super.initState();
    common.GlobalSearchBridge.open = _showSearch;
    _initBottomNavChrome();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkInitialAuthAndConnect();
      _restoreSessionNav();
      _seedPortfolioSelectionFromSession();
      _startSecurityAlertsIfWeb();
      _listenToFeatureFlagChanges();
      // At top of initial page → show bottom nav for 3s.
      if (mounted) _showBottomNavWithIdleHide();
    });
  }

  @override
  void dispose() {
    _disposeSecurityAlerts();
    _disposeSearch();
    _disposeBottomNavChrome();
    _marketGateSubscription?.cancel();
    _marketGateSubscription = null;
    super.dispose();
  }

  Future<void> _checkInitialAuthAndConnect() async {
    final authCubit = context.read<AuthCubit>();
    final authState = authCubit.state;
    if (authState is Authenticated) {
      common.AppLogger.info(
        'AppShell: Initialized while Authenticated. Triggering STOMP connection...',
      );
      final stompCubit = context.read<common.StompConnectionCubit>();

      stompCubit.onConnected = (userId) {
        common.AppLogger.info('AppShell (Initial): STOMP Connected for $userId');
        if (mounted) _applyStreamingTabCoordinator(_activeNavItem);
      };

      final secureStorage = GetIt.instance<common.SecureStorageService>();
      final token = await secureStorage.getAccessToken();
      if (token == null || token.isEmpty) {
        if (mounted) {
          common.AppLogger.warning(
            'AppShell: Authenticated state but no token in storage. Forcing logout.',
          );
          authCubit.logout();
        }
        return;
      }
      if (mounted) {
        stompCubit.updateToken(token, userId: authState.user.id);
        unawaited(common.UserAvatarStore.instance.loadForUser(authState.user.id));
        unawaited(_startMarketStreamingGate());
        unawaited(_syncFeatureFlagAttributes(authState.user.id));
        unawaited(
          am_sub.ReferralIntroHost.maybeShow(context, authState.user.id),
        );
        unawaited(
          user_ui.AcquisitionHost.maybeShow(context, authState.user.id),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: [
        BlocListener<AuthCubit, AuthState>(
          listener: (context, state) async {
            final stompCubit = context.read<common.StompConnectionCubit>();

            if (state is Authenticated) {
              common.AppLogger.info(
                'AppShell: AuthState changed to Authenticated. Connecting STOMP...',
              );

              stompCubit.onConnected = (userId) {
                common.AppLogger.info('AppShell: STOMP Connected for $userId');
                if (context.mounted) {
                  _applyStreamingTabCoordinator(_activeNavItem);
                }
              };

              final secureStorage = GetIt.instance<common.SecureStorageService>();
              final token = await secureStorage.getAccessToken();
              if (token == null || token.isEmpty) {
                if (context.mounted) {
                  common.AppLogger.warning(
                    'AppShell: Authenticated state but no token. Forcing logout.',
                  );
                  context.read<AuthCubit>().logout();
                }
                return;
              }
              if (context.mounted) {
                stompCubit.updateToken(token, userId: state.user.id);
                _portfolioSeeded = false;
                _restoreSessionNav();
                _seedPortfolioSelectionFromSession();
                unawaited(
                  common.UserAvatarStore.instance.loadForUser(state.user.id),
                );
                unawaited(_startMarketStreamingGate());
                unawaited(_syncFeatureFlagAttributes(state.user.id));
                unawaited(
                  am_sub.ReferralIntroHost.maybeShow(context, state.user.id),
                );
                unawaited(
                  user_ui.AcquisitionHost.maybeShow(context, state.user.id),
                );
              }
            } else if (state is Unauthenticated) {
              _portfolioSeeded = false;
              common.AppLogger.info(
                'AppShell: AuthState changed to Unauthenticated. Disconnecting STOMP...',
              );
              _resetMarketStreamingGate();
              unawaited(_clearFeatureFlagAttributes());
              stompCubit.onConnected = null;
              stompCubit.updateToken(null);
            }
          },
        ),
        BlocListener<FeatureFlagCubit, FeatureFlagState>(
          listener: (context, state) {
            if (!_isSecurityAlertBannerEnabled) {
              _securityAlertHideTimer?.cancel();
              if (kIsWeb) {
                AuthProviders.securityAlertService.stop();
              }
              if (_securityAlert != null) {
                setState(() => _securityAlert = null);
              }
            } else {
              _startSecurityAlertsIfWeb();
            }
          },
        ),
      ],
      child: BlocBuilder<AuthCubit, AuthState>(
        builder: (context, authState) {
          final authPending = authState is AuthInitial ||
              authState is AuthLoading ||
              authState is AuthRestoreFailed;

          if (authState is! Authenticated && !authPending) {
            return const SizedBox.shrink();
          }

          if (!_shellMarked && authState is Authenticated) {
            _shellMarked = true;
            common.BootTrace.instance.mark('shell_visible');
          }
          final userId =
              authState is Authenticated ? authState.user.id : '';
          final isAdmin =
              authState is Authenticated && authState.user.isAdmin;
          final isDark = Theme.of(context).brightness == Brightness.dark;

          final currentLocation = GoRouterState.of(context).matchedLocation;
          _updateHistory(currentLocation);

          // AI chat + soft keyboard: keep floating nav hidden for the session.
          final aiChatKeyboardOpen =
              currentLocation.startsWith(AppRoutes.aiChat) &&
                  MediaQuery.viewInsetsOf(context).bottom > 0;
          if (aiChatKeyboardOpen && _wantBottomNav) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              _bottomNavHideTimer?.cancel();
              _setBottomNavVisible(false);
            });
          }

          final shell = LayoutBuilder(
            builder: (context, constraints) {
              final isDesktop = BrowserZoomScope.layoutWidthOf(context) > 1100;

              return PopScope(
                canPop: _history.length <= 1,
                onPopInvokedWithResult: (didPop, result) {
                  if (didPop) return;
                  if (_history.length > 1) {
                    _history.removeLast();
                    final previousLocation = _history.last;

                    final previousTitle =
                        AppRoutes.activeNavTitleForLocation(previousLocation);
                    _applyStreamingTabCoordinator(previousTitle);

                    context.go(previousLocation);

                    common.SessionPersistenceService.instance.patch(
                      userId,
                      (s) => s.copyWith(
                        globalNav: previousTitle.isEmpty
                            ? 'Dashboard'
                            : previousTitle,
                      ),
                    );
                  }
                },
                child: common.MobileSearchScope(
                  getItems: () => _seedActionItems(context),
                  searchOpen: _mobileSearchOpen,
                  openGlobalSearch: _showSearch,
                  liveSearch: _liveSearchQuery,
                  hintText: SearchContextRegistry.hintFor(_searchContext),
                  bannerTitle:
                      SearchContextRegistry.copyFor(_searchContext).bannerTitle,
                  bannerSubtitle: SearchContextRegistry.copyFor(_searchContext)
                      .bannerSubtitle,
                  emptySuggestions: _emptySearchSuggestions,
                  highlightSearch: _highlightSearchHint,
                  searchHighlightColor: _searchContext == SearchContext.baskets
                      ? ModuleColors.portfolio
                      : ModuleColors.market,
                  child: common.OfflineShell(
                    child: Shortcuts(
                      shortcuts: {
                        LogicalKeySet(
                          !kIsWeb && Platform.isMacOS
                              ? LogicalKeyboardKey.meta
                              : LogicalKeyboardKey.control,
                          LogicalKeyboardKey.keyK,
                        ): SearchIntent(),
                      },
                      child: Actions(
                        actions: {
                          SearchIntent: CallbackAction<SearchIntent>(
                            onInvoke: (intent) {
                              _showSearch();
                              return null;
                            },
                          ),
                        },
                        child: _buildShellScaffold(
                          authState: authState,
                          userId: userId,
                          isAdmin: isAdmin,
                          isDark: isDark,
                          isDesktop: isDesktop,
                          child: Column(
                            children: [
                              const _GlobalPortfolioImportBar(),
                              Expanded(child: widget.child),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          );

          // Cover shell while auth restores (web + native). Authenticated users
          // never hit this branch — [authPending] is false once session lands.
          if (!authPending) return shell;

          final failed = authState is AuthRestoreFailed;
          return Stack(
            children: [
              shell,
              Positioned.fill(
                child: AmSessionStatusView(
                  title: failed
                      ? 'Connection issue — retrying session…'
                      : 'Restoring your session…',
                  subtitle: failed
                      ? 'We could not reach the auth service. You can retry now.'
                      : 'Signing you back into AM securely',
                  tone: failed
                      ? AmSessionStatusTone.retrying
                      : AmSessionStatusTone.restoring,
                  onRetry: failed
                      ? () => context.read<AuthCubit>().checkAuthStatus()
                      : null,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _GlobalPortfolioImportBar extends StatefulWidget {
  const _GlobalPortfolioImportBar();

  @override
  State<_GlobalPortfolioImportBar> createState() =>
      _GlobalPortfolioImportBarState();
}

class _GlobalPortfolioImportBarState extends State<_GlobalPortfolioImportBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;
  Timer? _hideReadyTimer;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1700),
    )..repeat();
  }

  @override
  void dispose() {
    _hideReadyTimer?.cancel();
    _anim.dispose();
    super.dispose();
  }

  bool _isRecentReady(common.PortfolioDataRefresh refresh) {
    final finished = refresh.importFinishedAt;
    if (finished == null || refresh.importStage != 'HOLDINGS_READY') {
      return false;
    }
    final remaining = const Duration(seconds: 3) - DateTime.now().difference(finished);
    if (remaining <= Duration.zero) return false;
    _hideReadyTimer?.cancel();
    _hideReadyTimer = Timer(remaining, () {
      if (mounted) setState(() {});
    });
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final refresh = common.PortfolioDataRefresh.instance;
    return ListenableBuilder(
      listenable: refresh,
      builder: (context, _) {
        final active = refresh.importActive;
        final ready = !active && _isRecentReady(refresh);
        final visible = active || ready;
        final theme = Theme.of(context);
        final cs = theme.colorScheme;
        final reduceMotion = MediaQuery.disableAnimationsOf(context);
        final accent = ready ? const Color(0xFF22C55E) : cs.primary;
        final secondary = ready ? const Color(0xFF10B981) : cs.tertiary;
        final expected = refresh.expectedPortfolios;
        final completed = refresh.completedPortfolios;
        final double? fraction = ready
            ? 1.0
            : (expected > 0 ? (completed / expected).clamp(0.0, 1.0) : null);
        final title = ready
            ? 'Your portfolios are ready'
            : (refresh.importMessage.isNotEmpty
                ? refresh.importMessage
                : 'Your portfolio is loading…');
        final stageLabel = ready
            ? 'Dashboard, Portfolio & Users are up to date'
            : (refresh.importStage == 'PARSING'
                ? 'Reading statement & preparing accounts'
                : 'Updating holdings across Dashboard, Portfolio & Users');
        final countLabel = ready
            ? 'Synced'
            : (expected > 0 ? '$completed / $expected' : 'Syncing');
        final isWide = MediaQuery.sizeOf(context).width >= 680;
        final stepIndex = ready ? 3 : (refresh.importStage == 'PARSING' ? 0 : 1);

        return AnimatedSize(
          duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: visible
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                  child: AnimatedContainer(
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 260),
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color.alphaBlend(
                            accent.withValues(alpha: 0.14),
                            cs.surfaceContainerHigh,
                          ),
                          Color.alphaBlend(
                            secondary.withValues(alpha: 0.08),
                            cs.surfaceContainer,
                          ),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: accent.withValues(alpha: 0.34)),
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(alpha: 0.12),
                          blurRadius: 18,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                _AnimatedOrbitBadge(
                                  animation: _anim,
                                  color: accent,
                                  accent: secondary,
                                  ready: ready,
                                  reduceMotion: reduceMotion,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodyMedium?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.1,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        stageLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall?.copyWith(
                                          color: cs.onSurfaceVariant,
                                          fontSize: 11.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (isWide) ...[
                                  const SizedBox(width: 12),
                                  _ImportStageTrail(
                                    activeStep: stepIndex,
                                    color: accent,
                                  ),
                                ],
                                const SizedBox(width: 12),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        accent.withValues(alpha: 0.22),
                                        secondary.withValues(alpha: 0.16),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: accent.withValues(alpha: 0.35),
                                    ),
                                  ),
                                  child: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 220),
                                    child: Text(
                                      countLabel,
                                      key: ValueKey(countLabel),
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        color: accent,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.3,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _AnimatedShimmerBar(
                            animation: _anim,
                            fraction: fraction,
                            primary: accent,
                            accent: secondary,
                            reduceMotion: reduceMotion,
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        );
      },
    );
  }
}

class _ImportStageTrail extends StatelessWidget {
  const _ImportStageTrail({required this.activeStep, required this.color});

  final int activeStep;
  final Color color;

  @override
  Widget build(BuildContext context) {
    const labels = ['Read', 'Save', 'Sync'];
    final cs = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          if (i > 0)
            Container(
              width: 12,
              height: 1.5,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              color: (i <= activeStep ? color : cs.outlineVariant)
                  .withValues(alpha: 0.6),
            ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i <= activeStep ? color : cs.outlineVariant,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                labels[i],
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: i == activeStep ? FontWeight.w700 : FontWeight.w500,
                  color: i <= activeStep ? cs.onSurface : cs.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _AnimatedOrbitBadge extends StatelessWidget {
  const _AnimatedOrbitBadge({
    required this.animation,
    required this.color,
    required this.accent,
    required this.ready,
    required this.reduceMotion,
  });

  final Animation<double> animation;
  final Color color;
  final Color accent;
  final bool ready;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 34,
      height: 34,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.12),
            ),
          ),
          if (!ready && !reduceMotion)
            RotationTransition(
              turns: animation,
              child: CustomPaint(
                size: const Size(34, 34),
                painter: _ArcRingPainter(color: color, accent: accent),
              ),
            )
          else
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: color.withValues(alpha: 0.55), width: 2),
              ),
            ),
          Icon(
            ready ? Icons.check_rounded : Icons.auto_awesome_rounded,
            size: 16,
            color: color,
          ),
        ],
      ),
    );
  }
}

class _ArcRingPainter extends CustomPainter {
  _ArcRingPainter({required this.color, required this.accent});

  final Color color;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        colors: [
          color.withValues(alpha: 0.0),
          color.withValues(alpha: 0.45),
          accent,
        ],
      ).createShader(rect);
    canvas.drawArc(rect.deflate(2), 0, 4.4, false, paint);
  }

  @override
  bool shouldRepaint(covariant _ArcRingPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.accent != accent;
}

class _AnimatedShimmerBar extends StatelessWidget {
  const _AnimatedShimmerBar({
    required this.animation,
    required this.fraction,
    required this.primary,
    required this.accent,
    required this.reduceMotion,
  });

  final Animation<double> animation;
  final double? fraction;
  final Color primary;
  final Color accent;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: fraction ?? 0.35),
      duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
      builder: (context, smoothFraction, _) {
        return SizedBox(
          height: 3.5,
          width: double.infinity,
          child: ColoredBox(
            color: primary.withValues(alpha: 0.12),
            child: AnimatedBuilder(
              animation: animation,
              builder: (context, _) {
                final t = reduceMotion ? 0.5 : animation.value;
                return LayoutBuilder(
                  builder: (context, constraints) {
                    final w = constraints.maxWidth;
                    final fillW = (w * smoothFraction).clamp(0.0, w);
                    final left = fraction != null ? 0.0 : (w + fillW) * t - fillW;
                    final sheenW = (fillW * 0.35).clamp(24.0, 96.0);
                    final sheenLeft = left + (fillW + sheenW) * t - sheenW;
                    return Stack(
                      children: [
                        Positioned(
                          left: left,
                          top: 0,
                          bottom: 0,
                          width: fillW,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  primary.withValues(alpha: 0.85),
                                  accent,
                                  primary,
                                ],
                              ),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                        if (!reduceMotion && fillW > 0)
                          Positioned(
                            left: sheenLeft.clamp(left, left + fillW),
                            top: 0,
                            bottom: 0,
                            width: sheenW.clamp(0.0, (left + fillW - sheenLeft).clamp(0.0, sheenW)),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Colors.white.withValues(alpha: 0.0),
                                    Colors.white.withValues(alpha: 0.45),
                                    Colors.white.withValues(alpha: 0.0),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        );
      },
    );
  }
}
