import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:am_auth_ui/am_auth_ui.dart';
import 'package:am_design_system/am_design_system.dart';

import '../data/support_api_service.dart';
import 'support_issue_form_page.dart';

/// Shell-friendly ticket form that owns Dio/auth wiring (create + legacy full-page).
class SupportIssueRoutePage extends StatelessWidget {
  const SupportIssueRoutePage({
    this.issueId,
    this.onClose,
    this.initialModule,
    this.initialTitle,
    this.initialPresetId,
    super.key,
  });

  final String? issueId;
  final VoidCallback? onClose;
  final String? initialModule;
  final String? initialTitle;
  final String? initialPresetId;

  @override
  Widget build(BuildContext context) {
    final uri = Uri.base;
    final module = initialModule ?? uri.queryParameters['module'];
    final title = initialTitle ?? uri.queryParameters['title'];
    final presetId = initialPresetId ?? uri.queryParameters['presetId'];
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
    return ColoredBox(
      color: context.colors.scaffoldBackground,
      child: SupportIssueFormPage(
        api: SupportApiService(dio),
        issueId: issueId,
        onClose: onClose,
        initialModule: module,
        initialTitle: title,
        initialPresetId: presetId,
      ),
    );
  }
}
