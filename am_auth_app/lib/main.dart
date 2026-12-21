import 'dart:async';

import 'package:am_auth_ui/am_auth_ui.dart';
import 'package:am_common/am_common.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';

import 'account/account_shell.dart';
import 'oauth/oauth_consent_page.dart';

/// Where this app's own `config*.json` is served. The pod shares its host with
/// am_app, which owns `/config.json`, so the Docker build passes `/auth-ui/`.
const _configBase = String.fromEnvironment(
  'CONFIG_BASE_PATH',
  defaultValue: '/',
);

Future<void> _loadPortalRedirectsFromConfig() async {
  if (!kIsWeb) return;
  try {
    const timeout = Duration(seconds: 3);
    final resp = await Dio(
      BaseOptions(connectTimeout: timeout, receiveTimeout: timeout),
    ).get<Map<String, dynamic>>('${_configBase}config.json');
    final data = resp.data;
    if (data == null) return;
    final prefixes =
        (data['allowedPortalPrefixes'] as List?)?.whereType<String>().toList();
    final origins =
        (data['allowedPortalOrigins'] as List?)?.whereType<String>().toList();
    final env = (data['env'] as String?)?.trim().toLowerCase() ?? '';
    final isLocalHost =
        Uri.base.host == 'localhost' || Uri.base.host == '127.0.0.1';
    AuthRedirect.configureRuntime(
      portalPrefixes: prefixes,
      portalOrigins: origins,
      allowLocalhost: env == 'dev' || env == 'local' || isLocalHost,
    );
  } catch (_) {}
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) {
    usePathUrlStrategy();
  }

  await ConfigService.initialize(assetBase: _configBase);
  await _loadPortalRedirectsFromConfig();
  final authCubit = AuthProviders.createAuthCubit();
  unawaited(authCubit.checkAuthStatus());

  final rawPath = Uri.base.path.isEmpty ? '/login' : Uri.base.path;
  final normPath = rawPath.startsWith('/auth-ui/')
      ? rawPath.substring('/auth-ui'.length)
      : rawPath;
  final initialLoc = kIsWeb
      ? '$normPath${Uri.base.hasQuery ? '?${Uri.base.query}' : ''}'
      : '/login';

  final router = GoRouter(
    initialLocation: initialLoc,
    overridePlatformDefaultLocation: kIsWeb,
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => LoginPage(routeUri: state.uri),
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) => const RegisterPage(),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => const ForgotPasswordPage(),
      ),
      GoRoute(
        path: '/reset-password',
        builder: (context, state) => ResetPasswordPage(
          resetToken: state.uri.queryParameters['token'],
          resetCode: state.uri.queryParameters['c'],
        ),
      ),
      GoRoute(
        path: '/verify-email',
        builder: (context, state) => VerifyEmailPage(
          token: state.uri.queryParameters['token'],
          code: state.uri.queryParameters['c'],
        ),
      ),
      GoRoute(
        path: '/account',
        builder: (context, state) => AccountShell(
          redirectUrl: state.uri.queryParameters['redirect'],
        ),
      ),
      GoRoute(
        path: '/profile',
        builder: (context, state) => AccountShell(
          redirectUrl: state.uri.queryParameters['redirect'],
        ),
      ),
      GoRoute(
        path: '/oauth/consent',
        builder: (context, state) => OAuthConsentPage(
          consentToken: state.uri.queryParameters['consent_token'],
        ),
      ),
    ],
    redirect: (context, state) async {
      var path = state.matchedLocation;
      if (path.startsWith('/auth-ui/')) {
        path = path.substring('/auth-ui'.length);
        final q = state.uri.hasQuery ? '?${state.uri.query}' : '';
        return '$path$q';
      }
      if (path == '/' || path == '/auth-ui' || path.isEmpty) {
        final q = state.uri.hasQuery ? '?${state.uri.query}' : '';
        return '/login$q';
      }
      final authState = authCubit.state;
      // `/app...` belongs to am_app; LoginPage may `context.go` there.
      if (kIsWeb && authState is Authenticated && path.startsWith('/app')) {
        navigateToSameOrigin(state.uri.toString());
        return null;
      }
      if (authState is Authenticated && path == '/login') {
        final target = AuthRedirect.postLoginLocation(state.uri);
        if (kIsWeb && AuthRedirect.isPortalTarget(target)) {
          await handoffToPortalAfterLogin(target);
          return null;
        }
        // When authenticated on the standalone auth pod with a /app target,
        // navigate same-origin to am_app.
        if (kIsWeb && target.startsWith('/app')) {
          navigateToSameOrigin(target);
          return null;
        }
      }
      return null;
    },
  );

  runApp(
    ProviderScope(
      child: MultiBlocProvider(
        providers: [
          BlocProvider<AuthCubit>.value(value: authCubit),
          BlocProvider<FeatureFlagCubit>(
            create: (_) => FeatureFlagCubit(),
          ),
          BlocProvider<ThemeCubit>(
            create: (_) => ThemeCubit(ThemeRepository()),
          ),
        ],
        child: BlocBuilder<ThemeCubit, ThemeState>(
          builder: (context, themeState) => MaterialApp.router(
            title: 'Asrax Sign In',
            theme: ThemeData(useMaterial3: true, brightness: Brightness.light),
            darkTheme:
                ThemeData(useMaterial3: true, brightness: Brightness.dark),
            themeMode: themeState.themeMode,
            routerConfig: router,
            debugShowCheckedModeBanner: false,
          ),
        ),
      ),
    ),
  );
}
