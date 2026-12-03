import 'package:flutter/material.dart';
import 'package:am_design_system/core/navigation/app_web_navigation.dart';
import 'package:am_design_system/core/theme/app_colors.dart';
import 'package:am_design_system/core/theme/app_colors_theme.dart';
import 'package:am_design_system/core/module/module_config.dart';
import 'package:am_design_system/shared/widgets/navigation/sidebar_item.dart';
import 'package:am_design_system/shared/widgets/navigation/navigation_chrome.dart';

/// Premium floating bottom navigation bar with glassmorphism effect.
///
/// Shows exactly [visibleCount] destinations at a time; extra items are
/// reached by horizontal scroll, and the active item is scrolled into view.
class GlobalBottomNavigation extends StatefulWidget {
  static const double chromeHeight = 62;
  static const double bottomGap = 12;
  const GlobalBottomNavigation({
    required this.activeNavItem,
    required this.onNavigate,
    required this.items,
    super.key,
    this.onProfileTap,
    this.onSearchTap,
    this.highlightSearch = false,
    this.userName,
    this.isDarkMode = false,
    this.visibleCount = 4,
    this.moduleShareUrls,
    this.accentColor,
  });

  final String activeNavItem;
  final Function(String) onNavigate;
  final List<SidebarItem> items;
  final VoidCallback? onProfileTap;
  final VoidCallback? onSearchTap;

  /// Soft glow on the search control (discovery pages only).
  final bool highlightSearch;
  final String? userName;
  final bool isDarkMode;
  final Map<String, String>? moduleShareUrls;

  /// How many destinations fit in the visible bar (default 4).
  final int visibleCount;

  /// Active module brand accent for chrome tint.
  final Color? accentColor;

  @override
  State<GlobalBottomNavigation> createState() => _GlobalBottomNavigationState();
}

class _GlobalBottomNavigationState extends State<GlobalBottomNavigation> {
  final ScrollController _scrollController = ScrollController();
  final Map<String, GlobalKey> _itemKeys = {};

  static const double _horizontalPadding = 6;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _scrollActiveIntoView());
  }

  @override
  void didUpdateWidget(covariant GlobalBottomNavigation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeNavItem != widget.activeNavItem ||
        oldWidget.items.length != widget.items.length) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _scrollActiveIntoView());
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  GlobalKey _keyFor(String title) =>
      _itemKeys.putIfAbsent(title, GlobalKey.new);

  void _scrollActiveIntoView() {
    if (!mounted || widget.activeNavItem.isEmpty) return;
    final ctx = _keyFor(widget.activeNavItem).currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.5,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final visibleCount = widget.visibleCount
        .clamp(1, widget.items.isEmpty ? 1 : widget.items.length);
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    // Safe-area lives outside the chrome box so the icon+label column fits.
    return Padding(
      padding: EdgeInsets.fromLTRB(
          16, 0, 16, GlobalBottomNavigation.bottomGap + bottomInset),
      child: NavigationChrome.glass(
        context: context,
        isDark: widget.isDarkMode,
        borderRadius: 28,
        child: SizedBox(
          height: GlobalBottomNavigation.chromeHeight,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final hasSearch = widget.onSearchTap != null;
              final hasProfile = widget.onProfileTap != null;
              final searchSlot = hasSearch ? 48.0 : 0.0;
              final profileSlot = hasProfile ? 44.0 : 0.0;
              final viewportWidth = constraints.maxWidth -
                  (_horizontalPadding * 2) -
                  searchSlot -
                  profileSlot;
              final itemWidth = viewportWidth / visibleCount;
              final accent = widget.accentColor ??
                  _getIconColor(widget.activeNavItem) ??
                  AppColors.primary;
              final profileSelected =
                  widget.activeNavItem.toLowerCase() == 'profile';

              return Row(
                children: [
                  if (hasSearch)
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Container(
                        decoration: widget.highlightSearch
                            ? BoxDecoration(
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: accent.withValues(alpha: 0.32),
                                    blurRadius: 12,
                                    spreadRadius: 1,
                                  ),
                                ],
                              )
                            : null,
                        child: IconButton(
                          tooltip: 'Search',
                          onPressed: widget.onSearchTap,
                          icon: Icon(
                            Icons.search_rounded,
                            color: widget.highlightSearch
                                ? accent
                                : (Theme.of(context)
                                        .extension<AppColorsTheme>()
                                        ?.textSecondary ??
                                    (widget.isDarkMode
                                        ? AppColors.textSecondaryDark
                                        : AppColors.textSecondaryLight)),
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: ListView.builder(
                      controller: _scrollController,
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: _horizontalPadding,
                      ),
                      itemCount: widget.items.length,
                      itemBuilder: (context, index) {
                        final item = widget.items[index];
                        final isActive = widget.activeNavItem == item.title;
                        final accentColor =
                            _getIconColor(item.title) ?? AppColors.primary;

                        return KeyedSubtree(
                          key: _keyFor(item.title),
                          child: AppNavigationGesture(
                            path: widget.moduleShareUrls?[item.title],
                            onSameTab: () => widget.onNavigate(item.title),
                            behavior: HitTestBehavior.opaque,
                            child: SizedBox(
                              width: itemWidth,
                              child: _NavItem(
                                icon: item.icon,
                                label: item.title,
                                isActive: isActive,
                                accentColor: accentColor,
                                isDarkMode: widget.isDarkMode,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  if (hasProfile)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: IconButton(
                        key: const Key('bottom-nav-profile'),
                        tooltip: 'Profile',
                        onPressed: widget.onProfileTap,
                        icon: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: profileSelected
                                  ? accent
                                  : accent.withValues(alpha: 0.55),
                              width: profileSelected ? 1.8 : 1.2,
                            ),
                          ),
                          child: Icon(
                            Icons.person_rounded,
                            size: 20,
                            color: profileSelected
                                ? accent
                                : (widget.isDarkMode
                                    ? Colors.white.withValues(alpha: 0.7)
                                    : Colors.grey.shade600),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Color? _getIconColor(String title) {
    switch (title.toLowerCase()) {
      case 'dashboard':
        return ModuleColors.dashboard;
      case 'market':
        return ModuleColors.market;
      case 'portfolio':
        return ModuleColors.portfolio;
      case 'trade':
        return ModuleColors.trade;
      case 'doc intel':
        return ModuleColors.analytics;
      case 'subscription':
        return ModuleColors.reports;
      case 'profile':
        return ModuleColors.dashboard;
      case 'ai chat':
        return ModuleColors.aiChat;
      case 'analysis':
        return ModuleColors.portfolio;
      default:
        return null;
    }
  }
}

/// Individual navigation item with active indicator animation.
class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.accentColor,
    required this.isDarkMode,
  });

  final IconData icon;
  final String label;
  final bool isActive;
  final Color accentColor;
  final bool isDarkMode;

  @override
  Widget build(BuildContext context) {
    final inactiveColor = isDarkMode
        ? Colors.white.withValues(alpha: 0.45)
        : Colors.grey.shade500;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              height: 3,
              width: isActive ? 20 : 0,
              margin: const EdgeInsets.only(bottom: 3),
              decoration: BoxDecoration(
                color: isActive ? accentColor : Colors.transparent,
                borderRadius: BorderRadius.circular(2),
                boxShadow: isActive
                    ? [
                        BoxShadow(
                          color: accentColor.withValues(alpha: 0.5),
                          blurRadius: 6,
                        ),
                      ]
                    : [],
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: isActive
                    ? accentColor.withValues(alpha: isDarkMode ? 0.15 : 0.1)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                icon,
                color: isActive ? accentColor : inactiveColor,
                size: isActive ? 24 : 22,
              ),
            ),
            const SizedBox(height: 2),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 200),
              style: TextStyle(
                fontSize: isActive ? 10 : 9,
                fontWeight: isActive ? FontWeight.w700 : FontWeight.w400,
                color: isActive ? accentColor : inactiveColor,
                letterSpacing: isActive ? 0.3 : 0,
              ),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
