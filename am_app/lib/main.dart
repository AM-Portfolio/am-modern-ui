import 'dart:async';

import 'package:am_chart_ui/am_chart_ui.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get_it/get_it.dart';
import 'url_strategy_noop.dart'
    if (dart.library.html) 'package:flutter_web_plugins/url_strategy.dart';
import 'package:am_common/am_common.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:am_library/core/services/web_session_change.dart';

import 'core/di/injection.dart';
import 'app.dart';
import 'features/chart/market_sdk_chart_providers.dart';
import 'features/chart/portfolio_wealth_chart_provider.dart';
import 'presentation/splash/app_splash_screen.dart';

// Workflow CI verification trigger for Web, Android, and iOS builds
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  BootTrace.configure();

  // Capture before any MaterialApp mounts — a bootstrap `home:` route can
  // rewrite the browser path to `/` and drop auth deep links.
  final Uri? launchUri = kIsWeb ? Uri.base : null;

  ErrorWidget.builder = (details) => Material(
        color: const Color(0xFF1E1E2E),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: SelectableText(
              'UI error:\n${details.exceptionAsString()}\n\n${details.stack}',
              style: const TextStyle(color: Colors.redAccent, fontSize: 13),
            ),
          ),
        ),
      );

  if (kIsWeb) {
    usePathUrlStrategy();
    reloadOnWebSessionChange();
  }

  // App-wide live Market SDK + portfolio-wealth history (PORTFOLIO:… symbols).
  // Without the wealth wrapper, market analytics returns empty bars for
  // portfolio selections ("No chart data" on Market → Chart).
  final marketHistorical = MarketSdkHistoricalProvider();
  runApp(ProviderScope(
    overrides: [
      chartHistoricalProvider.overrideWithValue(
        PortfolioWealthHistoricalProvider(
          market: marketHistorical,
          getPortfolioClient: () async {
            final base = ConfigService.config.api.portfolio.baseUrl;
            return ApiClient(baseUrl: base, category: 'PORTFOLIO');
          },
        ),
      ),
      chartMarketProvider.overrideWithValue(MarketSdkMarketDataProvider()),
    ],
    child: _BootstrapApp(launchUri: launchUri),
  ));
}

class _BootstrapApp extends StatefulWidget {
  const _BootstrapApp({this.launchUri});

  final Uri? launchUri;

  @override
  State<_BootstrapApp> createState() => _BootstrapAppState();
}

class _BootstrapAppState extends State<_BootstrapApp> {
  static const _minimumSplashDuration = Duration(seconds: 2);

  Widget? _app;
  String? _error;
  bool _minimumSplashComplete = false;
  bool _initializationComplete = false;

  @override
  void initState() {
    super.initState();
    _initialize();
    if (!kIsWeb) {
      _enforceMinimumSplashTime();
    } else {
      _minimumSplashComplete = true;
    }
  }

  Future<void> _initialize() async {
    try {
      await ConfigService.initialize();
      final captured =
          await ReferralInstallStore.instance.captureFromUri(widget.launchUri);
      if (!captured && kIsWeb) {
        await ReferralInstallStore.instance.captureFromUri(Uri.base);
      }
      await configureCoreDependencies();
      await configureFeatureDependencies();
      // Fire-and-forget: GrowthBook has no request timeout of its own and
      // can be slow or unreachable. Product flags fail closed until it
      // resolves — the rest of the app (including login) must not wait on
      // it. Screens read flags reactively via FeatureFlagService.changes /
      // featureFlagProvider, so they pick up the real values whenever the
      // SDK finishes, whether that's before or after first paint.
      unawaited(
        GetIt.instance<FeatureFlagService>().init(
          config: ConfigService.growthbook,
          attributes: {
            'platform': featureFlagPlatform(),
            'environment': ConfigService.resolvedEnv,
          },
        ),
      );
      unawaited(GetIt.instance<OfflineSyncEngine>().start());
      if (!mounted) return;
      setState(() {
        _app = AMApp(launchUri: widget.launchUri);
        _initializationComplete = true;
      });

      SchedulerBinding.instance.addPostFrameCallback((_) {
        BootTrace.instance.mark('first_flutter_frame');
        BootRumCollector.instance.schedulePublish(
          delay: const Duration(seconds: 6),
        );
        BootTrace.instance.scheduleSummary(
          delay: const Duration(seconds: 6),
        );
      });
    } catch (error, stackTrace) {
      debugPrint('AMApp startup failed: $error\n$stackTrace');
      if (!mounted) return;
      setState(() => _error = '$error\n\n$stackTrace');
    }
  }

  Future<void> _enforceMinimumSplashTime() async {
    await Future<void>.delayed(_minimumSplashDuration);
    if (!mounted) return;
    setState(() => _minimumSplashComplete = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Directionality(
        textDirection: TextDirection.ltr,
        child: Material(
          color: const Color(0xFF1E1E2E),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: SelectableText(
                'App failed to start:\n\n$_error',
                style: const TextStyle(color: Colors.white70, fontSize: 14),
              ),
            ),
          ),
        ),
      );
    }

    final canEnterApp = _minimumSplashComplete && _initializationComplete;

    if (!canEnterApp || _app == null) {
      if (kIsWeb) {
        final path = widget.launchUri?.path ?? '';
        final restoring = path.startsWith('/app/');
        // Avoid MaterialApp(home:) — it can clobber the browser URL to `/`.
        // Theme follows OS so dark/light monograms resolve correctly pre-app.
        final brightness =
            WidgetsBinding.instance.platformDispatcher.platformBrightness;
        return Directionality(
          textDirection: TextDirection.ltr,
          child: Theme(
            data: ThemeData(
              brightness: brightness,
              useMaterial3: true,
            ),
            child: Material(
              child: AmSessionStatusView(
                title: restoring
                    ? 'Restoring your session…'
                    : 'Starting AM Investment Platform…',
                subtitle: restoring
                    ? 'Signing you back into AM securely'
                    : 'Preparing your workspace',
                tone: restoring
                    ? AmSessionStatusTone.restoring
                    : AmSessionStatusTone.starting,
              ),
            ),
          ),
        );
      }

      return const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: Color(0xFF0B0F18),
          body: AppSplashScreen(),
        ),
      );
    }

    return _app!;
  }
}
