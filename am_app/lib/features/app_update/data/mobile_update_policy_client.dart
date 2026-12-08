import 'package:am_common/am_common.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// The supported update actions returned by am-user-platform.
enum MobileUpdateMode { off, optional, required }

/// A release rule fetched before authentication. It contains no user data.
class MobileUpdatePolicy {
  const MobileUpdatePolicy({
    required this.revision,
    required this.mode,
    required this.latestVersion,
    required this.latestBuild,
    required this.minSupportedBuild,
    this.storeUrl,
    this.message,
  });

  final String revision;
  final MobileUpdateMode mode;
  final String latestVersion;
  final int latestBuild;
  final int minSupportedBuild;
  final String? storeUrl;
  final String? message;

  factory MobileUpdatePolicy.fromJson(Map<String, dynamic> json) {
    final mode = switch (json['mode']) {
      'optional' => MobileUpdateMode.optional,
      'required' => MobileUpdateMode.required,
      _ => MobileUpdateMode.off,
    };
    return MobileUpdatePolicy(
      revision: json['revision'] as String? ?? 'unknown',
      mode: mode,
      latestVersion: json['latest_version'] as String? ?? '',
      latestBuild: (json['latest_build'] as num?)?.toInt() ?? 0,
      minSupportedBuild: (json['min_supported_build'] as num?)?.toInt() ?? 0,
      storeUrl: json['store_url'] as String?,
      message: json['message'] as String?,
    );
  }
}

/// The policy evaluated against the version currently installed on the device.
class MobileUpdateDecision {
  const MobileUpdateDecision({
    required this.policy,
    required this.installedVersion,
    required this.installedBuild,
  });

  final MobileUpdatePolicy policy;
  final String installedVersion;
  final int installedBuild;

  /// Soft reminder: optional mode, inside the supported window, behind latest.
  bool get shouldOfferUpdate {
    if (policy.mode != MobileUpdateMode.optional) return false;
    if (isUpdateRequired) return false;
    return policy.latestBuild > installedBuild;
  }

  /// Force when below effective min under optional or required (Rule B).
  bool get isUpdateRequired {
    if (policy.mode == MobileUpdateMode.off) return false;
    if (policy.mode != MobileUpdateMode.optional &&
        policy.mode != MobileUpdateMode.required) {
      return false;
    }
    return policy.minSupportedBuild > installedBuild;
  }

  bool get shouldPrompt => shouldOfferUpdate || isUpdateRequired;
}

/// Fetches the environment-specific mobile release policy.
///
/// This is intentionally non-blocking: if the service is unavailable, the app
/// keeps opening and retries on its next launch. The presentation layer decides
/// whether an optional or required update prompt should be displayed.
class MobileUpdatePolicyClient {
  MobileUpdatePolicyClient({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(connectTimeout: const Duration(seconds: 5)),
            );

  final Dio _dio;

  static bool get _isMobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static String get _platform =>
      defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';

  static String get _channel =>
      ConfigService.resolvedEnv == 'prod' ? 'production' : 'internal';

  Future<MobileUpdatePolicy?> fetch() async {
    if (!_isMobile || EnvDomains.apiBase.isEmpty) return null;

    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '${EnvDomains.apiBase}/v1/user-platform/mobile/update-policy',
        queryParameters: {'platform': _platform, 'channel': _channel},
        options: Options(
          receiveTimeout: const Duration(seconds: 5),
        ),
      );
      final payload = response.data?['data'];
      if (payload is! Map<String, dynamic>) {
        AppLogger.warning(
          'Mobile update policy response was missing data',
          tag: 'MobileUpdatePolicy',
        );
        return null;
      }
      return MobileUpdatePolicy.fromJson(payload);
    } on DioException catch (error) {
      AppLogger.warning(
        'Mobile update policy request failed: ${error.message}',
        tag: 'MobileUpdatePolicy',
      );
      return null;
    } catch (error) {
      AppLogger.warning(
        'Mobile update policy response was invalid: $error',
        tag: 'MobileUpdatePolicy',
      );
      return null;
    }
  }

  Future<MobileUpdateDecision?> check() async {
    if (!_isMobile) return null;

    final policy = await fetch();
    if (policy == null) return null;

    try {
      final package = await PackageInfo.fromPlatform();
      final installedBuild = int.tryParse(package.buildNumber) ?? 0;
      final decision = decide(
        policy: policy,
        installedVersion: package.version,
        installedBuild: installedBuild,
      );
      _logDecision(decision);
      return decision;
    } catch (error) {
      AppLogger.warning(
        'Could not read the installed app version: $error',
        tag: 'MobileUpdatePolicy',
      );
      return null;
    }
  }

  @visibleForTesting
  static MobileUpdateDecision decide({
    required MobileUpdatePolicy policy,
    required String installedVersion,
    required int installedBuild,
  }) =>
      MobileUpdateDecision(
        policy: policy,
        installedVersion: installedVersion,
        installedBuild: installedBuild,
      );

  static void _logDecision(MobileUpdateDecision decision) {
    AppLogger.info(
      'Mobile update policy received: revision=${decision.policy.revision}, '
      'mode=${decision.policy.mode.name}, '
      'installedBuild=${decision.installedBuild}, '
      'latestBuild=${decision.policy.latestBuild}, '
      'minimumBuild=${decision.policy.minSupportedBuild}, '
      'prompt=${decision.shouldPrompt}',
      tag: 'MobileUpdatePolicy',
    );
  }
}
