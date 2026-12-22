import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:am_doc_intelligence_ui/am_doc_intelligence_ui.dart' show StatementImportTracker;
import 'package:am_paper_ui/am_paper_ui.dart' show PaperDeskScreen;
import 'package:am_auth_ui/am_auth_ui.dart';
import 'package:am_common/am_common.dart' as common;
import 'package:am_library/am_library.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:go_router/go_router.dart';

import 'core/di/injection.dart';
import 'core/router/app_router.dart';
import 'core/router/app_routes.dart';
import 'core/router/auth_refresh_listenable.dart';
import 'core/router/product_telemetry_observer.dart';
import 'features/app_update/presentation/mobile_update_gate.dart';

/// Main Application Widget
class AMApp extends ConsumerStatefulWidget {
  const AMApp({super.key, this.launchUri});

  /// Browser URL captured at process start (before bootstrap UI mounts).
  final Uri? launchUri;

  @override
  ConsumerState<AMApp> createState() => _AMAppState();
}

class _AMAppState extends ConsumerState<AMApp> {
  late final AuthCubit _authCubit;
  late final AuthRefreshListenable _authRefresh;
  late final GoRouter _router;
  VoidCallback? _detachRouteListener;
  FlutterExceptionHandler? _previousFlutterOnError;
  bool Function(Object, StackTrace)? _previousPlatformOnError;

  @override
  void initState() {
    super.initState();
    PaperDeskScreen.registerStandaloneFnoOrderBridge();
    _authCubit = getIt<AuthCubit>();
    // Verify/reset deep links own session setup. Running restore in parallel
    // can emit Unauthenticated after confirm and bounce the user to login.
    final launchPath = AppRoutes.normalizePath(
      widget.launchUri?.path.isEmpty == false
          ? widget.launchUri!.path
          : '/',
    );
    final skipSessionRestore = launchPath == AppRoutes.verifyEmail ||
        launchPath == AppRoutes.resetPassword;
    if (!skipSessionRestore) {
      _authCubit.checkAuthStatus();
    }
    unawaited(_captureLaunchReferral());
    _authRefresh = AuthRefreshListenable(_authCubit);
    _router = createAppRouter(
      authCubit: _authCubit,
      refreshListenable: _authRefresh,
      launchUri: widget.launchUri,
    );
    _detachRouteListener = attachProductTelemetryRouteListener(_router);
    CommonLogger.onUserAction = (action, {tag, metadata}) {
      ProductTelemetry.instance.featureAction(
        action,
        tag: tag,
        metadata: metadata,
      );
    };
    _previousFlutterOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      _previousFlutterOnError?.call(details);
      ProductTelemetry.instance.clientError(
        errorType: details.exception.runtimeType.toString(),
      );
    };
    _previousPlatformOnError = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stack) {
      ProductTelemetry.instance.clientError(
        errorType: error.runtimeType.toString(),
      );
      return _previousPlatformOnError?.call(error, stack) ?? false;
    };
  }

  Future<void> _captureLaunchReferral() async {
    final captured = await common.ReferralInstallStore.instance.captureFromUri(
      widget.launchUri,
    );
    if (!captured && kIsWeb) {
      await common.ReferralInstallStore.instance.captureFromUri(Uri.base);
    }
    final pending =
        await common.ReferralInstallStore.instance.pendingReferralCode();
    if (pending != null) {
      ProductTelemetry.instance.featureAction(
        'ref_captured',
        metadata: {'code_len': pending.length},
      );
    }
  }

  @override
  void dispose() {
    _detachRouteListener?.call();
    CommonLogger.onUserAction = null;
    FlutterError.onError = _previousFlutterOnError;
    PlatformDispatcher.instance.onError = _previousPlatformOnError;
    _authRefresh.dispose();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<AuthCubit>.value(value: _authCubit),
        BlocProvider<ThemeCubit>(
          create: (context) => getIt<ThemeCubit>(),
        ),
        BlocProvider<common.StompConnectionCubit>(
          create: (context) => getIt<common.StompConnectionCubit>(),
        ),
        BlocProvider<FeatureFlagCubit>(
          create: (context) => getIt<FeatureFlagCubit>(),
        ),
      ],
      child: BlocListener<AuthCubit, AuthState>(
        listenWhen: (prev, curr) =>
            curr is Authenticated ||
            (prev is Authenticated && curr is! Authenticated),
        listener: (context, state) {
          if (state is Authenticated) {
            unawaited(StatementImportTracker.instance.setUser(state.user.id));
            common.SessionPersistenceService.instance.load(state.user.id);
            ProductTelemetry.instance.sessionStart();
          } else {
            unawaited(StatementImportTracker.instance.setUser(null));
            ProductTelemetry.instance.authLogout();
          }
        },
        child: BlocBuilder<ThemeCubit, ThemeState>(
          builder: (context, themeState) {
            final brand = BrandConfig.amDefault();
            AppConfig.setDefaultApp(
              appName: brand.appName,
              appIcon: brand.appIcon,
            );
            return DesignSystemProvider(
              config: brand,
              child: MaterialApp.router(
                title: brand.appName,
                debugShowCheckedModeBanner: false,
                theme: themeState.lightTheme,
                darkTheme: themeState.darkTheme,
                themeMode: themeState.themeMode,
                builder: (context, child) {
                  final isDark = themeState.themeMode == ThemeMode.dark ||
                      (themeState.themeMode == ThemeMode.system &&
                          WidgetsBinding.instance.platformDispatcher
                                  .platformBrightness ==
                              Brightness.dark);
                  final pageBackground = (isDark
                          ? themeState.darkTheme
                          : themeState.lightTheme)
                      .scaffoldBackgroundColor;
                  BrowserZoomPlatform.setPageBackground(
                    '#${pageBackground.toARGB32().toRadixString(16).substring(2)}',
                  );
                  return MobileUpdateGate(
                    child: BrowserZoomHost(
                      child: child ?? const SizedBox.shrink(),
                    ),
                  );
                },
                localizationsDelegates: const [
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                  // Required by flutter_quill (journal rich text / checklists).
                  FlutterQuillLocalizations.delegate,
                ],
                supportedLocales: const [
                  Locale('en', 'US'),
                ],
                routerConfig: _router,
              ),
            );
          },
        ),
      ),
    );
  }
}
