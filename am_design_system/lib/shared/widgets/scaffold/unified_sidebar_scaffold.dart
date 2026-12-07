import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:ui';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:am_common/am_common.dart'
    show MobileInlineSearchField, MobileSearchScope;
import '../../../core/theme/app_glassmorphism_v2.dart';
import '../../../core/theme/color_extensions.dart';
import '../../../core/module/module_color_provider.dart';
import '../../../core/module/module_type.dart';

import '../navigation/secondary_sidebar.dart';
import '../navigation/module_bottom_navigation.dart';
import '../navigation/navigation_chrome.dart';
import '../zoom/browser_zoom_host.dart';
import 'scoped_content_overlay.dart';

/// A unified scaffold that handles the responsive sidebar logic for all AM modules.
///
/// This component automatically manages:
/// 1. **Response Widths**: Switches between Mobile (Drawer), Tablet (Compact), and Desktop (Full).
/// 2. **Animations**: Smoothly transitions sidebar width.
/// 3. **Theming**: Applies the correct glassmorphic theme and accent colors.
///
/// Usage:
/// ```dart
/// UnifiedSidebarScaffold(
///   title: "Market Data",
///   icon: Icons.trending_up,
///   accentColor: Colors.cyan,
///   body: YourPageContent(),
///   items: sidebarItems, // List of SecondarySidebarItem
///   // OR
///   sections: sidebarSections, // List of SecondarySidebarSection
/// )
/// ```
class UnifiedSidebarScaffold extends StatefulWidget {
  /// Callback to navigate back to global context (for Mobile Bottom Nav "Menu" or "Back" action)
  final VoidCallback? onBackToGlobal;
  final VoidCallback? onThemeToggle;
  final VoidCallback? onProfileTap;
  final VoidCallback? onLogout;
  final VoidCallback? onMobileMenuTap;

  const UnifiedSidebarScaffold({
    required this.body,
    super.key,
    this.module,
    this.title,
    this.subtitle,
    this.icon,
    this.accentColor = Colors.blue,
    this.items,
    this.sections,
    this.header,
    this.isDark = true,
    this.desktopBreakpoint =
        1300, // Shifted up slightly for better wide screen support
    this.tabletBreakpoint = 1100, // Standardized Mobile/Tablet cutoff
    this.fullWidth = 280,
    this.compactWidth = 72,
    this.condensedWidth = 200,
    this.forceCompact = false,
    this.floatingActionButton,
    this.onBackToGlobal,
    this.onThemeToggle,
    this.onProfileTap,
    this.onLogout,
    this.onMobileMenuTap,
    this.footer,
    this.enableGlass = false,
    this.showModuleBottomNavigation = true,
    this.headerActions,
    this.showAppBarOnMobile = true,
    this.showMobileMenuButton = true,
    this.mobileLeading,
    this.mobileLeadingWidth,
    this.titleWidget,
    this.mobileStickyHeader,
    this.mobilePillTrailing,
    this.autoHideMobileTabsOnScroll = false,
    this.enableMobileSearch = true,
    this.contentOverlayController,
  }) : assert((items != null) != (sections != null),
            'Provide either items or sections, not both.');

  /// The main content of the page
  final Widget body;

  /// The module this scaffold represents (optional, provides defaults)
  final ModuleType? module;

  /// Sidebar Title (e.g. "Market Data")
  final String? title;

  /// Optional mobile AppBar title widget (e.g. portfolio switcher dropdown).
  /// When set, replaces the plain [title] text and left-aligns the title.
  final Widget? titleWidget;

  /// Controls pinned below the collapsible mobile pill tabs (e.g. portfolio +
  /// timeframe). Stays visible while [autoHideMobileTabsOnScroll] collapses the
  /// tabs, so the row naturally slides up/down with the SizeTransition.
  final Widget? mobileStickyHeader;

  /// Trailing widget inside the mobile pill track (e.g. more_vert quick actions).
  final Widget? mobilePillTrailing;

  /// Sidebar Subtitle (e.g. "Real-time Analytics")
  final String? subtitle;

  /// Sidebar Icon
  final IconData? icon;

  /// Primary accent color for the sidebar elements
  final Color accentColor;

  /// List of flat items (Launcher Style)
  final List<SecondarySidebarItem>? items;

  /// List of grouped sections (Workspace Style)
  final List<SecondarySidebarSection>? sections;

  /// Custom footer widget
  final Widget? footer;

  /// Custom header widget (overrides default title/icon)
  final Widget? header;

  /// Whether to render in dark mode (default true)
  final bool isDark;

  /// Width above which sidebar is fully expanded
  final double desktopBreakpoint;

  /// Width below which sidebar becomes a drawer (Mobile)
  final double tabletBreakpoint;

  /// Width of full sidebar
  final double fullWidth;

  /// Width of compact sidebar (Icon only)
  final double compactWidth;

  /// Width of condensed sidebar
  final double condensedWidth;

  /// Force compact mode regardless of screen width
  final bool forceCompact;

  /// Floating Action Button to display on the scaffold
  final Widget? floatingActionButton;

  /// Enable full-screen glassmorphism background
  final bool enableGlass;

  /// When false, module bottom nav is hidden so AppShell global nav is visible.
  final bool showModuleBottomNavigation;

  /// Optional actions shown in the mobile app bar (e.g. ShareLinkButton).
  final List<Widget>? headerActions;

  final bool showAppBarOnMobile;

  /// When false, hides the mobile AppBar leading menu button.
  final bool showMobileMenuButton;

  /// Optional custom leading widget for the mobile AppBar (e.g. All Indices chip).
  /// When set, replaces the default menu button.
  final Widget? mobileLeading;

  /// Width for [mobileLeading]. Defaults to AppBar leading width when null.
  final double? mobileLeadingWidth;

  /// When true on mobile, the secondary pill tabs hide while scrolling down
  /// and reappear when scrolling up (or when content is back at the top).
  final bool autoHideMobileTabsOnScroll;

  /// When true, pin a search icon before mobile pill tabs and morph into search.
  final bool enableMobileSearch;

  /// Optional controller to show overlays strictly within the content pane.
  final ScopedContentOverlayController? contentOverlayController;

  @override
  State<UnifiedSidebarScaffold> createState() => _UnifiedSidebarScaffoldState();
}

class _UnifiedSidebarScaffoldState extends State<UnifiedSidebarScaffold>
    with TickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _widthAnimation;
  late AnimationController _mobileTabsController;
  late Animation<double> _mobileTabsFactor;
  late Animation<Offset> _mobileTabsSlide;
  bool? _collapsedOverride;
  double? _lastTargetWidth;
  int _mobileSelectedIndex = 0; // Track selected index for Bottom Nav
  bool _wantMobileTabs = true;
  bool _mobileSearchOpen = false;
  double _mobileTabScrollAccum = 0;
  static const double _mobileTabScrollThreshold = 12;
  int? _lastEnsuredMobileTabIndex;
  static const _collapsedPrefKey = 'secondary_sidebar_collapsed';

  // Resolved properties from ModuleType or direct overrides
  String? get _resolvedTitle => widget.title ?? widget.module?.title;
  String? get _resolvedSubtitle => widget.subtitle ?? widget.module?.subtitle;
  IconData? get _resolvedIcon => widget.icon ?? widget.module?.icon;
  Color get _resolvedColor => widget.module?.accentColor ?? widget.accentColor;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _widthAnimation =
        Tween<double>(begin: widget.compactWidth, end: widget.fullWidth)
            .animate(CurvedAnimation(
                parent: _animationController, curve: Curves.easeInOutCubic));

    // Default to open
    _animationController.value = 1.0;

    _mobileTabsController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
      reverseDuration: const Duration(milliseconds: 260),
      value: 1.0,
    );
    final mobileTabsCurve = CurvedAnimation(
      parent: _mobileTabsController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _mobileTabsFactor = mobileTabsCurve;
    _mobileTabsSlide = Tween<Offset>(
      begin: const Offset(0, -0.4),
      end: Offset.zero,
    ).animate(mobileTabsCurve);

    unawaited(_loadCollapsedPref());
  }

  @override
  void dispose() {
    _mobileTabsController.dispose();
    _animationController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant UnifiedSidebarScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    // When auto-hide is off, always keep the mobile section pills expanded.
    if (!widget.autoHideMobileTabsOnScroll && !_wantMobileTabs) {
      _setMobileTabsVisible(true);
    }
  }

  bool _resolveCompact(bool isTablet) {
    if (widget.forceCompact) return true;
    if (_collapsedOverride != null) return _collapsedOverride!;
    return isTablet;
  }

  Future<void> _loadCollapsedPref() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final collapsed = prefs.getBool(_collapsedPrefKey);
      if (!mounted || collapsed == null) return;
      setState(() {
        _collapsedOverride = collapsed;
        _animationController.value = collapsed ? 0.0 : 1.0;
      });
    } catch (_) {}
  }

  Future<void> _persistCollapsed(bool collapsed) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_collapsedPrefKey, collapsed);
    } catch (_) {}
  }

  void _toggleSidebar() {
    final width = MediaQuery.sizeOf(context).width;
    final isTablet =
        width >= widget.tabletBreakpoint && width < widget.desktopBreakpoint;
    final currentlyCompact = _resolveCompact(isTablet);
    final nextCollapsed = !currentlyCompact;
    setState(() {
      _collapsedOverride = nextCollapsed;
      if (nextCollapsed) {
        _animationController.reverse();
      } else {
        _animationController.forward();
      }
    });
    unawaited(_persistCollapsed(nextCollapsed));
  }

  void _setMobileTabsVisible(bool visible) {
    if (_wantMobileTabs == visible) return;
    _wantMobileTabs = visible;
    _mobileTabScrollAccum = 0;
    if (visible) {
      _mobileTabsController.forward();
    } else {
      _mobileTabsController.reverse();
    }
  }

  bool _handleMobileTabScroll(ScrollNotification notification) {
    if (!widget.autoHideMobileTabsOnScroll) return false;
    if (notification.metrics.axis != Axis.vertical) return false;

    // Always reveal when content is back at (or above) the top.
    if (notification.metrics.pixels <= 0) {
      _setMobileTabsVisible(true);
      _mobileTabScrollAccum = 0;
      return false;
    }

    if (notification is! ScrollUpdateNotification) return false;
    final delta = notification.scrollDelta ?? 0;
    if (delta == 0) return false;

    // Accumulate in the current direction; reset when direction flips.
    if ((_mobileTabScrollAccum > 0 && delta < 0) ||
        (_mobileTabScrollAccum < 0 && delta > 0)) {
      _mobileTabScrollAccum = 0;
    }
    _mobileTabScrollAccum += delta;

    if (_mobileTabScrollAccum > _mobileTabScrollThreshold && _wantMobileTabs) {
      _setMobileTabsVisible(false);
    } else if (_mobileTabScrollAccum < -_mobileTabScrollThreshold &&
        !_wantMobileTabs) {
      _setMobileTabsVisible(true);
    }

    return false;
  }

  Widget _buildMobilePillRowWithSearch(
    BuildContext context,
    List<SecondarySidebarItem> items,
  ) {
    return _buildAnimatedMobilePillTabs(context, items);
  }

  Widget _buildAnimatedMobilePillTabs(
    BuildContext context,
    List<SecondarySidebarItem> items,
  ) {
    return ClipRect(
      child: SizeTransition(
        sizeFactor: _mobileTabsFactor,
        axisAlignment: -1,
        child: FadeTransition(
          opacity: _mobileTabsFactor,
          child: SlideTransition(
            position: _mobileTabsSlide,
            child: _buildMobilePillTabs(context, items),
          ),
        ),
      ),
    );
  }

  Widget _buildMobilePillTabs(
      BuildContext context, List<SecondarySidebarItem> items) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = _resolvedColor;
    // User requested up to 6 elements to be percentage based, so fillTrack up to 6
    final fillTrack = items.length <= 6;
    final selectedIndex = items.indexWhere((item) => item.isSelected);
    final selectedKey = GlobalKey();
    // Taller track so label sits above icon (not cramped side-by-side).
    const trackHeight = 58.0;
    const segmentHeight = 50.0;
    final manyTabs = items.length >= 6;

    if (!fillTrack &&
        selectedIndex >= 0 &&
        selectedIndex != _lastEnsuredMobileTabIndex) {
      _lastEnsuredMobileTabIndex = selectedIndex;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final selectedContext = selectedKey.currentContext;
        if (selectedContext != null && mounted) {
          Scrollable.ensureVisible(
            selectedContext,
            alignment: 0.4,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
          );
        }
      });
    }

    Widget buildSearchPin() {
      final scope = MobileSearchScope.maybeOf(context);
      final highlight = scope?.highlightSearch ?? false;
      final highlightColor = scope?.searchHighlightColor ?? accent;
      final iconColor = highlight ? highlightColor : accent;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          // Prefer AppShell fullscreen overlay when wired.
          if (MobileSearchScope.tryOpenGlobalSearch(context)) return;
          // Fallback for hosts without shell overlay.
          MobileSearchScope.setOpen(context, true);
          setState(() => _mobileSearchOpen = true);
        },
        child: Container(
          width: 44,
          height: segmentHeight,
          alignment: Alignment.center,
          decoration: highlight
              ? BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: highlightColor.withValues(alpha: 0.32),
                      blurRadius: 14,
                      spreadRadius: 1,
                    ),
                  ],
                )
              : null,
          child: Icon(
            Icons.search_rounded,
            color: iconColor,
            size: 22,
          ),
        ),
      );
    }

    Color contrastForeground(Color background, Color preferredFg) {
      final bgBrightness = ThemeData.estimateBrightnessForColor(background);
      if (ThemeData.estimateBrightnessForColor(preferredFg) != bgBrightness) {
        return preferredFg;
      }
      return bgBrightness == Brightness.dark ? Colors.white : Colors.black87;
    }

    Widget buildSegment(SecondarySidebarItem item, {Key? key}) {
      final isSelected = item.isSelected;
      final colors = context.colors;
      final itemColor = item.accentColor ?? _resolvedColor;
      final selectedBg = itemColor.withValues(alpha: isDark ? 0.35 : 0.9);
      // Composite translucent pill fill against its backdrop so dark themes
      // with dark actionPrimaryFg (e.g. Imperial Gold, Cyber Neon) keep legible
      // foreground ink instead of painting near-black text on a dark pill.
      final effectiveSelectedBg = Color.alphaBlend(
        selectedBg,
        isDark ? colors.scaffoldBackground : colors.cardSurface,
      );
      final selectedFg =
          contrastForeground(effectiveSelectedBg, colors.actionPrimaryFg);
      final fg = isSelected ? selectedFg : colors.textPrimary;
      final iconFg = isSelected ? selectedFg : colors.textSecondary;

      return GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: item.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          height: segmentHeight,
          margin: const EdgeInsets.symmetric(horizontal: 1),
          padding: EdgeInsets.symmetric(
            horizontal: fillTrack ? 4 : (manyTabs ? 10 : 12),
            vertical: 4,
          ),
          decoration: BoxDecoration(
            color: isSelected
                ? itemColor.withValues(alpha: isDark ? 0.35 : 0.9)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
            boxShadow: isSelected && isDark
                ? [
                    BoxShadow(
                      color: itemColor.withValues(alpha: 0.35),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          // Stack like global bottom nav: label above, icon below — not side-by-side.
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.max,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  item.displayTitle,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: manyTabs ? 9.5 : 10.5,
                    height: 1.05,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                    color: fg,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Icon(
                item.icon,
                size: manyTabs ? 16 : 18,
                color: iconFg,
              ),
            ],
          ),
        ),
      );
    }

    final trailing = widget.mobilePillTrailing;
    final trackChild = fillTrack
        ? Row(
            children: [
              if (widget.enableMobileSearch) buildSearchPin(),
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: buildSegment(
                    items[i],
                    key: i == selectedIndex ? selectedKey : null,
                  ),
                ),
              if (trailing != null) trailing,
            ],
          )
        : Row(
            children: [
              if (widget.enableMobileSearch) buildSearchPin(),
              Expanded(
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 2),
                  itemBuilder: (context, index) => buildSegment(
                    items[index],
                    key: index == selectedIndex ? selectedKey : null,
                  ),
                ),
              ),
              if (trailing != null) trailing,
            ],
          );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
      child: NavigationChrome.glass(
        context: context,
        isDark: isDark,
        borderRadius: 24,
        child: SizedBox(
          height: trackHeight,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: trackChild,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = BrowserZoomScope.layoutWidthOf(context);
        final isTablet = width >= widget.tabletBreakpoint &&
            width < widget.desktopBreakpoint;
        final isMobile = width < widget.tabletBreakpoint;

        // Mobile Layout: Top Navigation Tabs + Clean Global Bottom Nav
        if (isMobile) {
          // Flatten items
          List<SecondarySidebarItem> flatItems = [];
          if (widget.items != null) {
            flatItems = widget.items!;
          } else if (widget.sections != null) {
            for (var section in widget.sections!) {
              if (section.items != null) {
                flatItems.addAll(section.items!);
              }
            }
          }

          final topInset = widget.showAppBarOnMobile
              ? 0.0
              : MediaQuery.paddingOf(context).top;

          return Scaffold(
            appBar: widget.showAppBarOnMobile
                ? AppBar(
                    title: widget.titleWidget ?? Text(_resolvedTitle ?? ''),
                    backgroundColor: Colors.transparent,
                    elevation: 0,
                    // Keep title centered even when a custom leading (e.g. All Indices) is present.
                    centerTitle: widget.titleWidget == null,
                    titleSpacing: widget.titleWidget != null ? 12 : null,
                    automaticallyImplyLeading: false,
                    leadingWidth: widget.mobileLeading != null
                        ? (widget.mobileLeadingWidth ?? 118)
                        : null,
                    leading: widget.mobileLeading ??
                        (widget.showMobileMenuButton
                            ? IconButton(
                                icon: const Icon(Icons.menu_rounded),
                                tooltip: 'Module menu',
                                onPressed: widget.onMobileMenuTap ??
                                    () => _showMobileMenu(context),
                              )
                            : null),
                    actions: [
                      ...?widget.headerActions,
                    ],
                  )
                : null,
            body: Builder(
              builder: (context) {
                final keyboardInset = _mobileSearchOpen
                    ? MediaQuery.viewInsetsOf(context).bottom
                    : 0.0;
                final column = Column(
                  children: [
                    if (topInset > 0) SizedBox(height: topInset),
                    if (flatItems.isNotEmpty)
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        child: () {
                          final scope = MobileSearchScope.maybeOf(context);
                          final shellHandlesSearch = scope?.liveSearch != null;
                          // Shell hosts fullscreen overlay — keep pill strip.
                          if (shellHandlesSearch ||
                              !_mobileSearchOpen ||
                              !widget.enableMobileSearch) {
                            return KeyedSubtree(
                              key: const ValueKey('module-pills'),
                              child: _buildMobilePillRowWithSearch(
                                context,
                                flatItems,
                              ),
                            );
                          }
                          return MobileInlineSearchField(
                            key: const ValueKey('module-search'),
                            items: MobileSearchScope.itemsOf(context),
                            onClose: () {
                              MobileSearchScope.setOpen(context, false);
                              setState(() => _mobileSearchOpen = false);
                            },
                          );
                        }(),
                      ),
                    if (widget.mobileStickyHeader != null && !_mobileSearchOpen)
                      widget.mobileStickyHeader!,
                    Expanded(
                      child: NotificationListener<ScrollNotification>(
                        onNotification: _handleMobileTabScroll,
                        child: widget.body,
                      ),
                    ),
                    if (keyboardInset > 0) SizedBox(height: keyboardInset),
                  ],
                );
                if (widget.module == null) return column;
                return ModuleColorProvider(
                  module: widget.module!,
                  child: column,
                );
              },
            ),
            floatingActionButton: widget.floatingActionButton,
            resizeToAvoidBottomInset: false,
          );
        }

        // Desktop / Tablet Layout
        final targetCompact = _resolveCompact(isTablet);
        final targetWidth =
            targetCompact ? widget.compactWidth : widget.fullWidth;

        if (_lastTargetWidth != targetWidth) {
          _lastTargetWidth = targetWidth;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || _animationController.isAnimating) return;
            _animationController.animateTo(
              targetCompact ? 0.0 : 1.0,
              duration: const Duration(milliseconds: 300),
            );
          });
        }

        // Background Decorations (Glass vs Solid)
        final bgDecoration = widget.enableGlass
            ? AppGlassmorphismV2.techBackground(isDark: widget.isDark)
            : BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor);

        // Body Color (Transparent if Glass, else default)
        final bodyColor = widget.enableGlass
            ? Colors.transparent
            : Theme.of(context).scaffoldBackgroundColor;

        final desktopStack = AnimatedBuilder(
          animation: _widthAnimation,
          builder: (context, child) {
            final sidebarWidth = _widthAnimation.value;
            // Track chrome with width mid-tween so labels do not snap on tap.
            final isCompact = _animationController.value < 0.5;
            return _buildDesktopStack(
              bgDecoration: bgDecoration,
              bodyColor: bodyColor,
              sidebarWidth: sidebarWidth,
              isCompact: isCompact,
              body: child!,
            );
          },
          child: widget.body,
        );

        return Scaffold(
          resizeToAvoidBottomInset: false,
          floatingActionButton: widget.floatingActionButton,
          body: widget.module != null
              ? ModuleColorProvider(
                  module: widget.module!,
                  child: desktopStack,
                )
              : desktopStack,
        );
      },
    );
  }

  Widget _buildDesktopStack({
    required BoxDecoration bgDecoration,
    required Color bodyColor,
    required double sidebarWidth,
    required bool isCompact,
    required Widget body,
  }) {
    return Container(
      decoration: bgDecoration,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: sidebarWidth,
            child: ClipRect(
              child: _buildSidebarContent(
                isCompact: isCompact,
                width: sidebarWidth,
              ),
            ),
          ),
          Expanded(
            child: Container(
              clipBehavior: Clip.hardEdge,
              decoration: BoxDecoration(color: bodyColor),
              child: ScopedContentOverlayHost(
                controller: widget.contentOverlayController,
                child: body,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomNavigationBar(BuildContext context) {
    // 1. Flatten items list
    List<SecondarySidebarItem> flatItems = [];
    if (widget.items != null) {
      flatItems = widget.items!;
    } else if (widget.sections != null) {
      for (var section in widget.sections!) {
        if (section.items != null) {
          flatItems.addAll(section.items!);
        }
      }
    }

    // Convert to BottomNavigationBarItems
    // Limit to 4 items + Global Back Button logic handled inside ModuleBottomNavigation
    final displayItems = flatItems.take(4).toList();

    // Check if we have a primary action (FAB) to show
    // We can infer this from the floatingActionButton widget if it's an Icon?
    // Or we rely on the ModuleBottomNavigation's standard styling.
    // For now, let's just use the navigation items.

    final navItems = displayItems
        .map((item) => BottomNavigationBarItem(
              icon: Icon(item.icon),
              label: item.title,
            ))
        .toList();

    return ModuleBottomNavigation(
      items: navItems,
      currentIndex:
          _mobileSelectedIndex < displayItems.length ? _mobileSelectedIndex : 0,
      onTap: (index) {
        if (index < displayItems.length) {
          setState(() {
            _mobileSelectedIndex = index;
          });
          displayItems[index].onTap?.call();
        }
      },
      onBackToGlobal: widget.onBackToGlobal,
      accentColor: _resolvedColor,
      // We can pass a FAB icon if we want the "Center +" look.
      // This would ideally come from a property "primaryAction" or similar.
      // For now, we leave it layout-only, and let the Scaffold's FAB float above if set.
      // But ModuleBottomNavigation has layout for it.
      // Let's assume we want the specific visual from the image (embedded FAB).
      fabIcon: Icons.add, // Placeholder or passed prop?
      onFabTap: () {
        // Trigger generic primary action?
        // Ideally we expose a callback "onPrimaryAction"
        // For now, if widget.floatingActionButton is meant to be the primary action...
      },
    );
  }

  void _showMobileMenu(BuildContext context) {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Menu',
      barrierColor: Colors.black.withOpacity(0.6),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (_, __, ___) => const SizedBox(),
      transitionBuilder: (context, anim1, anim2, child) {
        final curve = CurvedAnimation(parent: anim1, curve: Curves.easeOutBack);

        return Stack(
          alignment: Alignment.bottomCenter,
          children: [
            Positioned(
              bottom: 100, // Float above bottom nav
              left: 16,
              right: 16,
              child: ScaleTransition(
                scale: curve,
                child: FadeTransition(
                  opacity: anim1,
                  child: Material(
                    color: Colors.transparent,
                    child: Container(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.of(context).size.height * 0.6,
                      ),
                      decoration: AppGlassmorphismV2.gradientBorderCard(
                        borderColors: [
                          _resolvedColor,
                          _resolvedColor.withOpacity(0.3)
                        ],
                        borderRadius: 24,
                        isDark: true, // Force dark premium look as per request
                        isGlowing: true,
                        borderWidth: 1.5,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // Header
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration:
                                          AppGlassmorphismV2.iconGlassContainer(
                                        color: _resolvedColor,
                                        size: 36,
                                        isDark: true,
                                      ),
                                      child: Icon(_resolvedIcon ?? Icons.menu,
                                          color: _resolvedColor, size: 20),
                                    ),
                                    const SizedBox(width: 12),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _resolvedTitle ?? 'Menu',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 18,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        if (_resolvedSubtitle != null)
                                          Text(
                                            _resolvedSubtitle!,
                                            style: TextStyle(
                                              color:
                                                  Colors.white.withOpacity(0.6),
                                              fontSize: 12,
                                            ),
                                          ),
                                      ],
                                    ),
                                    const Spacer(),
                                    IconButton(
                                      icon: const Icon(Icons.close,
                                          color: Colors.white54),
                                      onPressed: () => Navigator.pop(context),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 20),
                                const Divider(color: Colors.white10),
                                const SizedBox(height: 10),

                                // Actions & Custom Widgets
                                if (widget.sections != null)
                                  ...widget.sections!
                                      .where((s) => s.customWidget != null)
                                      .map((section) {
                                    return Container(
                                      margin: const EdgeInsets.only(bottom: 16),
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withOpacity(0.03),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                            color:
                                                Colors.white.withOpacity(0.05)),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (section.title.isNotEmpty)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                  bottom: 10, left: 4),
                                              child: Text(
                                                section.title.toUpperCase(),
                                                style: TextStyle(
                                                  color: _resolvedColor
                                                      .withOpacity(0.8),
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                  letterSpacing: 1.5,
                                                ),
                                              ),
                                            ),
                                          section.customWidget!,
                                        ],
                                      ),
                                    );
                                  }),

                                // Back to Dashboard Button
                                if (widget.onBackToGlobal != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: InkWell(
                                      onTap: () {
                                        Navigator.pop(context);
                                        widget.onBackToGlobal!();
                                      },
                                      borderRadius: BorderRadius.circular(16),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 16, horizontal: 20),
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            colors: [
                                              const Color(0xFFFF6B6B)
                                                  .withOpacity(0.2),
                                              const Color(0xFFFF6B6B)
                                                  .withOpacity(0.05),
                                            ],
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          border: Border.all(
                                            color: const Color(0xFFFF6B6B)
                                                .withOpacity(0.3),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            const Icon(Icons.logout_rounded,
                                                color: Color(0xFFFF6B6B),
                                                size: 20),
                                            const SizedBox(width: 10),
                                            const Text(
                                              'Back to Dashboard',
                                              style: TextStyle(
                                                color: Color(0xFFFF6B6B),
                                                fontSize: 14,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),

                                // Theme Toggle Button
                                if (widget.onThemeToggle != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 12),
                                    child: InkWell(
                                      onTap: () {
                                        Navigator.pop(context);
                                        widget.onThemeToggle!();
                                      },
                                      borderRadius: BorderRadius.circular(16),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 16, horizontal: 20),
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            colors: [
                                              _resolvedColor.withOpacity(0.2),
                                              _resolvedColor.withOpacity(0.05),
                                            ],
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          border: Border.all(
                                            color:
                                                _resolvedColor.withOpacity(0.3),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              Icons.palette_rounded,
                                              color: _resolvedColor,
                                              size: 20,
                                            ),
                                            const SizedBox(width: 10),
                                            Text(
                                              'Change theme',
                                              style: TextStyle(
                                                color: _resolvedColor,
                                                fontSize: 14,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),

                                // Profile & Settings Button
                                if (widget.onProfileTap != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 12),
                                    child: InkWell(
                                      onTap: () {
                                        Navigator.pop(context);
                                        widget.onProfileTap!();
                                      },
                                      borderRadius: BorderRadius.circular(16),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 16, horizontal: 20),
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            colors: [
                                              _resolvedColor.withOpacity(0.15),
                                              _resolvedColor.withOpacity(0.05),
                                            ],
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          border: Border.all(
                                            color:
                                                _resolvedColor.withOpacity(0.2),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              Icons.person_outline_rounded,
                                              color: _resolvedColor,
                                              size: 20,
                                            ),
                                            const SizedBox(width: 10),
                                            Text(
                                              'Profile & Settings',
                                              style: TextStyle(
                                                color: _resolvedColor,
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),

                                // Logout Button
                                if (widget.onLogout != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 12),
                                    child: InkWell(
                                      onTap: () {
                                        Navigator.pop(context);
                                        widget.onLogout!();
                                      },
                                      borderRadius: BorderRadius.circular(16),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 16, horizontal: 20),
                                        decoration: BoxDecoration(
                                          color: Colors.red.withOpacity(0.1),
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          border: Border.all(
                                            color: Colors.red.withOpacity(0.3),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              Icons.logout_rounded,
                                              color: Colors.red,
                                              size: 20,
                                            ),
                                            const SizedBox(width: 10),
                                            Text(
                                              'Logout',
                                              style: TextStyle(
                                                color: Colors.red,
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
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
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildSidebarContent({
    required bool isCompact,
    required double width,
  }) {
    return Theme(
      data: Theme.of(context).copyWith(
        primaryColor: _resolvedColor,
        colorScheme: Theme.of(context).colorScheme.copyWith(
              primary: _resolvedColor,
              secondary: _resolvedColor,
            ),
      ),
      child: SecondarySidebar(
        title: _resolvedTitle,
        subtitle: _resolvedSubtitle,
        icon: _resolvedIcon ?? Icons.dashboard,
        accentColor: _resolvedColor,
        width: width,
        isCompact: isCompact,
        onToggleCollapse: _toggleSidebar,
        items: widget.items,
        sections: widget.sections,
        footer: widget.footer,
        header: widget.header,
      ),
    );
  }
}
