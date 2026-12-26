import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:am_common/am_common.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:am_auth_ui/am_auth_ui.dart';
import 'dart:ui';

import 'privacy_policy_page.dart';
import 'terms_of_service_page.dart';
import '../widgets/avatar_picker_sheet.dart';
import '../../utils/user_id_format.dart';

/// Profile and Settings page for user account management
class ProfileSettingsPage extends StatefulWidget {
  final String userId;
  final String? email;
  final String? displayName;

  /// Prefer these for in-shell navigation (GoRouter). When null, falls back to
  /// [Navigator.push] of the in-app legal pages.
  final VoidCallback? onOpenPrivacyPolicy;
  final VoidCallback? onOpenTermsOfService;

  /// Opens the existing subscription / pricing screen via GoRouter when set.
  final VoidCallback? onOpenSubscription;

  /// Opens the Referral screen via GoRouter when set.
  final VoidCallback? onOpenReferral;

  /// Opens Help & Support hub via GoRouter when set.
  final VoidCallback? onOpenSupport;

  final VoidCallback? onOpenActiveSessions;
  final VoidCallback? onOpenAgentTokens;

  final VoidCallback? onOpenScanWebLogin;

  /// Auth provider picture URL (Google / Keycloak), if any.
  final String? photoUrl;

  /// When true (e.g. returning from Subscription), pulse Account + Subscription.
  final bool highlightSubscription;

  /// Live plan label from `/subscriptions/me` (e.g. `"Free · Active"`).
  final String? subscriptionStatusLabel;

  /// True when plan is Pro/Premium (not free). Hides upgrade upsell copy.
  final bool? isPaidSubscription;

  /// Live referral progress label (e.g. `"2 of 12 successful · 10 left"`).
  final String? referralStatusLabel;

  /// Optional Account-section content composed by the shell
  /// so this package stays free of subscription module dependencies.
  final Widget? accountSectionExtra;

  const ProfileSettingsPage({
    required this.userId,
    this.email,
    this.displayName,
    this.onOpenPrivacyPolicy,
    this.onOpenTermsOfService,
    this.onOpenSubscription,
    this.onOpenReferral,
    this.onOpenSupport,
    this.onOpenActiveSessions,
    this.onOpenAgentTokens,
    this.onOpenScanWebLogin,
    this.photoUrl,
    this.highlightSubscription = false,
    this.subscriptionStatusLabel,
    this.isPaidSubscription,
    this.referralStatusLabel,
    this.accountSectionExtra,
    super.key,
  });

  @override
  State<ProfileSettingsPage> createState() => _ProfileSettingsPageState();
}

class _ProfileSettingsPageState extends State<ProfileSettingsPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _highlightController;
  late final Animation<double> _highlightPulse;
  final GlobalKey _subscriptionTileKey = GlobalKey();
  bool _highlightActive = false;

  String get userId => widget.userId;
  String? get email => widget.email;
  String? get displayName => widget.displayName;
  VoidCallback? get onOpenPrivacyPolicy => widget.onOpenPrivacyPolicy;
  VoidCallback? get onOpenTermsOfService => widget.onOpenTermsOfService;
  VoidCallback? get onOpenSubscription => widget.onOpenSubscription;
  VoidCallback? get onOpenReferral => widget.onOpenReferral;
  VoidCallback? get onOpenSupport => widget.onOpenSupport;
  VoidCallback? get onOpenActiveSessions => widget.onOpenActiveSessions;
  VoidCallback? get onOpenAgentTokens => widget.onOpenAgentTokens;
  VoidCallback? get onOpenScanWebLogin => widget.onOpenScanWebLogin;
  String? get subscriptionStatusLabel => widget.subscriptionStatusLabel;
  bool get isPaidSubscription => widget.isPaidSubscription ?? false;
  String? get referralStatusLabel => widget.referralStatusLabel;
  String? get photoUrl => widget.photoUrl;

  @override
  void initState() {
    super.initState();
    UserAvatarStore.instance.loadForUser(userId);
    _highlightController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _highlightPulse = CurvedAnimation(
      parent: _highlightController,
      curve: Curves.easeInOut,
    );
    if (widget.highlightSubscription) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _startHighlight());
    }
  }

  @override
  void didUpdateWidget(covariant ProfileSettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId) {
      UserAvatarStore.instance.loadForUser(widget.userId);
    }
    if (widget.highlightSubscription && !oldWidget.highlightSubscription) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _startHighlight());
    }
  }

  @override
  void dispose() {
    _highlightController.dispose();
    super.dispose();
  }

  Future<void> _startHighlight() async {
    if (!mounted) return;
    setState(() => _highlightActive = true);

    final ctx = _subscriptionTileKey.currentContext;
    if (ctx != null) {
      await Scrollable.ensureVisible(
        ctx,
        alignment: 0.35,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    }

    if (!mounted) return;
    _highlightController.repeat(reverse: true);
    await Future<void>.delayed(const Duration(milliseconds: 2600));
    if (!mounted) return;
    _highlightController.stop();
    _highlightController.value = 0;
    setState(() => _highlightActive = false);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        foregroundColor: context.colors.textPrimary,
        title: Text(
          'Profile & Settings',
          style: context.text.pageTitle(compact: true).copyWith(
            color: context.colors.textPrimary,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        automaticallyImplyLeading: false,
        iconTheme: IconThemeData(color: context.colors.textPrimary),
        // leading: IconButton(
        //   icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white, size: 20),
        //   onPressed: () => Navigator.pop(context),
        // ),
      ),
      body: Container(
        decoration: AppGlassmorphismV2.techBackground(
          isDark: isDark,
          scaffoldColor: context.colors.scaffoldBackground,
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isDesktop = constraints.maxWidth > 900;

              return SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.lg,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 800),
                    child: Column(
                      children: [
                        // Profile Header
                        _buildProfileHeader(context, isDark),

                        if (onOpenSubscription != null && !isDesktop) ...[
                          const SizedBox(height: AppSpacing.lg),
                          _buildPremiumUpgradeCard(context, isDark),
                        ],

                        const SizedBox(height: AppSpacing.xl),

                        // Settings Content
                        _buildSettingsContent(context, isDark, isDesktop),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildPremiumUpgradeCard(BuildContext context, bool isDark) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onOpenSubscription,
        borderRadius: AppRadii.dialog,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: AppRadii.dialog,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                context.colors.premiumGradientStart,
                context.colors.premiumGradientCenter,
                context.colors.premiumGradientEnd,
              ],
            ),
            border: Border.all(
              color: context.colors.premiumActionPrimary.withValues(alpha: 0.22),
            ),
            boxShadow: [
              BoxShadow(
                color: ModuleColors.portfolio.withValues(alpha: 0.18),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 16, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: context.colors.premiumActionPrimary.withValues(alpha: 0.15),
                      ),
                      child: Icon(
                        Icons.workspace_premium_rounded,
                        color: ModuleColors.portfolio,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        isPaidSubscription
                            ? (subscriptionStatusLabel ?? 'Premium plan')
                            : 'Unlock more with Premium',
                        style: context.text.sectionTitle().copyWith(
                          color: context.colors.textPrimary,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  isPaidSubscription
                      ? 'You’re on a paid plan. Manage billing, change plans, or review access anytime.'
                      : 'Live data, deeper analytics, and AI tools — upgrade to level up your portfolio experience.',
                  style: context.text.bodyMuted().copyWith(
                    color: context.colors.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: onOpenSubscription,
                    style: FilledButton.styleFrom(
                      backgroundColor: ModuleColors.portfolio,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppRadii.button,
                      ),
                      textStyle: context.text.button(compact: true),
                    ),
                    child: Text(
                      isPaidSubscription ? 'Manage plan' : 'Explore plans',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProfileHeader(BuildContext context, bool isDark) {
    final name = displayName?.trim() ?? '';
    final hasName = name.isNotEmpty;
    final scaffoldBg = Theme.of(context).scaffoldBackgroundColor;
    final glowAlpha = isDark ? 0.5 : 0.4;

    void openPicker() => showAvatarPickerSheet(
          context: context,
          userId: userId,
          displayName: displayName,
          remotePhotoUrl: photoUrl,
        );

    return Column(
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: openPicker,
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: ModuleColors.portfolio.withValues(alpha: glowAlpha),
                    blurRadius: 24,
                    spreadRadius: 2,
                    offset: const Offset(0, 8),
                  ),
                  if (isPaidSubscription)
                    BoxShadow(
                      color: const Color(0xFFFFD700).withValues(alpha: 0.35),
                      blurRadius: 28,
                      spreadRadius: 2,
                    ),
                ],
              ),
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: context.cardColor,
                      border: isPaidSubscription
                          ? Border.all(
                              color: const Color(0xFFFFD700)
                                  .withValues(alpha: 0.85),
                              width: 2.5,
                            )
                          : null,
                    ),
                    child: UserAvatar(
                      radius: 56,
                      // No stored name: use the email (same as the dashboard),
                      // never the internal user id.
                      displayName: hasName
                          ? name
                          : (email?.trim().isNotEmpty ?? false)
                          ? email!.trim()
                          : userId,
                      remotePhotoUrl: photoUrl,
                      showEditBadge: false,
                    ),
                  ),
                  if (isPaidSubscription)
                    Positioned(
                      top: -6,
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            colors: [Color(0xFFFFE082), Color(0xFFFFB300)],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFFFFD700)
                                  .withValues(alpha: 0.55),
                              blurRadius: 12,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.workspace_premium_rounded,
                          color: Color(0xFF5D4037),
                          size: 22,
                        ),
                      ),
                    ),
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Semantics(
                      button: true,
                      label: 'Change avatar',
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: openPicker,
                          child: SizedBox(
                            width: 44,
                            height: 44,
                            child: Center(
                              child: Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: ModuleColors.portfolio,
                                  border: Border.all(
                                    color: scaffoldBg,
                                    width: 2,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: ModuleColors.portfolio
                                          .withValues(alpha: glowAlpha),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  Icons.photo_camera_rounded,
                                  size: 16,
                                  color: Colors.white,
                                ),
                              ),
                            ),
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
        if (isPaidSubscription) ...[
          const SizedBox(height: AppSpacing.sm),
          _buildProLogoBadge(context),
        ],
        if (hasName) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: context.text.pageTitle().copyWith(
                  color: context.textPrimary,
                  letterSpacing: 0.5,
                ),
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: context.colors.surface.withValues(alpha: 0.06),
              borderRadius: AppRadii.dialog,
              border: Border.all(
                color: ModuleColors.portfolio.withValues(alpha: 0.35),
              ),
              boxShadow: [
                BoxShadow(
                  color: ModuleColors.portfolio.withValues(alpha: 0.08),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                Icon(
                  Icons.badge_outlined,
                  size: 18,
                  color: ModuleColors.portfolio,
                ),
                const SizedBox(width: 8),
                Text(
                  'User ID',
                  style: context.text.caption().copyWith(
                    color: context.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 4),
                Tooltip(
                  message: 'Your unique account identifier',
                  child: Icon(
                    Icons.info_outline_rounded,
                    size: 14,
                    color: context.textSecondary,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    truncateUserId(userId),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.body(compact: true).copyWith(
                      color: context.textPrimary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Semantics(
                  button: true,
                  label: 'Copy User ID',
                  child: Material(
                    color: ModuleColors.portfolio.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _copyUserId(context, userId),
                      child: SizedBox(
                        width: 36,
                        height: 36,
                        child: Icon(
                          Icons.copy_rounded,
                          size: 17,
                          color: ModuleColors.portfolio,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Gold PRO chip shown under the avatar for paid / grant Pro users.
  Widget _buildProLogoBadge(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFE082), Color(0xFFFFB300), Color(0xFFFF8F00)],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFFD700).withValues(alpha: 0.45),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.workspace_premium_rounded,
            size: 16,
            color: Color(0xFF5D4037),
          ),
          const SizedBox(width: 5),
          Text(
            'PRO',
            style: context.text.caption().copyWith(
              color: const Color(0xFF5D4037),
              fontWeight: FontWeight.w900,
              letterSpacing: 1.4,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsContent(
    BuildContext context,
    bool isDark,
    bool isDesktop,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Account Section
        _buildSectionHeader(context, 'Account', isDark),
        const SizedBox(height: AppSpacing.md),
        AnimatedBuilder(
          animation: _highlightPulse,
          builder: (context, child) {
            final glow = _highlightActive ? _highlightPulse.value : 0.0;
            return Container(
              decoration: BoxDecoration(
                borderRadius: AppRadii.card,
                boxShadow: glow > 0
                    ? [
                        BoxShadow(
                          color: ModuleColors.portfolio.withValues(
                            alpha: 0.18 + glow * 0.28,
                          ),
                          blurRadius: 18 + glow * 12,
                          spreadRadius: glow * 2,
                        ),
                      ]
                    : null,
              ),
              child: child,
            );
          },
          child: _buildGlassSection(
            context,
            isDark,
            highlighted: _highlightActive,
            children: [
              _buildSettingTile(
                context,
                icon: Icons.email_outlined,
                title: 'Email Address',
                subtitle: (email != null && email!.isNotEmpty)
                    ? email!
                    : 'Not set',
                isDark: isDark,
                onTap: () => _showEditEmailDialog(context),
              ),
              _buildDivider(isDark),
              _buildSettingTile(
                context,
                icon: Icons.lock_outline,
                title: 'Change Password',
                isDark: isDark,
                onTap: () => _showChangePasswordDialog(context),
              ),
              if (onOpenSubscription != null) ...[
                _buildDivider(isDark),
                KeyedSubtree(
                  key: _subscriptionTileKey,
                  child: AnimatedBuilder(
                    animation: _highlightPulse,
                    builder: (context, _) {
                      return _buildSettingTile(
                        context,
                        icon: Icons.subscriptions_outlined,
                        title: 'Subscription',
                        subtitle:
                            subscriptionStatusLabel ??
                            'Plans, billing, and access',
                        isDark: isDark,
                        highlighted: _highlightActive,
                        highlightStrength: _highlightActive
                            ? _highlightPulse.value
                            : 0,
                        onTap: onOpenSubscription!,
                      );
                    },
                  ),
                ),
              ],
              if (onOpenReferral != null) ...[
                _buildDivider(isDark),
                _buildSettingTile(
                  context,
                  icon: Icons.card_giftcard_outlined,
                  title: 'Referral',
                  subtitle: referralStatusLabel ??
                      'Up to 6 months Pro · invite friends',
                  isDark: isDark,
                  onTap: onOpenReferral!,
                ),
              ],
              if (onOpenSupport != null) ...[
                _buildDivider(isDark),
                _buildSettingTile(
                  context,
                  icon: Icons.support_agent_outlined,
                  title: 'Help & Support',
                  subtitle: 'Raise and track tickets',
                  isDark: isDark,
                  onTap: onOpenSupport!,
                ),
              ],
              if (widget.accountSectionExtra != null) ...[
                _buildDivider(isDark),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  child: widget.accountSectionExtra!,
                ),
              ],
              _buildDivider(isDark),
              _buildSettingTile(
                context,
                icon: Icons.delete_forever_rounded,
                title: 'Delete Account',
                subtitle: 'Permanently remove your data',
                isDark: isDark,
                iconColor: context.colors.statusError,
                textColor: context.colors.statusError,
                trailing: const SizedBox(),
                onTap: () => _showDeleteAccountDialog(context, isDark),
              ),
            ],
          ),
        ),

        const SizedBox(height: AppSpacing.xl),

        _buildSectionHeader(context, 'Security', isDark),
        const SizedBox(height: AppSpacing.md),
        _buildGlassSection(
          context,
          isDark,
          children: [
            if (!kIsWeb && onOpenScanWebLogin != null) ...[
              _buildSettingTile(
                context,
                icon: Icons.qr_code_scanner_rounded,
                title: 'Scan to log in on web',
                subtitle: 'Approve a browser login from your phone',
                isDark: isDark,
                onTap: onOpenScanWebLogin!,
              ),
              _buildDivider(isDark),
            ],
            _buildSettingTile(
              context,
              icon: Icons.devices_other_outlined,
              title: 'Active sessions',
              subtitle: 'Review browsers and devices signed in',
              isDark: isDark,
              onTap: onOpenActiveSessions ??
                  () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Active sessions is unavailable here'),
                      ),
                    );
                  },
            ),
          ],
        ),

        const SizedBox(height: AppSpacing.xl),
        _buildSectionHeader(context, 'Developer', isDark),
        const SizedBox(height: AppSpacing.md),
        _buildGlassSection(
          context,
          isDark,
          children: [
            DeveloperConnectSection(mcpUrl: EnvDomains.mcpUrl),
            if (onOpenAgentTokens != null) ...[
              _buildDivider(isDark),
              _buildSettingTile(
                context,
                icon: Icons.key_outlined,
                title: 'Agent tokens',
                subtitle: 'Create and revoke long-lived tokens for AI tools',
                isDark: isDark,
                onTap: onOpenAgentTokens!,
              ),
            ],
          ],
        ),

        // Preferences: available across mobile web, mobile native, and desktop.
        const SizedBox(height: AppSpacing.xl),
        _buildSectionHeader(context, 'Preferences', isDark),
        const SizedBox(height: AppSpacing.md),
        _buildGlassSection(
          context,
          isDark,
          children: [
            BlocBuilder<ThemeCubit, ThemeState>(
              builder: (context, themeState) {
                final currentMode = themeState.mode;
                var modeLabel = 'System Default';
                if (currentMode == AppThemeMode.light) {
                  modeLabel = 'Minimal Light';
                } else if (currentMode == AppThemeMode.white) {
                  modeLabel = 'Pure White';
                } else if (currentMode == AppThemeMode.dark) {
                  modeLabel = 'Midnight OLED';
                } else if (currentMode == AppThemeMode.skyBlue) {
                  modeLabel = 'Sky Blue Breeze';
                } else if (currentMode == AppThemeMode.imperialGold) {
                  modeLabel = 'Imperial Gold';
                } else if (currentMode == AppThemeMode.cyberNeon) {
                  modeLabel = 'Cyber Neon / Rose Quartz';
                }

                return _buildSettingTile(
                  context,
                  icon: isDark
                      ? Icons.light_mode_outlined
                      : Icons.dark_mode_outlined,
                  title: 'Theme Mode',
                  subtitle: 'Appearance and color accents',
                  isDark: isDark,
                  onTap: () =>
                      _showThemeSelectionDialog(context, currentMode),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        modeLabel,
                        style: context.text.body().copyWith(
                          color: context.colors.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: context.colors.divider,
                        size: 20,
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),

        const SizedBox(height: AppSpacing.xl),

        // About Section
        _buildSectionHeader(context, 'About', isDark),
        const SizedBox(height: AppSpacing.md),
        _buildGlassSection(
          context,
          isDark,
          children: [
            _buildSettingTile(
              context,
              icon: Icons.description_outlined,
              title: 'Terms & Conditions',
              isDark: isDark,
              onTap: () => _openTerms(context),
            ),
            _buildDivider(isDark),
            _buildSettingTile(
              context,
              icon: Icons.privacy_tip_outlined,
              title: 'Privacy Policy',
              isDark: isDark,
              onTap: () => _openPrivacy(context),
            ),
          ],
        ),
        if (!isDesktop) ...[
          const SizedBox(height: AppSpacing.xl),
          _buildSectionHeader(context, 'Session', isDark),
          const SizedBox(height: AppSpacing.md),
          _buildGlassSection(
            context,
            isDark,
            children: [
              _buildSettingTile(
                context,
                icon: Icons.logout_rounded,
                title: 'Log Out',
                subtitle: 'Sign out of your account',
                isDark: isDark,
                iconColor: context.colors.statusError,
                textColor: context.colors.statusError,
                trailing: const SizedBox(),
                onTap: () {
                  context.read<AuthCubit>().logout();
                },
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildGlassSection(
    BuildContext context,
    bool isDark, {
    required List<Widget> children,
    bool highlighted = false,
  }) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      decoration: BoxDecoration(
        color: context.colors.surface.withValues(alpha: 0.8),
        borderRadius: AppRadii.card,
        border: Border.all(
          color: highlighted
              ? ModuleColors.portfolio.withValues(alpha: 0.5)
              : context.colors.border.withValues(alpha: 0.05),
          width: highlighted ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: AppRadii.card,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Column(children: children),
        ),
      ),
    );
  }

  Widget _buildSettingTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? subtitle,
    required bool isDark,
    Widget? trailing,
    VoidCallback? onTap,
    Color? iconColor,
    Color? textColor,
    bool highlighted = false,
    double highlightStrength = 0,
  }) {
    final accent = ModuleColors.portfolio;
    final bgTint = highlighted
        ? accent.withValues(
            alpha: 0.1 + highlightStrength * 0.12,
          )
        : null;

    return Material(
      color: bgTint ?? Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: highlighted
                      ? accent.withValues(alpha: 0.2)
                      : context.colors.surface.withValues(alpha: 0.1),
                  borderRadius: AppRadii.input,
                  border: highlighted
                      ? Border.all(color: accent.withValues(alpha: 0.45))
                      : null,
                ),
                child: Icon(
                  icon,
                  color:
                      iconColor ?? context.colors.textPrimary,
                  size: 20,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: context.text.sectionTitle(compact: true).copyWith(
                        color: textColor ?? context.colors.textPrimary,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        subtitle,
                        style: context.text.bodyMuted().copyWith(
                          color: context.colors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              trailing ??
                  Icon(
                    Icons.chevron_right_rounded,
                    color: highlighted
                        ? accent
                        : context.colors.divider,
                    size: 20,
                  ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDivider(bool isDark) {
    return Divider(
      height: 1,
      thickness: 1,
      indent: 60,
      endIndent: 0,
      color: context.colors.divider,
    );
  }

  Widget _buildSectionHeader(BuildContext context, String title, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(
        left: AppSpacing.sm + AppSpacing.xs,
        bottom: AppSpacing.xs,
      ),
      child: Text(
        title.toUpperCase(),
        style: context.text.caption().copyWith(
          color: context.colors.textSecondary,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.5,
        ),
      ),
    );
  }

  void _showChangePasswordDialog(BuildContext context) {
    final currentController = TextEditingController();
    final newController = TextEditingController();
    final confirmController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (dialogContext) {
        final authState = context.read<AuthCubit>().state;
        final email = authState is Authenticated ? authState.user.email : '';
        final isGoogle =
            authState is Authenticated &&
            authState.user.authMethod.toLowerCase().contains('google');

        if (isGoogle || email.isEmpty) {
          return AlertDialog(
            title: const Text('Change Password'),
            content: Text(
              isGoogle
                  ? 'Google sign-in accounts manage passwords with Google. No local password to change.'
                  : 'Sign in with email to change your password.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('OK'),
              ),
            ],
          );
        }

        return AlertDialog(
          title: const Text('Change Password'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: currentController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Current password',
                  ),
                  validator: (v) =>
                      (v == null || v.isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: newController,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'New password'),
                  validator: Validators.validatePassword,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: confirmController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Confirm new password',
                  ),
                  validator: (v) =>
                      Validators.validatePasswordMatch(v, newController.text),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                await context.read<AuthCubit>().changePassword(
                  email: email,
                  currentPassword: currentController.text,
                  newPassword: newController.text,
                );
                if (dialogContext.mounted) Navigator.pop(dialogContext);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Password updated. Use your new password next sign-in.',
                      ),
                    ),
                  );
                }
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
  }

  void _showEditEmailDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit Email'),
        content: const Text('Email edit functionality coming soon'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _copyUserId(BuildContext context, String userId) async {
    await Clipboard.setData(ClipboardData(text: userId));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('User ID copied to clipboard')),
    );
  }

  void _openPrivacy(BuildContext context) {
    if (onOpenPrivacyPolicy != null) {
      onOpenPrivacyPolicy!();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PrivacyPolicyPage(
          onOpenTerms: () {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => TermsOfServicePage(
                  onOpenPrivacy: () {
                    Navigator.of(context).pushReplacement(
                      MaterialPageRoute<void>(
                        builder: (_) => const PrivacyPolicyPage(),
                      ),
                    );
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _openTerms(BuildContext context) {
    if (onOpenTermsOfService != null) {
      onOpenTermsOfService!();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TermsOfServicePage(
          onOpenPrivacy: () {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => PrivacyPolicyPage(
                  onOpenTerms: () {
                    Navigator.of(context).pushReplacement(
                      MaterialPageRoute<void>(
                        builder: (_) => const TermsOfServicePage(),
                      ),
                    );
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _showThemeSelectionDialog(BuildContext context, AppThemeMode currentMode) {
    try {
      final cubit = context.read<ThemeCubit>();
      showThemeModePickerDialog(
        context: context,
        currentMode: currentMode,
        onSelected: (AppThemeMode mode) {
          cubit.setTheme(mode);
        },
      );
    } catch (e) {
      debugPrint('Theme selection error: $e');
    }
  }

  void _showDeleteAccountDialog(BuildContext context, bool isDark) {
    final feedbackController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final reasons = [
      'Too expensive / high fees',
      'Difficult to use / complex interface',
      'Missing key features or products',
      'Other (please write your custom feedback)',
    ];
    String selectedReason = reasons.first;

    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setState) {
            final isOtherSelected = selectedReason == reasons.last;

            return AlertDialog(
              backgroundColor: context.colors.scaffoldBackground,
              title: Text(
                'Delete Account',
                style: context.text.sectionTitle().copyWith(
                  color: context.colors.statusError,
                  fontWeight: FontWeight.bold,
                ),
              ),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Are you sure you want to permanently delete your account? Your account will be deactivated immediately, and all your data will be permanently deleted in 90 days if you do not log back in.',
                        style: context.text.body().copyWith(
                          color: context.colors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'Please tell us why you are leaving (Required):',
                        style: context.text.label().copyWith(
                          color: context.colors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      DropdownButtonFormField<String>(
                        value: selectedReason,
                        dropdownColor: context.colors.scaffoldBackground,
                        style: context.text.body().copyWith(
                          color: context.colors.textPrimary,
                        ),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: context.colors.surface,
                          border: OutlineInputBorder(
                            borderRadius: AppRadii.input,
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: AppSpacing.sm + AppSpacing.xs,
                          ),
                        ),
                        items: reasons.map((r) {
                          return DropdownMenuItem<String>(
                            value: r,
                            child: Text(r),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() {
                              selectedReason = val;
                            });
                          }
                        },
                      ),
                      if (isOtherSelected) ...[
                        const SizedBox(height: AppSpacing.md),
                        TextFormField(
                          controller: feedbackController,
                          maxLines: 3,
                          decoration: InputDecoration(
                            hintText: 'Your feedback helps us improve...',
                            hintStyle: context.text.bodyMuted().copyWith(
                              color: context.colors.textSecondary,
                            ),
                            filled: true,
                            fillColor: context.colors.surface,
                            border: OutlineInputBorder(
                              borderRadius: AppRadii.input,
                              borderSide: BorderSide.none,
                            ),
                          ),
                          style: context.text.body().copyWith(
                            color: context.colors.textPrimary,
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Feedback is required when selecting "Other".';
                            }
                            if (value.trim().length < 5) {
                              return 'Please provide a bit more detail (min 5 chars).';
                            }
                            return null;
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: Text(
                    'Cancel',
                    style: context.text.label().copyWith(
                      color: context.colors.textSecondary,
                    ),
                  ),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: context.colors.statusError,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    if (formKey.currentState!.validate()) {
                      final feedback = isOtherSelected
                          ? 'Other: ${feedbackController.text.trim()}'
                          : selectedReason;

                      // Call requestAccountDeletion via AuthCubit
                      final authCubit = context.read<AuthCubit>();

                      // Show loading overlay or just pop and show snackbar
                      Navigator.pop(dialogContext);

                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Processing account deletion...'),
                          duration: Duration(seconds: 2),
                        ),
                      );

                      try {
                        await authCubit.requestAccountDeletion(feedback: feedback);
                        if (context.mounted) {
                          showDialog(
                            context: context,
                            barrierDismissible: false,
                            builder: (ctx) => AlertDialog(
                              title: const Text('Account Deletion Requested'),
                              content: const Text(
                                'Your account will be deleted in 90 days if you don\'t come back and log in again.\n\nWe are sorry to see you go!',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () {
                                    Navigator.of(ctx).pop();
                                    authCubit.logout();
                                  },
                                  child: const Text('Okay'),
                                ),
                              ],
                            ),
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Failed to delete account: $e'),
                              backgroundColor: context.colors.statusError,
                            ),
                          );
                        }
                      }
                    }
                  },
                  child: const Text('Delete Permanently'),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
