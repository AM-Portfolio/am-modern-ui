import 'dart:async';

import 'package:am_auth_ui/am_auth_ui.dart';
import 'package:am_common/am_common.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';

import 'account/account_shell.dart';
import 'oauth/oauth_consent_page.dart';

Future<void> _loadPortalRedirectsFromConfig() async {
  if (!kIsWeb) return;
  try {
    final resp = await Dio().get<Map<String, dynamic>>('/config.json');
    final data = resp.data;
    if (data == null) return;
    final prefixes = (data['allowedPortalPrefixes'] as List?)
        ?.whereType<String>()
        .toList();
    final origins = (data['allowedPortalOrigins'] as List?)
        ?.whereType<String>()
        .toList();
    AuthRedirect.configureRuntime(
      portalPrefixes: prefixes,
      portalOrigins: origins,
    );
  } catch (_) {}
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) {
    usePathUrlStrategy();
  }

  await ConfigService.initialize();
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
      if (path == '/' || path.isEmpty) {
        return '/login';
      }
      final authState = authCubit.state;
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
    MultiBlocProvider(
      providers: [
        BlocProvider<AuthCubit>.value(value: authCubit),
        BlocProvider<FeatureFlagCubit>(
          create: (_) => FeatureFlagCubit(),
        ),
        BlocProvider<ThemeCubit>(
          create: (_) => ThemeCubit(ThemeRepository()),
        ),
      ],
      child: MaterialApp.router(
        title: 'Asrax Sign In',
        theme: ThemeData(useMaterial3: true, brightness: Brightness.light),
        darkTheme: ThemeData(useMaterial3: true, brightness: Brightness.dark),
        routerConfig: router,
        debugShowCheckedModeBanner: false,
      ),
    ),
  );
}
