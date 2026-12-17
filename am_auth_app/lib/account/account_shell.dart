import 'package:am_auth_ui/am_auth_ui.dart';
import 'package:am_common/core/config/env_domains.dart';
import 'package:am_common/features/notifications/presentation/notification_bell.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

/// Central User Account wrapper in `am_auth_app` backed by [AmUserAccountView].
class AccountShell extends StatelessWidget {
  const AccountShell({
    super.key,
    this.redirectUrl,
  });

  final String? redirectUrl;

  String? get _safeRedirect {
    final sanitized = AuthRedirect.sanitize(redirectUrl);
    if (sanitized == null || sanitized.isEmpty) return null;
    final uri = Uri.tryParse(sanitized);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      return null;
    }
    return sanitized;
  }

  void _backToPortal() {
    final safe = _safeRedirect;
    if (safe == null) return;
    final uri = Uri.tryParse(safe);
    if (uri != null && kIsWeb) {
      launchUrl(uri, webOnlyWindowName: '_self');
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthCubit, AuthState>(
      builder: (context, state) {
        if (state is AuthLoading || state is AuthInitial) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (state is! Authenticated) {
          return Scaffold(
            appBar: AppBar(title: const Text('Account')),
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('You are not signed in.'),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () {
                      final returnPath = _safeRedirect != null
                          ? '/account?redirect=${Uri.encodeComponent(_safeRedirect!)}'
                          : '/account';
                      final target = Uri(
                        path: '/login',
                        queryParameters: {'redirect': returnPath},
                      ).toString();
                      context.go(target);
                    },
                    child: const Text('Sign In'),
                  ),
                ],
              ),
            ),
          );
        }

        return AmUserAccountView(
          showScaffold: true,
          mcpUrl: EnvDomains.mcpUrl,
          profile: AmUserAccountProfile(
            userId: state.user.id,
            email: state.user.email,
          ),
          onSignOut: () => context.read<AuthCubit>().logout(),
          themeMode: context.watch<ThemeCubit>().state.themeMode,
          onThemeChanged: (mode) => context.read<ThemeCubit>().setTheme(
                switch (mode) {
                  ThemeMode.system => AppThemeMode.system,
                  ThemeMode.light => AppThemeMode.light,
                  ThemeMode.dark => AppThemeMode.dark,
                },
              ),
          trailingActions: [
            NotificationBell(userId: state.user.id),
            if (_safeRedirect != null)
              TextButton.icon(
                onPressed: _backToPortal,
                icon: const Icon(Icons.arrow_back),
                label: const Text('Back to Portal'),
              ),
          ],
        );
      },
    );
  }
}
