import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/mobile_update_policy_client.dart';

/// Displays a release-policy prompt above every app route.
///
/// An optional update may be skipped only for this launch. On the next app
/// launch the policy is read again, so an older installed app is reminded
/// again. A required update has no skip action.
class MobileUpdateGate extends StatefulWidget {
  const MobileUpdateGate({
    required this.child,
    super.key,
    this.client,
  });

  final Widget child;
  final MobileUpdatePolicyClient? client;

  @override
  State<MobileUpdateGate> createState() => _MobileUpdateGateState();
}

class _MobileUpdateGateState extends State<MobileUpdateGate> {
  MobileUpdateDecision? _decision;
  bool _dismissedForLaunch = false;
  bool _openingStore = false;
  String? _launchError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadPolicy());
  }

  Future<void> _loadPolicy() async {
    final decision =
        await (widget.client ?? MobileUpdatePolicyClient()).check();
    if (!mounted || decision == null || !decision.shouldPrompt) return;
    setState(() => _decision = decision);
  }

  Future<void> _openStore() async {
    final url = _decision?.policy.storeUrl?.trim();
    if (url == null || url.isEmpty) {
      setState(() {
        _launchError =
            'This update is not available from a store yet. Please try again later.';
      });
      return;
    }

    setState(() {
      _openingStore = true;
      _launchError = null;
    });
    try {
      final opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) {
        setState(() => _launchError = 'Could not open the update link.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _launchError = 'Could not open the update link.');
      }
    } finally {
      if (mounted) setState(() => _openingStore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final decision = _decision;
    final showPrompt =
        decision != null && decision.shouldPrompt && !_dismissedForLaunch;

    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (showPrompt)
          _UpdatePrompt(
            decision: decision,
            openingStore: _openingStore,
            launchError: _launchError,
            onUpdate: _openStore,
            onSkip: decision.isUpdateRequired
                ? null
                : () => setState(() => _dismissedForLaunch = true),
          ),
      ],
    );
  }
}

class _UpdatePrompt extends StatelessWidget {
  const _UpdatePrompt({
    required this.decision,
    required this.openingStore,
    required this.onUpdate,
    required this.onSkip,
    this.launchError,
  });

  final MobileUpdateDecision decision;
  final bool openingStore;
  final Future<void> Function() onUpdate;
  final VoidCallback? onSkip;
  final String? launchError;

  @override
  Widget build(BuildContext context) {
    final required = decision.isUpdateRequired;
    final policy = decision.policy;
    final colorScheme = Theme.of(context).colorScheme;

    return Material(
      color: Colors.black54,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      required ? Icons.system_security_update : Icons.update,
                      color: colorScheme.primary,
                      size: 40,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      required ? 'Update required' : 'A new update is ready',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      required
                          ? 'Update AM Investment to continue using the app.'
                          : 'Update AM Investment for the latest improvements.',
                      textAlign: TextAlign.center,
                    ),
                    if (policy.latestVersion.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Version ${policy.latestVersion}',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                    if (policy.message?.trim().isNotEmpty == true) ...[
                      const SizedBox(height: 12),
                      Text(policy.message!, textAlign: TextAlign.center),
                    ],
                    if (launchError != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        launchError!,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colorScheme.error),
                      ),
                    ],
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: openingStore ? null : onUpdate,
                      child: openingStore
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Update now'),
                    ),
                    if (onSkip != null) ...[
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: onSkip,
                        child: const Text('Skip for now'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
