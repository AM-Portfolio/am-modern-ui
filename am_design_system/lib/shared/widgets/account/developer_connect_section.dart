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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _row(
          context,
          leading: Icon(Icons.hub_outlined, size: 20, color: context.colors.textPrimary),
          title: 'Connect your AI tools',
          subtitle: url == null
              ? 'Connecting AI tools is not available here yet.'
              : 'A tool signs in as you and asks for your approval first.',
        ),
        if (url != null)
          for (final client in _clients) ...[
            _divider(context),
            Semantics(
              key: ValueKey('mcp-client-${client.name}'),
              container: true,
              button: true,
              expanded: client == _open,
              child: _row(
                context,
                leading: _logo(client),
                title: client.name,
                subtitle: client.method,
                trailing: client == _open
                    ? Icons.expand_less_rounded
                    : Icons.chevron_right_rounded,
                onTap: () => setState(() {
                  _open = client == _open ? null : client;
                  _copied = false;
                }),
              ),
            ),
            if (client == _open) _setup(context, client, url),
          ],
      ],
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

  // Same measures as the rows of the profile page, so the section blends in.
  Widget _row(
    BuildContext context, {
    required Widget leading,
    required String title,
    required String subtitle,
    IconData? trailing,
    VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: context.colors.surface.withValues(alpha: 0.1),
                  borderRadius: AppRadii.input,
                ),
                child: leading,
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
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      subtitle,
                      style: context.text
                          .bodyMuted()
                          .copyWith(color: context.colors.textSecondary),
                    ),
                  ],
                ),
              ),
              if (trailing != null)
                Icon(trailing, size: 20, color: context.colors.divider),
            ],
          ),
        ),
      ),
    );
  }

  Widget _divider(BuildContext context) => Divider(
        height: 1,
        thickness: 1,
        indent: 60,
        color: context.colors.divider,
      );

  Widget _setup(BuildContext context, _Client client, String url) {
    final muted = context.text.bodyMuted().copyWith(color: context.colors.textSecondary);
    final snippet = client.snippet(url);
    return Padding(
      padding: const EdgeInsets.fromLTRB(68, 0, AppSpacing.md, AppSpacing.md),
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
