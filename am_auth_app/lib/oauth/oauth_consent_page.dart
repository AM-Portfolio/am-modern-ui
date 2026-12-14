import 'dart:ui';

import 'package:am_common/am_common.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Glassmorphic OAuth 2.1 consent screen backed by `am_design_system` and global theme.
class OAuthConsentPage extends StatefulWidget {
  const OAuthConsentPage({super.key, this.consentToken});

  final String? consentToken;

  @override
  State<OAuthConsentPage> createState() => _OAuthConsentPageState();
}

class _OAuthConsentPageState extends State<OAuthConsentPage> {
  final Dio _dio = Dio();
  bool _loading = true;
  bool _submitting = false;
  String? _error;
  String _clientName = 'MCP Client';
  String _resource = 'Asrax MCP Gateway';
  String _userEmail = '';
  String _selectedTier = 'read';

  String get _identityBase => EnvDomains.auth.replaceAll(RegExp(r'/$'), '');

  @override
  void initState() {
    super.initState();
    _loadSession();
  }

  Future<void> _loadSession() async {
    final token = widget.consentToken?.trim() ?? '';
    if (token.isEmpty) {
      setState(() {
        _loading = false;
        _error = 'Missing consent token.';
      });
      return;
    }
    try {
      final resp = await _dio.get<Map<String, dynamic>>(
        '$_identityBase/oauth/consent/$token',
      );
      final data = resp.data ?? {};
      if (!mounted) return;
      setState(() {
        _clientName = (data['client_name'] as String?) ?? _clientName;
        _resource = (data['resource'] as String?) ?? _resource;
        _userEmail = (data['user_email'] as String?) ?? '';
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Consent session expired. Please reconnect from your MCP client.';
      });
    }
  }

  Future<void> _submit(String decision) async {
    final token = widget.consentToken?.trim() ?? '';
    if (token.isEmpty || _submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final resp = await _dio.post<Map<String, dynamic>>(
        '$_identityBase/oauth/authorize/consent',
        data: {
          'consent_token': token,
          'decision': decision,
          'access_tier': _selectedTier,
        },
      );
      final redirectUrl = resp.data?['redirect_url'] as String?;
      if (redirectUrl != null && redirectUrl.isNotEmpty) {
        final uri = Uri.tryParse(redirectUrl);
        if (uri != null) {
          await launchUrl(uri, webOnlyWindowName: '_self');
          return;
        }
      }
      if (mounted) {
        setState(() => _error = 'Missing callback redirect URL.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Authorization failed or expired.');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: BackdropFilter(
                filter: ImageFilter.blur(
                  sigmaX: AppGlassmorphism.defaultGlassBlur,
                  sigmaY: AppGlassmorphism.defaultGlassBlur,
                ),
                child: Container(
                  decoration: AppGlassmorphism.glassCard(
                    isDark: isDark,
                    borderRadius: 20,
                  ),
                  padding: const EdgeInsets.all(28),
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : _buildContent(theme),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(ThemeData theme) {
    if (_error != null && _userEmail.isEmpty) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline, size: 40, color: theme.colorScheme.error),
          const SizedBox(height: 12),
          Text(_error!, style: theme.textTheme.bodyLarge, textAlign: TextAlign.center),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: theme.colorScheme.primaryContainer,
              child: Icon(Icons.verified_user_outlined,
                  color: theme.colorScheme.onPrimaryContainer),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Authorize $_clientName',
                      style: theme.textTheme.titleLarge),
                  Text('Choose what this AI connector can access',
                      style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_userEmail.isNotEmpty)
          Text('Signed in as $_userEmail', style: theme.textTheme.bodyMedium),
        Text('Target: $_resource', style: theme.textTheme.bodySmall),
        const Divider(height: 28),
        RadioGroup<String>(
          groupValue: _selectedTier,
          onChanged: (v) {
            if (!_submitting && v != null) setState(() => _selectedTier = v);
          },
          child: Column(
            children: [
              _tierTile(
                theme: theme,
                value: 'read',
                title: 'Read Only',
                badge: 'Recommended',
                badgeColor: Colors.teal,
                subtitle:
                    'View portfolio holdings, market insights, agent skills, and status. Cannot create, modify, or delete data.',
                permissions: const ['Read: ON', 'Create: OFF', 'Write/Delete: OFF'],
                tools: const ['list_skills', 'get_skill', 'list_agents', 'get_agent'],
              ),
              const SizedBox(height: 8),
              _tierTile(
                theme: theme,
                value: 'create_read',
                title: 'Create & Read',
                badge: 'Standard',
                badgeColor: Colors.amber.shade700,
                subtitle:
                    'Everything in Read Only, plus create marketing drafts, content packs, and QA test runs. Cannot delete or execute trades.',
                permissions: const ['Read: ON', 'Create: ON', 'Write/Delete: OFF'],
                tools: const ['list_skills', 'list_agents', 'mkt-agent drafts', 'qa-agent runs'],
              ),
              const SizedBox(height: 8),
              _tierTile(
                theme: theme,
                value: 'full',
                title: 'Full Access',
                badge: 'High Privilege',
                badgeColor: theme.colorScheme.error,
                subtitle:
                    'Full read, write, modify, and delete access across portfolio, trades, orders, and connected agent tools.',
                permissions: const ['Read: ON', 'Create: ON', 'Write/Delete: ON'],
                tools: const ['All mkt-agent', 'All qa-agent', 'fin-agent & orders', 'hub_status & admin'],
              ),
            ],
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        ],
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _submitting ? null : () => _submit('deny'),
                child: const Text('Deny'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: _submitting ? null : () => _submit('allow'),
                child: _submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Allow Access'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _tierTile({
    required ThemeData theme,
    required String value,
    required String title,
    required String badge,
    required Color badgeColor,
    required String subtitle,
    required List<String> permissions,
    required List<String> tools,
  }) {
    final selected = _selectedTier == value;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: selected
              ? theme.colorScheme.primary
              : theme.dividerColor.withValues(alpha: 0.35),
          width: selected ? 1.5 : 1,
        ),
      ),
      child: RadioListTile<String>(
        value: value,
        title: Row(
          children: [
            Text(title, style: theme.textTheme.titleSmall),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                badge,
                style: theme.textTheme.labelSmall?.copyWith(color: badgeColor),
              ),
            ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(subtitle, style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final p in permissions)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    label: Text(p, style: theme.textTheme.labelSmall),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Tools: ${tools.join(' • ')}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
