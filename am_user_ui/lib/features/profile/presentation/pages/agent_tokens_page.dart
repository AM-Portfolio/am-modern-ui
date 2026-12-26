import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:am_auth_ui/am_auth_ui.dart';
import 'package:am_design_system/am_design_system.dart';

import '../widgets/agent_token_dialogs.dart';

/// Long-lived tokens that let AI tools and agents act as the signed-in user.
class AgentTokensPage extends StatefulWidget {
  const AgentTokensPage({
    super.key,
    this.canManageOthers = false,
    this.onBackToProfile,
    this.api,
  });

  /// Shows the am-admin section. Identity enforces the permission itself.
  final bool canManageOthers;
  final VoidCallback? onBackToProfile;
  final McpTokensApi? api;

  @override
  State<AgentTokensPage> createState() => _AgentTokensPageState();
}

class _AgentTokensPageState extends State<AgentTokensPage> {
  late final McpTokensApi _api;
  final _search = TextEditingController();

  List<McpTokenModel>? _tokens;
  String? _loadError;
  bool _busy = false;

  List<McpTokenOwner> _found = const [];
  McpTokenOwner? _owner;
  List<McpTokenModel> _ownerTokens = const [];

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? AuthProviders.mcpTokensRemoteDataSource;
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final tokens = _activeFirst(await _api.listTokens());
      if (!mounted) return;
      setState(() {
        _tokens = tokens;
        _loadError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadError = _message(error, 'Could not load your tokens.'));
    }
  }

  List<McpTokenModel> _activeFirst(List<McpTokenModel> tokens) =>
      [...tokens.where((t) => t.isActive), ...tokens.where((t) => !t.isActive)];

  String _message(Object error, String fallback) {
    if (error is DioException) {
      if (error.response?.statusCode == 401) {
        return 'Your session expired. Sign in again.';
      }
      final data = error.response?.data;
      if (data is Map && data['detail'] is String) return data['detail'] as String;
    }
    return fallback;
  }

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// Runs one change at a time and reports a failure.
  Future<void> _run(Future<void> Function() action, String fallback) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      _say(_message(error, fallback));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _create() async {
    final request = await askForNewAgentToken(context);
    if (request == null || !mounted) return;
    await _run(() async {
      final secret = await _api.createToken(
        label: request.label,
        access: request.access,
        ttlDays: request.ttlDays,
      );
      if (mounted) await showAgentTokenSecret(context, secret);
      await _load();
    }, 'Could not create the token.');
  }

  Future<void> _regenerate(McpTokenModel token) async {
    final ok = await confirmAgentTokenChange(
      context,
      title: 'Regenerate ${token.label}?',
      message: 'You get a new value and the current one stops working.',
      action: 'Regenerate',
    );
    if (!ok || !mounted) return;
    await _run(() async {
      // Create first: a failure leaves the current token working.
      final secret = await _api.createToken(
        label: token.label,
        access: token.access,
        ttlDays: token.ttlDays,
      );
      var oldRevoked = true;
      try {
        await _api.revokeToken(token.tokenId);
      } catch (_) {
        oldRevoked = false;
      }
      if (mounted) {
        await showAgentTokenSecret(
          context,
          secret,
          warning: oldRevoked
              ? null
              : 'The old token could not be revoked and still works. '
                  'Revoke it from the list.',
        );
      }
      await _load();
    }, 'Could not regenerate the token.');
  }

  Future<void> _revoke(McpTokenModel token, {McpTokenOwner? owner}) async {
    final ok = await confirmAgentTokenChange(
      context,
      title: 'Revoke ${token.label}?',
      message: owner == null
          ? 'Tools using this token lose access.'
          : "${owner.email}'s tools using this token lose access.",
      action: 'Revoke',
    );
    if (!ok || !mounted) return;
    await _run(() async {
      if (owner == null) {
        await _api.revokeToken(token.tokenId);
        await _load();
      } else {
        await _api.revokeUserToken(owner.id, token.tokenId);
        await _open(owner);
      }
    }, 'Could not revoke the token.');
  }

  Future<void> _findUsers() async {
    final query = _search.text.trim();
    if (query.isEmpty) return;
    await _run(() async {
      final found = await _api.findUsers(query);
      if (!mounted) return;
      setState(() {
        _found = found;
        _owner = null;
      });
      if (found.isEmpty) _say('No user found.');
    }, 'Could not search users.');
  }

  Future<void> _open(McpTokenOwner owner) async {
    final tokens = _activeFirst(await _api.listUserTokens(owner.id));
    if (!mounted) return;
    setState(() {
      _owner = owner;
      _ownerTokens = tokens;
    });
  }

  String _date(double epochSeconds) => DateFormat.yMMMd().format(
        DateTime.fromMillisecondsSinceEpoch((epochSeconds * 1000).round()),
      );

  Widget _tile(McpTokenModel token, {McpTokenOwner? owner}) {
    final used = token.lastUsedAt;
    final details = [
      token.access.label,
      token.status,
      if (used != null) 'last used ${_date(used)}',
      'expires ${_date(token.expiresAt)}',
    ].join(' · ');
    return Card(
      child: ListTile(
        title: Text(token.label),
        subtitle: Text(details),
        trailing: !token.isActive
            ? null
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (owner == null)
                    IconButton(
                      tooltip: 'Regenerate ${token.label}',
                      icon: const Icon(Icons.autorenew_rounded),
                      onPressed: _busy ? null : () => _regenerate(token),
                    ),
                  IconButton(
                    tooltip: 'Revoke ${token.label}',
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: _busy ? null : () => _revoke(token, owner: owner),
                  ),
                ],
              ),
      ),
    );
  }

  List<Widget> _mine() {
    if (_loadError != null) {
      return [
        Text(_loadError!),
        TextButton(onPressed: _load, child: const Text('Retry')),
      ];
    }
    final tokens = _tokens;
    if (tokens == null) {
      return const [Center(child: CircularProgressIndicator())];
    }
    if (tokens.isEmpty) return const [Text('You have no tokens yet.')];
    return [for (final token in tokens) _tile(token)];
  }

  List<Widget> _others() => [
        const SizedBox(height: AppSpacing.xl),
        Text("Another user's tokens",
            style: context.text.sectionTitle(compact: true)),
        const SizedBox(height: AppSpacing.sm),
        TextField(
          controller: _search,
          onSubmitted: (_) => _findUsers(),
          decoration: InputDecoration(
            labelText: 'Email or name',
            suffixIcon: IconButton(
              tooltip: 'Search users',
              icon: const Icon(Icons.search_rounded),
              onPressed: _findUsers,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            for (final user in _found)
              ChoiceChip(
                label: Text(user.email),
                selected: _owner?.id == user.id,
                onSelected: (_) =>
                    _run(() => _open(user), 'Could not load their tokens.'),
              ),
          ],
        ),
        if (_owner != null && _ownerTokens.isEmpty)
          const Text('This user has no tokens.'),
        if (_owner != null)
          for (final token in _ownerTokens) _tile(token, owner: _owner),
      ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                Row(
                  children: [
                    AmBackButton(
                      onPressed: () => Navigator.of(context).canPop()
                          ? Navigator.of(context).pop()
                          : widget.onBackToProfile?.call(),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text('Agent tokens',
                          style: context.text.sectionTitle()),
                    ),
                    FilledButton.icon(
                      onPressed: _busy ? null : _create,
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('New token'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                const Text(
                  'A token lets an AI tool act as you. Treat it like a password.',
                ),
                const SizedBox(height: AppSpacing.md),
                ..._mine(),
                if (widget.canManageOthers) ..._others(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
