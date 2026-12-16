import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:am_design_system/core/theme/app_radii.dart';
import 'package:am_design_system/core/theme/app_spacing.dart';
import 'package:am_design_system/core/theme/app_text_styles.dart';
import 'package:am_design_system/core/theme/color_extensions.dart';

/// How one AI tool is pointed at the MCP server.
class _Client {
  const _Client(this.name, this.logo, this.method, this.steps, this.snippet);

  final String name;
  /// The vendor's own icon, taken from its website (file in `brands/`).
  final String logo;
  final String method;
  final List<String> steps;
  final String Function(String url) snippet;
}

String _json(Map<String, Object> value) =>
    const JsonEncoder.withIndent('  ').convert(value);

// Vendors move these menus often; check their docs when updating.
final _clients = <_Client>[
  _Client(
    'Claude',
    'claude.png',
    'Custom connector',
    const [
      'Open Customize, then Connectors.',
      'Click + and choose Add custom connector.',
      'Paste this address and sign in.',
    ],
    (url) => url,
  ),
  _Client(
    'ChatGPT',
    'chatgpt.webp',
    'Developer mode connector',
    const [
      'Turn on Developer mode in ChatGPT settings.',
      'Add a custom MCP connector. Menu names and plan support vary.',
      'Paste this address and choose OAuth.',
    ],
    (url) => url,
  ),
  _Client(
    'Claude Code',
    'claude.png',
    'One terminal command',
    const [
      'Run this command in a terminal.',
      'Type /mcp in Claude Code and sign in.',
    ],
    (url) => 'claude mcp add --transport http asrax $url',
  ),
  _Client(
    'Cursor',
    'cursor.png',
    'Settings file (mcp.json)',
    const [
      'Add this to ~/.cursor/mcp.json.',
      'Use the sign-in prompt next to the server.',
    ],
    (url) => _json({
      'mcpServers': {
        'asrax': {'url': url},
      },
    }),
  ),
  _Client(
    'VS Code',
    'vscode.png',
    'Settings file (.vscode/mcp.json)',
    const [
      'Add this to .vscode/mcp.json.',
      'Allow the sign-in when VS Code asks.',
    ],
    (url) => _json({
      'servers': {
        'asrax': {'type': 'http', 'url': url},
      },
    }),
  ),
];

/// "Connect your AI tools": the MCP server address and setup steps per tool.
///
/// Does not scroll by itself; place it inside the page's scroll view.
class DeveloperConnectSection extends StatefulWidget {
  const DeveloperConnectSection({super.key, required this.mcpUrl});

  /// Null when this environment has no MCP server.
  final String? mcpUrl;

  @override
  State<DeveloperConnectSection> createState() => _DeveloperConnectSectionState();
}

class _DeveloperConnectSectionState extends State<DeveloperConnectSection> {
  _Client? _open;
  bool _copied = false;

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.mcpUrl;
    final accent = Theme.of(context).colorScheme.primary;
    final openClient = url != null ? _open : null;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(
            context,
            title: 'Connect your AI tools',
            subtitle: url == null
                ? 'Connecting AI tools is not available here yet.'
                : 'A tool signs in as you and asks for your approval first.',
          ),
          if (url != null) ...[
            const SizedBox(height: AppSpacing.md),
            LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth;
                final cols = w >= 680 ? 3 : (w >= 420 ? 2 : 1);
                final rows = <Widget>[];
                for (var i = 0; i < _clients.length; i += cols) {
                  if (i > 0) rows.add(const SizedBox(height: AppSpacing.sm));
                  final rowClients = _clients.sublist(
                    i,
                    (i + cols).clamp(0, _clients.length),
                  );
                  rows.add(
                    Row(
                      children: [
                        for (var c = 0; c < cols; c++) ...[
                          if (c > 0) const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: c < rowClients.length
                                ? _toolCard(context, rowClients[c], accent)
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ],
                    ),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: rows,
                );
              },
            ),
            if (openClient != null) ...[
              const SizedBox(height: AppSpacing.md),
              _setup(context, openClient, url),
            ],
          ],
        ],
      ),
    );
  }

  Widget _header(
    BuildContext context, {
    required String title,
    required String subtitle,
  }) {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: context.colors.textPrimary.withValues(alpha: 0.06),
            borderRadius: AppRadii.input,
          ),
          child: Icon(
            Icons.code_rounded,
            size: 20,
            color: context.colors.textPrimary,
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: context.text
                    .sectionTitle(compact: true)
                    .copyWith(color: context.colors.textPrimary),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: context.text
                    .bodyMuted()
                    .copyWith(color: context.colors.textSecondary),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _toolCard(BuildContext context, _Client client, Color accent) {
    final isOpen = client == _open;
    return Semantics(
      key: ValueKey('mcp-client-${client.name}'),
      container: true,
      button: true,
      expanded: isOpen,
      child: Material(
        color: context.colors.textPrimary.withValues(alpha: isOpen ? 0.06 : 0.03),
        borderRadius: AppRadii.input,
        child: InkWell(
          borderRadius: AppRadii.input,
          onTap: () => setState(() {
            _open = isOpen ? null : client;
            _copied = false;
          }),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm + 4,
              vertical: AppSpacing.sm + 2,
            ),
            decoration: BoxDecoration(
              borderRadius: AppRadii.input,
              border: Border.all(
                color: isOpen
                    ? accent.withValues(alpha: 0.5)
                    : context.colors.border.withValues(alpha: 0.08),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: context.colors.surface.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: _logo(client),
                ),
                const SizedBox(width: AppSpacing.sm + 2),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        client.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text
                            .sectionTitle(compact: true)
                            .copyWith(color: context.colors.textPrimary),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        client.method,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text
                            .bodyMuted()
                            .copyWith(
                              fontSize: 12,
                              color: context.colors.textSecondary,
                            ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Icon(
                  isOpen
                      ? Icons.expand_less_rounded
                      : Icons.chevron_right_rounded,
                  size: 20,
                  color: isOpen ? accent : context.colors.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _logo(_Client client) {
    final image = Image.asset(
      'lib/assets/images/brands/${client.logo}',
      package: 'am_design_system',
      width: 20,
      height: 20,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );
    // OpenAI's mark is black: it needs a light backing on dark themes.
    return client.logo == 'chatgpt.webp'
        ? ColoredBox(color: Colors.white, child: image)
        : ClipRRect(borderRadius: BorderRadius.circular(4), child: image);
  }

  Widget _setup(BuildContext context, _Client client, String url) {
    final muted = context.text.bodyMuted().copyWith(color: context.colors.textSecondary);
    final snippet = client.snippet(url);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (index, step) in client.steps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Text('${index + 1}. $step', style: muted),
            ),
          const SizedBox(height: AppSpacing.xs),
          Container(
            padding: const EdgeInsets.only(left: 12),
            decoration: BoxDecoration(
              borderRadius: AppRadii.input,
              border: Border.all(color: context.colors.divider),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: SelectableText(
                      snippet,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        color: context.colors.textPrimary,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: _copied ? 'Copied' : 'Copy setup',
                  onPressed: () => _copy(snippet),
                  icon: Icon(
                    _copied ? Icons.check_rounded : Icons.copy_rounded,
                    size: 16,
                    color: context.colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (_copied)
            Semantics(liveRegion: true, child: Text('Copied', style: muted)),
        ],
      ),
    );
  }
}
