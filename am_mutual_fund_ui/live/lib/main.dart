import 'dart:async';
import 'dart:html' as html;

import 'package:am_auth_ui/am_auth_ui.dart';
import 'package:am_common/am_common.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:am_library/core/services/web_session_change.dart';
import 'package:am_mutual_fund_ui/am_mutual_fund_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';

import 'mf_web_path.dart';

class _MfUrlStrategy extends PathUrlStrategy {
  @override
  String getPath() => MfWebPath.routerLocation(super.getPath());

  @override
  String prepareExternalUrl(String internalUrl) =>
      super.prepareExternalUrl(MfWebPath.assetBaseLocation(internalUrl));
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  setUrlStrategy(_MfUrlStrategy());
  reloadOnWebSessionChange();
  await ConfigService.initialize(assetBase: MfWebPath.assetBase);

  final auth = AuthProviders.createAuthCubit();
  final flags = FeatureFlagService();
  final launchLocation = Uri.base.path == MfWebPath.assetBase
      ? Uri.base.replace(path: MfWebPath.prefix).toString()
      : Uri.base.toString();
  final initialUri = Uri.parse(launchLocation);
  final initialLocation = '${initialUri.path}'
      '${initialUri.hasQuery ? '?${initialUri.query}' : ''}';

  final router = GoRouter(
    initialLocation: initialLocation,
    overridePlatformDefaultLocation: true,
    routes: [
      ShellRoute(
        builder: (context, state, child) => _MfAccess(
          location: state.uri,
          flags: flags,
          child: child,
        ),
        routes: [
          GoRoute(
            path: MfWebPath.prefix,
            builder: (context, state) => const MfExplorePage(),
            routes: [
              GoRoute(
                  path: 'schemes/:isin',
                  builder: (_, s) =>
                      MfSchemeDetailPage(isin: s.pathParameters['isin']!)),
              GoRoute(
                  path: 'onboarding',
                  builder: (_, state) => const MfOnboardingWizardPage()),
              GoRoute(
                  path: 'invest/:isin',
                  builder: (_, s) =>
                      MfInvestPage(isin: s.pathParameters['isin']!)),
              GoRoute(
                  path: 'orders/:orderId',
                  builder: (_, s) =>
                      MfOrderDetailPage(orderId: s.pathParameters['orderId']!)),
              GoRoute(
                  path: 'systematic',
                  builder: (_, s) => MfMandateSipPage(
                      initialIsin: s.uri.queryParameters['isin'])),
              GoRoute(
                  path: 'holdings',
                  builder: (_, state) => const MfHoldingsPage()),
              GoRoute(
                  path: 'history',
                  builder: (_, state) => const MfHistoryPage()),
              GoRoute(
                  path: 'stp-swp',
                  builder: (_, s) =>
                      MfStpSwpPage(initialIsin: s.uri.queryParameters['isin'])),
              GoRoute(
                  path: 'redeem/:isin',
                  builder: (_, s) => MfRedeemPage(
                      isin: s.pathParameters['isin']!,
                      initialUnits:
                          double.tryParse(s.uri.queryParameters['units'] ?? ''),
                      initialFolio: s.uri.queryParameters['folio'])),
              GoRoute(
                  path: 'switch/:isin',
                  builder: (_, s) => MfSwitchPage(
                      fromIsin: s.pathParameters['isin']!,
                      initialUnits:
                          double.tryParse(s.uri.queryParameters['units'] ?? ''),
                      initialFolio: s.uri.queryParameters['folio'])),
            ],
          ),
        ],
      ),
    ],
  );

  auth.stream.listen((state) {
    if (state is Authenticated) {
      unawaited(flags.init(
        config: ConfigService.growthbook,
        attributes: {
          'platform': featureFlagPlatform(),
          'environment': ConfigService.resolvedEnv,
          'id': state.user.id,
        },
      ));
    }
  });
  runApp(
    ProviderScope(
      child: MultiBlocProvider(
        providers: [
          BlocProvider<AuthCubit>.value(value: auth),
          BlocProvider(create: (_) => ThemeCubit(ThemeRepository())),
        ],
        child: BlocBuilder<ThemeCubit, ThemeState>(
          builder: (context, theme) => DesignSystemProvider(
            config: BrandConfig.amDefault(),
            child: MaterialApp.router(
              title: 'Mutual Funds | Asrax',
              routerConfig: router,
              theme: theme.lightTheme,
              darkTheme: theme.darkTheme,
              themeMode: theme.themeMode,
            ),
          ),
        ),
      ),
    ),
  );
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(auth.checkAuthStatus());
  });
}

class _MfAccess extends StatelessWidget {
  const _MfAccess(
      {required this.location, required this.flags, required this.child});

  final Uri location;
  final FeatureFlagService flags;
  final Widget child;

  @override
  Widget build(BuildContext context) => BlocConsumer<AuthCubit, AuthState>(
        listener: (context, state) {
          if (state is Unauthenticated) _login();
        },
        builder: (context, state) {
          if (state is Unauthenticated) {
            return _status('Sign in to view Mutual Funds',
                action: _login, label: 'Sign in');
          }
          if (state is AuthRestoreFailed || state is AuthError) {
            return _status('Could not restore your session',
                action: context.read<AuthCubit>().checkAuthStatus,
                label: 'Retry');
          }
          if (state is! Authenticated)
            return const Center(child: CircularProgressIndicator());
          return StreamBuilder<void>(
            stream: flags.changes,
            builder: (context, snapshot) {
              if (!flags.isReady)
                return const Center(child: CircularProgressIndicator());
              if (!flags.isOn(FeatureFlagKeys.mutualFundsEnabled)) {
                return _status('Mutual Funds is currently unavailable',
                    action: _dashboard, label: 'Back to dashboard');
              }
              return MfShell(onBackToGlobal: _dashboard, child: child);
            },
          );
        },
      );

  void _login() => html.window.location
      .assign(AuthRedirect.loginLocationFromAppUri(location));

  void _dashboard() => html.window.location.assign('/app/dashboard');

  Widget _status(String message,
          {required VoidCallback action, required String label}) =>
      Scaffold(
        body: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(message),
          TextButton(onPressed: action, child: Text(label))
        ])),
      );
}
