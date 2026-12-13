import 'dart:async';

import 'package:am_auth_ui/am_auth_ui.dart';
import 'package:am_common/am_common.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) {
    usePathUrlStrategy();
  }

  await ConfigService.initialize();
  final authCubit = AuthProviders.createAuthCubit();
  unawaited(authCubit.checkAuthStatus());

  final router = GoRouter(
    initialLocation: '/login',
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
    ],
    redirect: (context, state) async {
      final path = state.matchedLocation;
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
    BlocProvider<AuthCubit>.value(
      value: authCubit,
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
