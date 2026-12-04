import 'dart:ui';

import 'package:am_design_system/am_design_system.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/mobile_update_policy_client.dart';

/// Displays a release-policy prompt above every app route.
///
/// Soft (optional) updates may be dismissed for this launch via Later or close.
/// Mandatory (force) updates show Update Now only — no Later and no close.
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

  void _dismissForLaunch() {
    setState(() => _dismissedForLaunch = true);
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
            onDismiss: decision.isUpdateRequired ? null : _dismissForLaunch,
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
    required this.onDismiss,
    this.launchError,
  });

  final MobileUpdateDecision decision;
  final bool openingStore;
  final Future<void> Function() onUpdate;
  final VoidCallback? onDismiss;
  final String? launchError;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final primary = colors.actionPrimaryBg;
    final onPrimary = colors.actionPrimaryFg;
    final canDismiss = onDismiss != null;
    final policy = decision.policy;

    return Material(
      color: Colors.transparent,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Scrim + soft primary ambient (theme-synced, no hardcoded galaxy asset).
          DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.55),
              gradient: RadialGradient(
                center: const Alignment(0, -0.2),
                radius: 1.1,
                colors: [
                  primary.withValues(alpha: 0.22),
                  Colors.black.withValues(alpha: 0.65),
                ],
              ),
            ),
          ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(
                      sigmaX: AppGlassmorphism.defaultGlassBlur,
                      sigmaY: AppGlassmorphism.defaultGlassBlur,
                    ),
                    child: DecoratedBox(
                      decoration: AppGlassmorphism.glassCard(
                        borderRadius: 28,
                        blur: 20,
                        isDark: context.isDark,
                        borderColor: Colors.white.withValues(alpha: 0.14),
                        gradientColors: [
                          colors.cardSurface.withValues(alpha: 0.78),
                          colors.surface.withValues(alpha: 0.62),
                          primary.withValues(alpha: 0.18),
                        ],
                      ).copyWith(
                        boxShadow: [
                          BoxShadow(
                            color: primary.withValues(alpha: 0.35),
                            blurRadius: 28,
                            spreadRadius: 1,
                            offset: const Offset(0, 10),
                          ),
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.35),
                            blurRadius: 24,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      child: Stack(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(28, 36, 28, 28),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _OrbitalUpdateIcon(primary: primary),
                                const SizedBox(height: 28),
                                _UpdateTitle(primary: primary),
                                const SizedBox(height: 12),
                                Text(
                                  'Get the latest improvements and new features.',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(
                                        color: colors.textSecondary,
                                        height: 1.4,
                                      ),
                                ),
                                if (policy.latestVersion.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    'Version ${policy.latestVersion}',
                                    textAlign: TextAlign.center,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(color: colors.textMuted),
                                  ),
                                ],
                                if (policy.message?.trim().isNotEmpty ==
                                    true) ...[
                                  const SizedBox(height: 12),
                                  Text(
                                    policy.message!,
                                    textAlign: TextAlign.center,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(color: colors.textSecondary),
                                  ),
                                ],
                                if (launchError != null) ...[
                                  const SizedBox(height: 12),
                                  Text(
                                    launchError!,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: colors.statusError),
                                  ),
                                ],
                                const SizedBox(height: 28),
                                _UpdateNowButton(
                                  primary: primary,
                                  onPrimary: onPrimary,
                                  opening: openingStore,
                                  onPressed: openingStore ? null : onUpdate,
                                ),
                                if (canDismiss) ...[
                                  const SizedBox(height: 14),
                                  TextButton(
                                    onPressed: onDismiss,
                                    child: Text(
                                      'Later',
                                      style: TextStyle(
                                        color: colors.textSecondary,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (canDismiss)
                            Positioned(
                              top: 10,
                              right: 10,
                              child: Material(
                                color: Colors.white.withValues(alpha: 0.08),
                                shape: const CircleBorder(),
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: onDismiss,
                                  child: Padding(
                                    padding: const EdgeInsets.all(8),
                                    child: Icon(
                                      Icons.close,
                                      size: 18,
                                      color: colors.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UpdateTitle extends StatelessWidget {
  const _UpdateTitle({required this.primary});

  final Color primary;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w700,
          height: 1.2,
        );
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: 'Update ',
            style: base?.copyWith(color: context.colors.textPrimary),
          ),
          TextSpan(
            text: 'Available',
            style: base?.copyWith(color: primary),
          ),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }
}

class _OrbitalUpdateIcon extends StatelessWidget {
  const _OrbitalUpdateIcon({required this.primary});

  final Color primary;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox(
        width: 88,
        height: 88,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: primary.withValues(alpha: 0.45),
                    blurRadius: 28,
                    spreadRadius: 2,
                  ),
                ],
              ),
            ),
            Container(
              width: 78,
              height: 78,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: primary.withValues(alpha: 0.55),
                  width: 2,
                ),
              ),
            ),
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    primary.withValues(alpha: 0.95),
                    primary.withValues(alpha: 0.65),
                  ],
                ),
                boxShadow: [
                  BoxShadow(
                    color: primary.withValues(alpha: 0.4),
                    blurRadius: 16,
                  ),
                ],
              ),
              child: Icon(
                Icons.history,
                color: context.colors.actionPrimaryFg,
                size: 28,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UpdateNowButton extends StatelessWidget {
  const _UpdateNowButton({
    required this.primary,
    required this.onPrimary,
    required this.opening,
    required this.onPressed,
  });

  final Color primary;
  final Color onPrimary;
  final bool opening;
  final Future<void> Function()? onPressed;

  @override
  Widget build(BuildContext context) {
    final lighter = Color.lerp(primary, Colors.white, 0.22) ?? primary;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          colors: [primary, lighter],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        boxShadow: [
          BoxShadow(
            color: primary.withValues(alpha: 0.45),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(28),
          onTap: onPressed == null ? null : () => onPressed!(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: opening
                ? Center(
                    child: SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: onPrimary,
                      ),
                    ),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.sync, color: onPrimary, size: 20),
                      const SizedBox(width: 10),
                      Text(
                        'Update Now',
                        style: TextStyle(
                          color: onPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(Icons.chevron_right, color: onPrimary, size: 22),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
