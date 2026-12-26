import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:am_auth_ui/am_auth_ui.dart';
import 'package:am_design_system/am_design_system.dart';

typedef NewAgentToken = ({String label, McpTokenAccess access, int ttlDays});

Future<NewAgentToken?> askForNewAgentToken(BuildContext context) =>
    showDialog<NewAgentToken>(
      context: context,
      builder: (_) => const _NewTokenDialog(),
    );

Future<bool> confirmAgentTokenChange(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

/// Shows the secret once. Nothing keeps it after the dialog closes.
Future<void> showAgentTokenSecret(
  BuildContext context,
  String secret, {
  String? warning,
}) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Copy your token now'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('It cannot be shown again.'),
            const SizedBox(height: AppSpacing.sm),
            SelectableText(secret, style: const TextStyle(fontFamily: 'monospace')),
            if (warning != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(warning, style: TextStyle(color: context.colors.statusError)),
            ],
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () => Clipboard.setData(ClipboardData(text: secret)),
            icon: const Icon(Icons.copy_rounded),
            label: const Text('Copy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Done'),
          ),
        ],
      ),
    );

class _NewTokenDialog extends StatefulWidget {
  const _NewTokenDialog();

  @override
  State<_NewTokenDialog> createState() => _NewTokenDialogState();
}

class _NewTokenDialogState extends State<_NewTokenDialog> {
  final _label = TextEditingController();
  McpTokenAccess _access = McpTokenAccess.read;
  int _ttlDays = 90;

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = _label.text.trim();
    return AlertDialog(
      title: const Text('New token'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _label,
              autofocus: true,
              maxLength: 120,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'For example: laptop',
              ),
            ),
            const Text('Access'),
            DropdownButton<McpTokenAccess>(
              value: _access,
              isExpanded: true,
              items: [
                for (final access in McpTokenAccess.values)
                  DropdownMenuItem(value: access, child: Text(access.label)),
              ],
              onChanged: (value) => setState(() => _access = value ?? _access),
            ),
            const SizedBox(height: AppSpacing.sm),
            const Text('Expires after'),
            const SizedBox(height: AppSpacing.xs),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 30, label: Text('30 days')),
                ButtonSegment(value: 90, label: Text('90 days')),
                ButtonSegment(value: 365, label: Text('1 year')),
              ],
              selected: {_ttlDays},
              onSelectionChanged: (s) => setState(() => _ttlDays = s.first),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: label.isEmpty
              ? null
              : () => Navigator.of(context)
                  .pop((label: label, access: _access, ttlDays: _ttlDays)),
          child: const Text('Create'),
        ),
      ],
    );
  }
}
