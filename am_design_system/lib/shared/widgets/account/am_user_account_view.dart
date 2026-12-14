import 'package:flutter/material.dart';

import 'developer_connect_section.dart';

/// User identity summary rendered by [AmUserAccountView].
class AmUserAccountProfile {
  const AmUserAccountProfile({
    required this.userId,
    required this.email,
    this.displayName,
    this.roles = const [],
  });

  final String userId;
  final String email;
  final String? displayName;
  final List<String> roles;
}

/// Extensible section descriptor for [AmUserAccountView].
class AmAccountSection {
  const AmAccountSection({
    required this.id,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.builder,
  });

  final String id;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final WidgetBuilder builder;
}

/// Auth-agnostic, embeddable User Account & Settings view shared across AM portals.
///
/// Can be embedded inside a portal shell (`showScaffold: false`) or rendered as a
/// standalone page (`showScaffold: true` in `am_auth_app`).
class AmUserAccountView extends StatefulWidget {
  const AmUserAccountView({
    super.key,
    this.profile,
    this.loadProfile,
    this.onThemeChanged,
    this.themeMode = ThemeMode.system,
    this.onSignOut,
    this.showScaffold = false,
    this.trailingActions = const [],
    this.extraSections = const [],
    this.initialSectionId,
    this.mcpUrl,
  });

  final AmUserAccountProfile? profile;
  final Future<AmUserAccountProfile> Function()? loadProfile;
  final ValueChanged<ThemeMode>? onThemeChanged;

  /// Theme currently applied by the host app.
  final ThemeMode themeMode;
  final VoidCallback? onSignOut;
  final bool showScaffold;
  final List<Widget> trailingActions;
  final List<AmAccountSection> extraSections;
  final String? initialSectionId;

  /// MCP server address shown under Developer; null where there is none.
  final String? mcpUrl;

  @override
  State<AmUserAccountView> createState() => _AmUserAccountViewState();
}

class _AmUserAccountViewState extends State<AmUserAccountView> {
  int _index = 0;
  AmUserAccountProfile? _loaded;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialSectionId != null) {
      final sections = _buildSections();
      final found = sections.indexWhere((s) => s.id == widget.initialSectionId);
      if (found >= 0) _index = found;
    }
    _loaded = widget.profile;
    if (_loaded == null && widget.loadProfile != null) {
      _fetchProfile();
    }
  }

  Future<void> _fetchProfile() async {
    setState(() => _loading = true);
    try {
      final p = await widget.loadProfile!();
      if (mounted) setState(() => _loaded = p);
    } catch (_) {
      // Leave profile null; UI renders graceful fallback.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<AmAccountSection> _buildSections() {
    return [
      AmAccountSection(
        id: 'profile',
        label: 'Profile',
        icon: Icons.person_outline,
        selectedIcon: Icons.person,
        builder: (_) => _ProfileTab(
          profile: _loaded ?? widget.profile,
          loading: _loading,
        ),
      ),
      AmAccountSection(
        id: 'subscription',
        label: 'Subscription',
        icon: Icons.credit_card_outlined,
        selectedIcon: Icons.credit_card,
        builder: (_) => const _InfoTab(
          icon: Icons.workspace_premium_outlined,
          title: 'Subscription & Billing',
          subtitle: 'Plan, quotas, and billing managed via am-subscription.',
        ),
      ),
      AmAccountSection(
        id: 'theme',
        label: 'Theme',
        icon: Icons.palette_outlined,
        selectedIcon: Icons.palette,
        builder: (_) => _ThemeTab(
          themeMode: widget.themeMode,
          onThemeChanged: widget.onThemeChanged,
        ),
      ),
      AmAccountSection(
        id: 'security',
        label: 'Security',
        icon: Icons.shield_outlined,
        selectedIcon: Icons.shield,
        builder: (_) => const _SecurityTab(),
      ),
      AmAccountSection(
        id: 'apps',
        label: 'Developer',
        icon: Icons.extension_outlined,
        selectedIcon: Icons.extension,
        builder: (_) => SingleChildScrollView(
          child: DeveloperConnectSection(mcpUrl: widget.mcpUrl),
        ),
      ),
      AmAccountSection(
        id: 'support',
        label: 'Support',
        icon: Icons.support_agent_outlined,
        selectedIcon: Icons.support_agent,
        builder: (_) => const _InfoTab(
          icon: Icons.support_agent,
          title: 'Support & Help',
          subtitle: 'Submit and track support tickets via am-support-agent.',
        ),
      ),
      ...widget.extraSections,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final sections = _buildSections();
    final safeIndex = _index.clamp(0, sections.length - 1);
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final body = sections[safeIndex].builder(context);

    final content = wide
        ? Row(
            children: [
              NavigationRail(
                selectedIndex: safeIndex,
                onDestinationSelected: (i) => setState(() => _index = i),
                labelType: NavigationRailLabelType.all,
                destinations: [
                  for (final s in sections)
                    NavigationRailDestination(
                      icon: Icon(s.icon),
                      selectedIcon: Icon(s.selectedIcon),
                      label: Text(s.label),
                    ),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: body),
            ],
          )
        : Column(
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    for (var i = 0; i < sections.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          avatar: Icon(
                            i == safeIndex ? sections[i].selectedIcon : sections[i].icon,
                            size: 18,
                          ),
                          label: Text(sections[i].label),
                          selected: i == safeIndex,
                          onSelected: (_) => setState(() => _index = i),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(child: body),
            ],
          );

    if (!widget.showScaffold) return content;

    return Scaffold(
      appBar: AppBar(
        title: Text(sections[safeIndex].label),
        actions: [
          ...widget.trailingActions,
          if (widget.onSignOut != null)
            IconButton(
              tooltip: 'Sign Out',
              onPressed: widget.onSignOut,
              icon: const Icon(Icons.logout),
            ),
        ],
      ),
      body: content,
    );
  }
}

class _ProfileTab extends StatelessWidget {
  const _ProfileTab({required this.profile, required this.loading});

  final AmUserAccountProfile? profile;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (profile == null) {
      return const _InfoTab(
        icon: Icons.person_outline,
        title: 'Profile',
        subtitle: 'Signed in with active session.',
      );
    }
    final label = (profile!.displayName?.isNotEmpty == true)
        ? profile!.displayName!
        : profile!.email;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      child: Text(
                        label.isNotEmpty ? label[0].toUpperCase() : '?',
                        style: const TextStyle(fontSize: 22),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(label,
                              style: Theme.of(context).textTheme.titleLarge),
                          if (profile!.email != label)
                            Text(profile!.email,
                                style: Theme.of(context).textTheme.bodyMedium),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(height: 32),
                SelectableText('User ID: ${profile!.userId}'),
                if (profile!.roles.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final r in profile!.roles) Chip(label: Text(r)),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ThemeTab extends StatefulWidget {
  const _ThemeTab({required this.themeMode, this.onThemeChanged});

  final ThemeMode themeMode;
  final ValueChanged<ThemeMode>? onThemeChanged;

  @override
  State<_ThemeTab> createState() => _ThemeTabState();
}

class _ThemeTabState extends State<_ThemeTab> {
  late ThemeMode _mode = widget.themeMode;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Appearance',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(
                        value: ThemeMode.system, label: Text('System')),
                    ButtonSegment(value: ThemeMode.light, label: Text('Light')),
                    ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (s) {
                    setState(() => _mode = s.first);
                    widget.onThemeChanged?.call(s.first);
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SecurityTab extends StatelessWidget {
  const _SecurityTab();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: const [
        Card(
          child: ListTile(
            leading: Icon(Icons.lock_outline),
            title: Text('Password & MFA'),
            subtitle: Text('Change password and manage 2FA via am-identity.'),
          ),
        ),
        SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: Icon(Icons.devices_outlined),
            title: Text('Active Sessions'),
            subtitle: Text('View and revoke signed-in devices.'),
          ),
        ),
      ],
    );
  }
}

class _InfoTab extends StatelessWidget {
  const _InfoTab({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Card(
          child: ListTile(
            leading: Icon(icon),
            title: Text(title),
            subtitle: Text(subtitle),
          ),
        ),
      ],
    );
  }
}
