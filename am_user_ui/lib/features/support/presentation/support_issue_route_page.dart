import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:am_auth_ui/am_auth_ui.dart';

import '../data/support_api_service.dart';
import 'support_issue_form_page.dart';

/// Shell-friendly ticket form that owns Dio/auth wiring.
class SupportIssueRoutePage extends StatelessWidget {
  const SupportIssueRoutePage({
    this.issueId,
    this.onClose,
    super.key,
  });

  final String? issueId;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final dio = Dio(
      BaseOptions(
        baseUrl: SupportApiService.baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 30),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        extra: kIsWeb ? const {'withCredentials': true} : null,
      ),
    );
    AuthProviders.attachAuthInterceptor(dio);
    return SupportIssueFormPage(
      api: SupportApiService(dio),
      issueId: issueId,
      onClose: onClose,
    );
  }
}
