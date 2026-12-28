import 'package:am_auth_ui/am_auth_ui.dart';
import 'package:am_dashboard_ui/am_dashboard_ui.dart' as dashboard;
import 'package:am_common/am_common.dart' as common;
import 'package:am_subscription_ui/am_subscription_ui.dart' as am_sub;
import 'package:am_user_ui/am_user_ui.dart' as am_user;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';

import '../../features/shell/app_shell.dart';
import '../../features/shell/global_add_action_request.dart';
import 'app_routes.dart';
import 'auth_refresh_listenable.dart';
import 'deferred_routes.dart';
import 'launch_location.dart';
import 'share_url_builder.dart';
export 'launch_location.dart' show resolveLaunchLocation;

bool _subscriptionPageEnabled() {
  if (!GetIt.instance.isRegistered<common.FeatureFlagService>()) {
    return true;
  }
  return GetIt.instance<common.FeatureFlagService>().isOn(
    common.FeatureFlagKeys.subscriptionPageEnabled,
    defaultValue: true,
  );
}

bool _mutualFundsEnabled() {
  if (!GetIt.instance.isRegistered<common.FeatureFlagService>()) {
    return true;
  }
  return GetIt.instance<common.FeatureFlagService>().isOn(
    common.FeatureFlagKeys.mutualFundsEnabled,
    defaultValue: true,
  );
}

GoRouter createAppRouter({
  required AuthCubit authCubit,
  required AuthRefreshListenable refreshListenable,
  Uri? launchUri,
}) {
  return GoRouter(
    initialLocation: resolveLaunchLocation(launchUri: launchUri),
    overridePlatformDefaultLocation: kIsWeb,
    refreshListenable: refreshListenable,
    redirect: (context, state) async {
      final authState = authCubit.state;
      final location = AppRoutes.normalizePath(state.matchedLocation);
      final isAuthenticated = authState is Authenticated;
      final authPending = authState is AuthInitial || authState is AuthLoading;

      if (!kIsWeb &&
          isAuthenticated &&
          location != AppRoutes.appLock &&
          AppRoutes.isAuthenticatedAppRoute(location)) {
        if (await AuthProviders.appLockService.requiresUnlock()) {
          return AppRoutes.appLock;
        }
      }

      if (location == AppRoutes.appLock) {
        if (!isAuthenticated) return AppRoutes.login;
        if (kIsWeb) return AppRoutes.dashboard;
        if (!await AuthProviders.appLockService.requiresUnlock()) {
          return AppRoutes.dashboard;
        }
        return null;
      }

      // Browser opens http://localhost:9000/ — land guests on public Market.
      if (location == '/' || location.isEmpty) {
        return isAuthenticated
            ? AppRoutes.dashboard
            : AppRoutes.publicMarketLanding;
      }

      // Auth deep links must not bounce to login/dashboard while session restores.
      if (AppRoutes.isPublicAuthRoute(location)) {
        if (isAuthenticated && location == AppRoutes.verifyEmail) {
          return AppRoutes.dashboard;
        }
        if (isAuthenticated && location == AppRoutes.login) {
          final target = AuthRedirect.postLoginLocation(state.uri);
          // /qa/ui is served by the QA ingress, not Flutter go_router.
          // Returning it here 404s ("Page not found: /qa/ui/…") in-app.
          if (kIsWeb && AuthRedirect.isPortalTarget(target)) {
            await handoffToPortalAfterLogin(target);
            return null;
          }
          return target;
        }
        return null;
      }

      // Privacy / Terms must stay public (Play Store policy URL must not hit login).
      if (AppRoutes.isPublicLegalRoute(location)) {
        return null;
      }

      // Public Market browse (excludes Paper).
      if (!isAuthenticated && AppRoutes.isPublicMarketRoute(location)) {
        return null;
      }

      // Gated Paper / Chart deep links → Market + auth prompt (stay browseable).
      if (!isAuthenticated && !authPending) {
        if (location == AppRoutes.marketPath('paper') ||
            location.startsWith('${AppRoutes.market}/paper')) {
          return AppRoutes.marketAuthPromptPath(auth: 'paper');
        }
        if (location == AppRoutes.marketPath('chart') ||
            location.startsWith('${AppRoutes.market}/chart') ||
            location == AppRoutes.chartWorkspace ||
            location.startsWith('${AppRoutes.chartWorkspace}/') ||
            location == AppRoutes.chartCompare) {
          final qp = state.uri.queryParameters;
          return AppRoutes.marketAuthPromptPath(
            auth: 'chart',
            symbol: qp['symbol'],
            tf: qp['tf'],
          );
        }
        if (location == AppRoutes.paper ||
            location.startsWith('${AppRoutes.paper}/')) {
          return AppRoutes.marketAuthPromptPath(auth: 'paper');
        }
      }

      // Restoring session — stay on current /app/* URL (avoids login flash on reload).
      if (authPending && AppRoutes.isAuthenticatedAppRoute(location)) {
        return null;
      }

      if (!isAuthenticated &&
          AppRoutes.isAuthenticatedAppRoute(location) &&
          !AppRoutes.isPublicBrowseRoute(location)) {
        return AuthRedirect.loginLocationFromAppUri(state.uri);
      }

      // Lab is disabled in navigation — block direct URL access.
      if (location == AppRoutes.lab ||
          location.startsWith('${AppRoutes.lab}/')) {
        return AppRoutes.dashboard;
      }

      // Global Analysis is admin-only.
      if (location == AppRoutes.analysis ||
          location.startsWith('${AppRoutes.analysis}/')) {
        final isAdmin = authState is Authenticated && authState.user.isAdmin;
        if (!isAdmin) return AppRoutes.dashboard;
      }

      if (location == AppRoutes.portfolio) {
        return AppRoutes.portfolioLegacyTabPath('overview');
      }
      if (location == AppRoutes.trade) {
        return AppRoutes.tradeDiscovery;
      }
      if (location == AppRoutes.market) {
        return AppRoutes.marketPath('all-indices');
      }

      // Legacy 2-segment portfolio: /app/portfolio/{segment} where segment is a tab slug.
      final portfolioLegacy = _legacyPortfolioTabRedirect(location);
      if (portfolioLegacy != null) return portfolioLegacy;

      // Legacy 2-segment trade tab-only (not discovery).
      final tradeLegacy = _legacyTradeTabRedirect(location);
      if (tradeLegacy != null) return tradeLegacy;

      // 2-segment portfolio path where segment is portfolio ID (not a tab slug).
      final portfolioIdOnly = _portfolioIdOnlyRedirect(location);
      if (portfolioIdOnly != null) return portfolioIdOnly;

      return null;
    },
    errorBuilder: (context, state) {
      final authState = authCubit.state;
      final isAuthenticated = authState is Authenticated;
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, size: 48),
                const SizedBox(height: 16),
                Text(
                  'Page not found: ${state.uri}',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () {
                    if (isAuthenticated) {
                      context.go(AppRoutes.dashboard);
                      return;
                    }
                    context.go(AuthRedirect.recoverLoginLocation(state.uri));
                  },
                  child: Text(
                    isAuthenticated ? 'Go to dashboard' : 'Go to login',
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
    routes: [
      GoRoute(
        path: AppRoutes.login,
        pageBuilder: (context, state) => NoTransitionPage<void>(
          key: state.pageKey,
          child: LoginPage(routeUri: state.uri),
        ),
      ),
      GoRoute(
        path: AppRoutes.register,
        pageBuilder: (context, state) => NoTransitionPage<void>(
          key: state.pageKey,
          child: const RegisterPage(),
        ),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        pageBuilder: (context, state) => NoTransitionPage<void>(
          key: state.pageKey,
          child: const ForgotPasswordPage(),
        ),
      ),
      GoRoute(
        path: AppRoutes.resetPassword,
        pageBuilder: (context, state) => NoTransitionPage<void>(
          key: state.pageKey,
          child: ResetPasswordPage(
            resetToken: state.uri.queryParameters['token'],
            resetCode: state.uri.queryParameters['c'],
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.verifyEmail,
        pageBuilder: (context, state) => NoTransitionPage<void>(
          key: state.pageKey,
          child: VerifyEmailPage(
            token: state.uri.queryParameters['token'],
            code: state.uri.queryParameters['c'],
          ),
        ),
      ),
      if (!kIsWeb)
        GoRoute(
          path: AppRoutes.appLock,
          builder: (context, state) => const AppLockScreen(),
        ),
      GoRoute(
        path: AppRoutes.deleteAccount,
        builder: (context, state) => const am_user.DeleteAccountPage(),
      ),
      GoRoute(
        path: AppRoutes.privacyPolicy,
        builder: (context, state) => buildPrivacyPolicyRoute(
          onBack: () {
            final authState = authCubit.state;
            context.go(
              authState is Authenticated ? AppRoutes.profile : AppRoutes.login,
            );
          },
          onOpenTerms: () => context.go(AppRoutes.termsOfService),
        ),
      ),
      GoRoute(
        path: AppRoutes.termsOfService,
        builder: (context, state) => buildTermsOfServiceRoute(
          onBack: () {
            final authState = authCubit.state;
            context.go(
              authState is Authenticated ? AppRoutes.profile : AppRoutes.login,
            );
          },
          onOpenPrivacy: () => context.go(AppRoutes.privacyPolicy),
        ),
      ),
      ShellRoute(
        builder: (context, state, child) {
          final authState = context.watch<AuthCubit>().state;
          final userId =
              authState is Authenticated && authState.user.id.isNotEmpty
                  ? authState.user.id
                  : 'anonymous';
          return dashboard.DashboardPortfolioRefreshBinder(
            userId: userId,
            child: AppShell(child: child),
          );
        },
        routes: [
          GoRoute(
            path: AppRoutes.dashboard,
            builder: (context, state) {
              final userId = _userId(context);
              final authState = context.read<AuthCubit>().state;
              final user = authState is Authenticated ? authState.user : null;
              return dashboard.DashboardScreen(
                userId: userId,
                // Same avatar as Profile & Settings (chosen photo or preset,
                // else the sign-in picture, else initials).
                profileLeading: user == null
                    ? null
                    : common.UserAvatar(
                        radius: 16,
                        userId: user.id,
                        displayName: user.displayName ?? user.email,
                        remotePhotoUrl: user.photoUrl,
                      ),
                onOpenDocIntel: () =>
                    context.go(AppRoutes.docIntelPath('mailbox')),
                onOpenPaper: () => context.go(AppRoutes.marketPath('paper')),
                onOpenUsers: () => context.go(AppRoutes.users),
                onProfileTap: () => context.go(AppRoutes.profile),
                onQuickAdd: (kind) {
                  requestGlobalAddAction(
                    context,
                    kind: kind,
                    currentLocation: AppRoutes.dashboard,
                    onUploadOnDashboard: () =>
                        context.go(AppRoutes.docIntelPath('mailbox')),
                  );
                },
              );
            },
          ),
          GoRoute(
            path: AppRoutes.users,
            builder: (context, state) {
              final userId = _userId(context);
              return dashboard.DashboardUsersPage(
                userId: userId,
                onOpenDocIntel: () =>
                    context.go(AppRoutes.docIntelPath('mailbox')),
                onBack: () => context.go(AppRoutes.dashboard),
              );
            },
          ),
          GoRoute(
            path: AppRoutes.paper,
            redirect: (context, state) => AppRoutes.marketPath('paper'),
          ),
          GoRoute(
            path: AppRoutes.chartCompare,
            redirect: (context, state) {
              final qp = state.uri.queryParameters;
              final tf = qp['tf'] ?? '1D';
              final seriesRaw = qp['series'] ?? '';
              final series = seriesRaw.isEmpty
                  ? <String>[]
                  : Uri.decodeComponent(seriesRaw).split(',');
              final symbol = series.isNotEmpty ? series.first : 'NIFTY 50';
              return AppRoutes.chartWorkspacePath(symbol: symbol, tf: tf);
            },
          ),
          GoRoute(
            path: AppRoutes.chartWorkspace,
            redirect: (context, state) {
              final qp = state.uri.queryParameters;
              final symbol = qp['symbol'];
              final tf = qp['tf'];
              final query = <String, String>{};
              if (symbol != null && symbol.isNotEmpty) query['symbol'] = symbol;
              if (tf != null && tf.isNotEmpty) query['tf'] = tf;
              return Uri(
                path: AppRoutes.marketPath('chart'),
                queryParameters: query.isEmpty ? null : query,
              ).toString();
            },
          ),
          GoRoute(
            path: AppRoutes.mutualFunds,
            redirect: (context, state) {
              if (!_mutualFundsEnabled()) return AppRoutes.dashboard;
              return null;
            },
            builder: (context, state) => buildMutualFundsExploreRoute(),
          ),
          GoRoute(
            path: '${AppRoutes.mutualFunds}/schemes/:isin',
            redirect: (context, state) =>
                _mutualFundsEnabled() ? null : AppRoutes.dashboard,
            builder: (context, state) {
              final isin = state.pathParameters['isin'] ?? '';
              return buildMutualFundsSchemeRoute(isin);
            },
          ),
          GoRoute(
            path: '${AppRoutes.mutualFunds}/onboarding',
            redirect: (context, state) =>
                _mutualFundsEnabled() ? null : AppRoutes.dashboard,
            builder: (context, state) => buildMutualFundsOnboardingRoute(),
          ),
          GoRoute(
            path: '${AppRoutes.mutualFunds}/invest/:isin',
            redirect: (context, state) =>
                _mutualFundsEnabled() ? null : AppRoutes.dashboard,
            builder: (context, state) {
              final isin = state.pathParameters['isin'] ?? '';
              return buildMutualFundsInvestRoute(isin);
            },
          ),
          GoRoute(
            path: '${AppRoutes.mutualFunds}/orders/:orderId',
            redirect: (context, state) =>
                _mutualFundsEnabled() ? null : AppRoutes.dashboard,
            builder: (context, state) {
              final orderId = state.pathParameters['orderId'] ?? '';
              return buildMutualFundsOrderRoute(orderId);
            },
          ),
          GoRoute(
            path: '${AppRoutes.mutualFunds}/systematic',
            redirect: (context, state) =>
                _mutualFundsEnabled() ? null : AppRoutes.dashboard,
            builder: (context, state) {
              final isin = state.uri.queryParameters['isin'];
              return buildMutualFundsSystematicRoute(isin: isin);
            },
          ),
          GoRoute(
            path: '${AppRoutes.mutualFunds}/holdings',
            redirect: (context, state) =>
                _mutualFundsEnabled() ? null : AppRoutes.dashboard,
            builder: (context, state) => buildMutualFundsHoldingsRoute(),
          ),
          GoRoute(
            path: '${AppRoutes.mutualFunds}/history',
            redirect: (context, state) =>
                _mutualFundsEnabled() ? null : AppRoutes.dashboard,
            builder: (context, state) => buildMutualFundsHistoryRoute(),
          ),
          GoRoute(
            path: '${AppRoutes.mutualFunds}/stp-swp',
            redirect: (context, state) =>
                _mutualFundsEnabled() ? null : AppRoutes.dashboard,
            builder: (context, state) {
              final isin = state.uri.queryParameters['isin'];
              return buildMutualFundsStpSwpRoute(isin: isin);
            },
          ),
          GoRoute(
            path: '${AppRoutes.mutualFunds}/redeem/:isin',
            redirect: (context, state) =>
                _mutualFundsEnabled() ? null : AppRoutes.dashboard,
            builder: (context, state) {
              final isin = state.pathParameters['isin'] ?? '';
              final units = double.tryParse(
                state.uri.queryParameters['units'] ?? '',
              );
              final folio = state.uri.queryParameters['folio'];
              return buildMutualFundsRedeemRoute(
                isin,
                units: units,
                folio: folio,
              );
            },
          ),
          GoRoute(
            path: '${AppRoutes.mutualFunds}/switch/:isin',
            redirect: (context, state) =>
                _mutualFundsEnabled() ? null : AppRoutes.dashboard,
            builder: (context, state) {
              final isin = state.pathParameters['isin'] ?? '';
              final units = double.tryParse(
                state.uri.queryParameters['units'] ?? '',
              );
              final folio = state.uri.queryParameters['folio'];
              return buildMutualFundsSwitchRoute(
                isin,
                units: units,
                folio: folio,
              );
            },
          ),
          GoRoute(
            path: '${AppRoutes.portfolio}/:portfolioId/:tab',
            builder: (context, state) {
              final portfolioId = state.pathParameters['portfolioId']!;
              final tab = state.pathParameters['tab'] ?? 'overview';
              return buildPortfolioRoute(
                portfolioId: portfolioId,
                tab: tab,
                onTabChanged: (slug) =>
                    context.go(AppRoutes.portfolioPath(portfolioId, slug)),
                onPortfolioChanged: (id, name) {
                  _patchPortfolioSession(context, id, name);
                  final currentTab =
                      ShareUrlBuilder.portfolioTabFromLocation(
                        GoRouterState.of(context).matchedLocation,
                      ) ??
                      tab;
                  final nextTab = AppRoutes.isPortfolioFocusedSlug(currentTab)
                      ? 'overview'
                      : currentTab;
                  context.go(AppRoutes.portfolioPath(id, nextTab));
                },
                onOpenDocIntel: () =>
                    context.go(AppRoutes.docIntelPath('mailbox')),
                onQuickAdd: (kind) => requestGlobalAddAction(
                  context,
                  kind: kind,
                  currentLocation: GoRouterState.of(context).matchedLocation,
                ),
                uploadPortfolioBuilder: (portfolioId, portfolioName, onCancel) {
                  return buildPortfolioImportHoldingsEmbed(
                    userId: _userId(context),
                    tab: 'mailbox',
                    onOpenPortfolio: (id, name) {
                      onCancel();
                      if (id.isEmpty) {
                        context.go(AppRoutes.portfolio);
                        return;
                      }
                      _patchPortfolioSession(context, id, name);
                      context.go(AppRoutes.portfolioPath(id, 'overview'));
                    },
                    onOpenTrade: (id, name) {
                      onCancel();
                      if (id.isEmpty) {
                        context.go(AppRoutes.trade);
                        return;
                      }
                      _patchPortfolioSession(context, id, name);
                      context.go(AppRoutes.tradePath(id, 'portfolios'));
                    },
                  );
                },
              );
            },
          ),
          GoRoute(
            path: '${AppRoutes.portfolio}/:tab',
            builder: (context, state) {
              final tab = state.pathParameters['tab'] ?? 'overview';
              return buildPortfolioRoute(
                portfolioId: null,
                tab: tab,
                onTabChanged: (slug) =>
                    context.go(AppRoutes.portfolioLegacyTabPath(slug)),
                onPortfolioChanged: (id, name) {
                  _patchPortfolioSession(context, id, name);
                  context.go(AppRoutes.portfolioPath(id, tab));
                },
                onOpenDocIntel: () =>
                    context.go(AppRoutes.docIntelPath('mailbox')),
                onQuickAdd: (kind) => requestGlobalAddAction(
                  context,
                  kind: kind,
                  currentLocation: GoRouterState.of(context).matchedLocation,
                ),
                uploadPortfolioBuilder: (portfolioId, portfolioName, onCancel) {
                  return buildPortfolioImportHoldingsEmbed(
                    userId: _userId(context),
                    tab: 'mailbox',
                    onOpenPortfolio: (id, name) {
                      onCancel();
                      if (id.isEmpty) {
                        context.go(AppRoutes.portfolio);
                        return;
                      }
                      _patchPortfolioSession(context, id, name);
                      context.go(AppRoutes.portfolioPath(id, 'overview'));
                    },
                    onOpenTrade: (id, name) {
                      onCancel();
                      if (id.isEmpty) {
                        context.go(AppRoutes.trade);
                        return;
                      }
                      _patchPortfolioSession(context, id, name);
                      context.go(AppRoutes.tradePath(id, 'portfolios'));
                    },
                  );
                },
              );
            },
          ),
          GoRoute(
            path: AppRoutes.tradeDiscovery,
            pageBuilder: (_, state) => _tradeModulePage((context) {
              var activePortfolioId = context.selectedPortfolioId;
              return buildTradeDiscoveryRoute(
                onTabChanged: (slug) {
                  if (slug == 'portfolios') {
                    context.go(AppRoutes.tradeDiscovery);
                    return;
                  }
                  final portfolioId = activePortfolioId;
                  if (portfolioId != null) {
                    context.go(AppRoutes.tradePath(portfolioId, slug));
                  } else {
                    context.go(AppRoutes.tradeLegacyTabPath(slug));
                  }
                },
                onPortfolioChanged: (id, name) {
                  activePortfolioId = id;
                  _patchPortfolioSession(context, id, name);
                  context.go(AppRoutes.tradePath(id, 'portfolios'));
                },
                onQuickAdd: (kind) => requestGlobalAddAction(
                  context,
                  kind: kind,
                  currentLocation: GoRouterState.of(context).matchedLocation,
                ),
              );
            }),
          ),
          GoRoute(
            path: '${AppRoutes.trade}/:portfolioId/:tab',
            pageBuilder: (_, state) => _tradeModulePage((context) {
              final portfolioId = state.pathParameters['portfolioId']!;
              var activePortfolioId = portfolioId;
              final tab = state.pathParameters['tab'] ?? 'portfolios';
              return buildTradePortfolioRoute(
                portfolioId: portfolioId,
                tab: tab,
                onTabChanged: (slug) {
                  if (slug == 'portfolios' && activePortfolioId.isEmpty) {
                    final currentLoc = GoRouterState.of(context)
                        .matchedLocation;
                    if (currentLoc != AppRoutes.tradeDiscovery) {
                      context.go(AppRoutes.tradeDiscovery);
                    }
                    return;
                  }
                  final target = AppRoutes.tradePath(activePortfolioId, slug);
                  final currentLoc = GoRouterState.of(context).matchedLocation;
                  if (currentLoc != target) {
                    context.go(target);
                  }
                },
                onPortfolioChanged: (id, name) {
                  activePortfolioId = id;
                  _patchPortfolioSession(context, id, name);
                  final currentTab =
                      ShareUrlBuilder.tradeTabFromLocation(
                        GoRouterState.of(context).matchedLocation,
                      ) ??
                      tab;
                  final target = AppRoutes.tradePath(id, currentTab);
                  final currentLoc = GoRouterState.of(context).matchedLocation;
                  if (currentLoc != target) {
                    context.go(target);
                  }
                },
                onQuickAdd: (kind) => requestGlobalAddAction(
                  context,
                  kind: kind,
                  currentLocation: GoRouterState.of(context).matchedLocation,
                ),
              );
            }),
          ),
          GoRoute(
            path: '${AppRoutes.trade}/:tab',
            pageBuilder: (_, state) => _tradeModulePage((context) {
              final tab = state.pathParameters['tab'] ?? 'portfolios';
              String? activePortfolioId;
              return buildTradeLegacyTabRoute(
                tab: tab,
                onTabChanged: (slug) {
                  final id = activePortfolioId;
                  final target = id == null
                      ? AppRoutes.tradeLegacyTabPath(slug)
                      : AppRoutes.tradePath(id, slug);
                  final currentLoc = GoRouterState.of(context).matchedLocation;
                  if (currentLoc != target) {
                    context.go(target);
                  }
                },
                onPortfolioChanged: (id, name) {
                  activePortfolioId = id;
                  _patchPortfolioSession(context, id, name);
                  final target = AppRoutes.tradePath(id, tab);
                  final currentLoc = GoRouterState.of(context).matchedLocation;
                  if (currentLoc != target) {
                    context.go(target);
                  }
                },
                onQuickAdd: (kind) => requestGlobalAddAction(
                  context,
                  kind: kind,
                  currentLocation: GoRouterState.of(context).matchedLocation,
                ),
              );
            }),
          ),
          GoRoute(
            path: '${AppRoutes.market}/:tab',
            builder: (context, state) {
              final tab = state.pathParameters['tab'] ?? 'all-indices';
              final qp = state.uri.queryParameters;
              final userId = _userId(context);
              return buildMarketRoute(
                userId: userId,
                tab: tab,
                onTabChanged: (slug) => context.go(AppRoutes.marketPath(slug)),
                symbol: qp['symbol'],
                tf: qp['tf'],
              );
            },
          ),
          GoRoute(
            path: AppRoutes.aiChat,
            builder: (context, state) {
              final authState = context.read<AuthCubit>().state;
              String? displayName;
              if (authState is Authenticated) {
                displayName = authState.user.displayName?.trim();
                if (displayName == null || displayName.isEmpty) {
                  final email = authState.user.email;
                  if (email.contains('@')) {
                    final local = email
                        .split('@')
                        .first
                        .replaceAll(RegExp(r'[._-]+'), ' ')
                        .trim();
                    if (local.isNotEmpty) {
                      displayName = local
                          .split(RegExp(r'\s+'))
                          .where((p) => p.isNotEmpty)
                          .map(
                            (p) =>
                                '${p[0].toUpperCase()}${p.substring(1).toLowerCase()}',
                          )
                          .join(' ');
                    }
                  }
                }
              }
              return buildAiChatRoute(
                userId: _userId(context),
                displayName: displayName,
              );
            },
          ),
          GoRoute(
            path: AppRoutes.lab,
            builder: (context, state) => buildLabRoute(),
          ),
          GoRoute(
            path: AppRoutes.analysis,
            builder: (context, state) =>
                buildAnalysisRoute(userId: _userId(context)),
          ),
          GoRoute(
            path: AppRoutes.docIntel,
            redirect: (context, state) => AppRoutes.docIntelPath('mailbox'),
          ),
          GoRoute(
            path: '${AppRoutes.docIntel}/:tab',
            builder: (context, state) {
              final tab = state.pathParameters['tab'] ?? 'mailbox';
              final resolved = AppRoutes.isDocIntelTab(tab) ? tab : 'mailbox';
              return buildDocIntelRoute(
                userId: _userId(context),
                tab: resolved,
                onTabChanged: (slug) =>
                    context.go(AppRoutes.docIntelPath(slug)),
                onOpenPortfolio: (id, name) {
                  if (id.isEmpty) {
                    context.go(AppRoutes.portfolio);
                    return;
                  }
                  _patchPortfolioSession(context, id, name);
                  context.go(AppRoutes.portfolioPath(id, 'overview'));
                },
                onOpenTrade: (id, name) {
                  if (id.isEmpty) {
                    context.go(AppRoutes.trade);
                    return;
                  }
                  _patchPortfolioSession(context, id, name);
                  context.go(AppRoutes.tradePath(id, 'portfolios'));
                },
              );
            },
          ),
          // Junk / pasted suffixes (e.g. /doc-processor/eqqw]) → valid tab.
          GoRoute(
            path: '${AppRoutes.docIntel}/:tab/:path(.*)',
            redirect: (context, state) {
              final tab = state.pathParameters['tab'] ?? 'doc-processor';
              final resolved = AppRoutes.isDocIntelTab(tab)
                  ? tab
                  : 'doc-processor';
              return AppRoutes.docIntelPath(resolved);
            },
          ),
          GoRoute(
            path: AppRoutes.preferences,
            redirect: (context, state) => AppRoutes.profile,
          ),
          GoRoute(
            path: '/account',
            redirect: (context, state) => AppRoutes.profile,
          ),
          GoRoute(
            path: AppRoutes.profile,
            builder: (context, state) {
              final highlightSubscription =
                  state.uri.queryParameters['highlight'] == 'subscription';
              final openSubscription = _subscriptionPageEnabled()
                  ? () => context.go(AppRoutes.subscription)
                  : null;
              void openReferral() => context.go(AppRoutes.referral);
              void openSupport() => context.go(AppRoutes.support);
              final authState = context.read<AuthCubit>().state;
              if (authState is Authenticated) {
                return buildProfileRoute(
                  userId: authState.user.id,
                  email: authState.user.email,
                  displayName: authState.user.displayName,
                  photoUrl: authState.user.photoUrl,
                  highlightSubscription: highlightSubscription,
                  onOpenPrivacyPolicy: () =>
                      context.go(AppRoutes.privacyPolicy),
                  onOpenTermsOfService: () =>
                      context.go(AppRoutes.termsOfService),
                  onOpenSubscription: openSubscription,
                  onOpenReferral: openReferral,
                  onOpenSupport: openSupport,
                  onOpenActiveSessions: () =>
                      context.go(AppRoutes.activeSessions),
                  onOpenScanWebLogin: kIsWeb
                      ? null
                      : () => context.go(AppRoutes.scanWebLogin),
                );
              }
              return buildProfileRoute(
                userId: _userId(context),
                highlightSubscription: highlightSubscription,
                onOpenPrivacyPolicy: () => context.go(AppRoutes.privacyPolicy),
                onOpenTermsOfService: () =>
                    context.go(AppRoutes.termsOfService),
                onOpenSubscription: openSubscription,
                onOpenReferral: openReferral,
                onOpenSupport: openSupport,
                onOpenActiveSessions: () =>
                    context.go(AppRoutes.activeSessions),
                onOpenScanWebLogin: kIsWeb
                    ? null
                    : () => context.go(AppRoutes.scanWebLogin),
              );
            },
          ),
          GoRoute(
            path: AppRoutes.support,
            builder: (context, state) => buildSupportHubRoute(
              onClose: () => context.go(AppRoutes.profile),
              onCreateIssue: () => context.go(AppRoutes.supportNew),
              onSelectIssue: (id) => context.go(AppRoutes.supportIssue(id)),
              onClearSelection: () => context.go(AppRoutes.support),
            ),
          ),
          GoRoute(
            path: AppRoutes.supportNew,
            builder: (context, state) {
              final q = state.uri.queryParameters;
              return buildSupportIssueRoute(
                issueId: null,
                onClose: () => context.go(AppRoutes.support),
                initialModule: q['module'],
                initialTitle: q['title'],
                initialPresetId: q['presetId'],
              );
            },
          ),
          GoRoute(
            path: '${AppRoutes.support}/:issueId',
            builder: (context, state) {
              final id = state.pathParameters['issueId'];
              if (id == null || id.isEmpty || id == 'new') {
                return buildSupportIssueRoute(
                  issueId: null,
                  onClose: () => context.go(AppRoutes.support),
                );
              }
              // Wide: hub + embedded detail. Narrow: hub shows full detail.
              return buildSupportHubRoute(
                selectedIssueId: id,
                onClose: () => context.go(AppRoutes.profile),
                onCreateIssue: () => context.go(AppRoutes.supportNew),
                onSelectIssue: (nextId) =>
                    context.go(AppRoutes.supportIssue(nextId)),
                onClearSelection: () => context.go(AppRoutes.support),
              );
            },
          ),
          GoRoute(
            path: AppRoutes.support,
            builder: (context, state) => buildSupportHubRoute(
              onClose: () => context.go(AppRoutes.profile),
              onCreateIssue: () => context.go(AppRoutes.supportNew),
              onSelectIssue: (id) => context.go(AppRoutes.supportIssue(id)),
              onClearSelection: () => context.go(AppRoutes.support),
            ),
          ),
          GoRoute(
            path: AppRoutes.supportNew,
            builder: (context, state) {
              final q = state.uri.queryParameters;
              return buildSupportIssueRoute(
                issueId: null,
                onClose: () => context.go(AppRoutes.support),
                initialModule: q['module'],
                initialTitle: q['title'],
                initialPresetId: q['presetId'],
              );
            },
          ),
          GoRoute(
            path: '${AppRoutes.support}/:issueId',
            builder: (context, state) {
              final id = state.pathParameters['issueId'];
              if (id == null || id.isEmpty || id == 'new') {
                return buildSupportIssueRoute(
                  issueId: null,
                  onClose: () => context.go(AppRoutes.support),
                );
              }
              // Wide: hub + embedded detail. Narrow: hub shows full detail.
              return buildSupportHubRoute(
                selectedIssueId: id,
                onClose: () => context.go(AppRoutes.profile),
                onCreateIssue: () => context.go(AppRoutes.supportNew),
                onSelectIssue: (nextId) =>
                    context.go(AppRoutes.supportIssue(nextId)),
                onClearSelection: () => context.go(AppRoutes.support),
              );
            },
          ),
          GoRoute(
            path: AppRoutes.subscription,
            redirect: (context, state) {
              if (!_subscriptionPageEnabled()) {
                return AppRoutes.profile;
              }
              return null;
            },
            builder: (context, state) =>
                BlocProvider<am_sub.SubscriptionCubit>.value(
              value: GetIt.instance<am_sub.SubscriptionCubit>(),
              child: am_sub.SubscriptionPricingScreen(
                onClose: () =>
                    context.go(AppRoutes.profileHighlightSubscription()),
              ),
            ),
          ),
          GoRoute(
            path: AppRoutes.referral,
            builder: (context, state) => am_sub.ReferralPage(
              onClose: () => context.go(AppRoutes.profile),
            ),
          ),
          if (!kIsWeb)
            GoRoute(
              path: AppRoutes.scanWebLogin,
              builder: (context, state) => const ScanWebLoginPage(),
            ),
          if (!kIsWeb)
            GoRoute(
              path: AppRoutes.scanWebLoginConfirm,
              builder: (context, state) => ScanWebLoginConfirmPage(
                deviceLinkId: state.uri.queryParameters['id'] ?? '',
              ),
            ),
          GoRoute(
            path: AppRoutes.activeSessions,
            builder: (context, state) => buildActiveSessionsRoute(
              onOpenSecuritySettings: () => context.go(AppRoutes.profile),
            ),
          ),
        ],
      ),
    ],
  );
}

// Keep the module mounted when discovery links gain a portfolio ID.
Page<void> _tradeModulePage(WidgetBuilder builder) => NoTransitionPage<void>(
      key: const ValueKey('trade-module'),
      child: Builder(builder: builder),
    );

String? _legacyPortfolioTabRedirect(String location) {
  if (!location.startsWith('${AppRoutes.portfolio}/')) return null;
  final segments = location.split('/').where((s) => s.isNotEmpty).toList();
  if (segments.length != 3 ||
      segments[0] != 'app' ||
      segments[1] != 'portfolio') {
    return null;
  }
  final segment = segments[2];
  if (AppRoutes.isPortfolioRouteSlug(segment)) return null;
  return AppRoutes.portfolioPath(segment, 'overview');
}

String? _legacyTradeTabRedirect(String location) {
  if (location == AppRoutes.tradeDiscovery) return null;
  if (!location.startsWith('${AppRoutes.trade}/')) return null;
  final segments = location.split('/').where((s) => s.isNotEmpty).toList();
  if (segments.length != 3 || segments[0] != 'app' || segments[1] != 'trade') {
    return null;
  }
  final segment = segments[2];
  if (AppRoutes.isTradeTab(segment)) return null;
  return AppRoutes.tradePath(segment, 'portfolios');
}

String? _portfolioIdOnlyRedirect(String location) {
  return _legacyPortfolioTabRedirect(location);
}

String _userId(BuildContext context) {
  final authState = context.read<AuthCubit>().state;
  if (authState is Authenticated && authState.user.id.isNotEmpty) {
    return authState.user.id;
  }
  return 'anonymous';
}

void _patchPortfolioSession(BuildContext context, String id, String name) {
  context.selectPortfolio(id, name);
  final authState = context.read<AuthCubit>().state;
  if (authState is Authenticated) {
    common.SessionPersistenceService.instance.patch(
      authState.user.id,
      (s) => s.copyWith(portfolioId: id, portfolioName: name),
    );
  }
}
