import 'dart:html' as html;

import 'auth_redirect.dart';

const _qaTokenKey = 'am_qa_central_token';
const _qaHandoffKey = 'am_qa_handoff_code';

/// Optional absolute QA portal origin for local split ports (e.g. http://localhost:8151).
const _qaPortalOrigin = String.fromEnvironment(
  'QA_PORTAL_ORIGIN',
  defaultValue: '',
);

void navigateToSameOrigin(
  String path, {
  String? accessToken,
  String? handoffCode,
}) {
  if (!AuthRedirect.isPortalTarget(path) && !path.startsWith('/app')) return;

  final token = accessToken?.trim() ?? '';
  final handoff = handoffCode?.trim() ?? '';
  final target = Uri.tryParse(path);
  final isQa =
      target != null &&
      (target.path == '/qa/ui' || target.path.startsWith('/qa/ui/'));

  if (isQa) {
    if (token.isNotEmpty) {
      try {
        html.window.sessionStorage[_qaTokenKey] = token;
      } catch (_) {}
    }
    if (handoff.isNotEmpty) {
      try {
        html.window.sessionStorage[_qaHandoffKey] = handoff;
      } catch (_) {}
    }
  }

  if (target != null && target.hasScheme && AuthRedirect.isAllowedPortalOrigin(target)) {
    final qp = <String, String>{
      ...target.queryParameters,
      if (handoff.isNotEmpty) 'handoff': handoff,
    };
    html.window.location.assign(
      target.replace(queryParameters: qp.isEmpty ? null : qp).toString(),
    );
    return;
  }

  if (isQa && _qaPortalOrigin.isNotEmpty) {
    // Local Flutter portal is rooted at /login (no /qa ingress prefix).
    final qp = <String, String>{
      ...target.queryParameters,
      'qa_sso': '1',
      if (handoff.isNotEmpty) 'handoff': handoff,
      // Cross-origin sessionStorage is unavailable; fall back to query JWT.
      if (handoff.isEmpty && token.isNotEmpty) 'am_token': token,
    };
    final dest = Uri.parse(_qaPortalOrigin).replace(
      path: '/login',
      queryParameters: qp,
    );
    html.window.location.assign(dest.toString());
    return;
  }

  final resolved = Uri.base.resolve(path);
  final qp = Map<String, String>.from(resolved.queryParameters);
  if (isQa) {
    qp['qa_sso'] = '1';
  }
  if (handoff.isNotEmpty) {
    qp['handoff'] = handoff;
  }
  html.window.location.assign(
    resolved.replace(queryParameters: qp.isEmpty ? null : qp).toString(),
  );
}
