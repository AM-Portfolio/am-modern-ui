import 'package:dio/dio.dart';

import '../../di/auth_providers.dart';
import 'same_origin_navigation.dart';

const _qaApiBase = String.fromEnvironment(
  'QA_API_BASE',
  defaultValue: '',
);

const _identityApiBase = String.fromEnvironment(
  'IDENTITY_API_BASE',
  defaultValue: '/identity',
);

bool _looksLikeJwt(String? token) {
  if (token == null || token.isEmpty) return false;
  if (token == 'bff_cookie_session' || token.startsWith('web-access-')) {
    return false;
  }
  return token.split('.').length >= 3;
}

bool _isQaTarget(String target) {
  final path = Uri.tryParse(target)?.path ?? '';
  return path == '/qa/ui' || path.startsWith('/qa/ui/');
}

/// After Modern UI login, mint a one-time handoff (when possible) and open
/// the target portal (same-origin `/qa/ui`, `/mkt-portal`, or allowed origin).
Future<void> handoffToPortalAfterLogin(String target) async {
  String? token;
  String? refreshToken;
  try {
    token = await AuthProviders.secureStorageService.getAccessToken(
      checkExpiry: false,
    );
    refreshToken = await AuthProviders.secureStorageService.getRefreshToken();
  } catch (_) {}

  String? handoff;
  if (_looksLikeJwt(token)) {
    try {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 15),
        ),
      );
      if (_isQaTarget(target)) {
        // Empty QA_API_BASE → same-origin /qa (am-dev Traefik).
        final configured = _qaApiBase.trim().replaceAll(RegExp(r'/$'), '');
        final apiBase = configured.isNotEmpty ? configured : '/qa';
        final resp = await dio.post<Map<String, dynamic>>(
          '$apiBase/api/v1/auth/central-handoff-mint',
          data: {'access_token': token},
        );
        final code = resp.data?['handoff'];
        if (code is String && code.isNotEmpty) {
          handoff = code;
        }
      } else {
        final identityBase = _identityApiBase.trim().replaceAll(RegExp(r'/$'), '');
        final resp = await dio.post<Map<String, dynamic>>(
          '$identityBase/auth/handoff/mint',
          options: Options(headers: {'Authorization': 'Bearer $token'}),
          data: {
            if (refreshToken != null && refreshToken.isNotEmpty)
              'refresh_token': refreshToken,
          },
        );
        final code = resp.data?['handoff'];
        if (code is String && code.isNotEmpty) {
          handoff = code;
        }
      }
    } catch (_) {
      // Fall back to existing behavior if mint is unavailable.
    }
  }

  navigateToSameOrigin(
    target,
    accessToken: handoff == null ? token : null,
    handoffCode: handoff,
  );
}

Future<void> handoffToQaPortalAfterLogin(String target) =>
    handoffToPortalAfterLogin(target);
