import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:am_auth_ui/am_auth_ui.dart';
import 'package:am_design_system/am_design_system.dart';

import '../data/support_api_service.dart';
import '../data/support_models.dart';
import 'support_glass.dart';
import 'support_issue_form_page.dart';
import 'support_ui_tokens.dart';

enum _SupportFilter { all, open, closed }

/// Tickets shown per page in the list pane.
const _kTicketPageSize = 10;

/// Largest page the issues endpoint accepts. The endpoint has no status
/// parameter, so status filtering and paging run on this fetched batch.
const _kFetchLimit = 100;

/// Upper bound on list pages per reload, so a misbehaving total can't loop.
const _kMaxFetchPages = 50;

class SupportHubPage extends StatefulWidget {
  const SupportHubPage({
    this.onClose,
    this.onCreateIssue,
    this.selectedIssueId,
    this.onSelectIssue,
    this.onClearSelection,

    /// Legacy: when set without [onSelectIssue], opens issue via callback (leaves hub).
    this.onOpenIssue,
    super.key,
  });

  final VoidCallback? onClose;
  final VoidCallback? onCreateIssue;
  final String? selectedIssueId;
  final void Function(String issueId)? onSelectIssue;
  final VoidCallback? onClearSelection;
  final void Function(String issueId)? onOpenIssue;

  @override
  State<SupportHubPage> createState() => _SupportHubPageState();
}

class _SupportHubPageState extends State<SupportHubPage> {
  late final SupportApiService _api;
  bool _loading = true;
  String? _error;
  SupportIssueList _list = const SupportIssueList(items: [], total: 0);
  _SupportFilter _filter = _SupportFilter.all;
  String? _selectedId;
  String _search = '';
  int _page = 0;
  bool _isWide = false;
  bool _didAutoSelect = false;

  /// Wide layout: the right pane shows the create form instead of a ticket.
  bool _creating = false;

  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selectedId = widget.selectedIssueId;
    final dio = Dio(
      BaseOptions(
        baseUrl: SupportApiService.baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 30),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        extra: kIsWeb ? const {'withCredentials': true} : null,
      ),
    );
    AuthProviders.attachAuthInterceptor(dio);
    _api = SupportApiService(dio);
    _reload();
  }

  @override
  void didUpdateWidget(covariant SupportHubPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedIssueId != oldWidget.selectedIssueId) {
      setState(() => _selectedId = widget.selectedIssueId);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Pages through the list until the server's total is reached, so filters
  /// and the Open/Closed counts cover older tickets too. Each page advances by
  /// what the server actually returned, in case it caps the page size.
  Future<SupportIssueList> _fetchAllIssues() async {
    final items = <SupportIssue>[];
    var total = 0;
    for (var page = 0; page < _kMaxFetchPages; page++) {
      final next = await _api.listIssues(
        limit: _kFetchLimit,
        offset: items.length,
      );
      total = next.total;
      if (next.items.isEmpty) break;
      items.addAll(next.items);
      if (items.length >= total) break;
    }
    return SupportIssueList(items: items, total: total);
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _fetchAllIssues();
      if (!mounted) return;
      setState(() {
        _list = list;
        _loading = false;
        if (_selectedId != null &&
            !_list.items.any((i) => i.id == _selectedId)) {
          _selectedId = null;
        }
      });
      _autoSelectNewest();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  /// Wide layout only: on the first load, open the most recently created
  /// ticket in the detail pane so the right side is never empty. Phones keep
  /// the plain list, since opening a ticket there would hide the list.
  void _autoSelectNewest() {
    if (_didAutoSelect || !_isWide || _selectedId != null) return;
    if (_list.items.isEmpty) return;
    _didAutoSelect = true;
    _openIssue(_newestIssue());
  }

  SupportIssue _newestIssue() =>
      _list.items.reduce((a, b) => a.createdAt.isAfter(b.createdAt) ? a : b);

  /// Status and search filtered tickets, newest first as returned by the API.
  List<SupportIssue> get _visible {
    Iterable<SupportIssue> items = _list.items;
    switch (_filter) {
      case _SupportFilter.open:
        items = items.where((i) => i.isOpenBucket);
      case _SupportFilter.closed:
        items = items.where((i) => i.isClosedBucket);
      case _SupportFilter.all:
        break;
    }
    final q = _search.trim().toLowerCase();
    if (q.isNotEmpty) {
      items = items.where((i) {
        return i.title.toLowerCase().contains(q) ||
            i.ticketCode.toLowerCase().contains(q) ||
            i.category.toLowerCase().contains(q) ||
            i.module.toLowerCase().contains(q);
      });
    }
    return items.toList();
  }

  int get _openCount => _list.items.where((i) => i.isOpenBucket).length;
  int get _closedCount => _list.items.where((i) => i.isClosedBucket).length;

  /// Wide: open the create form in the right pane and keep the list on the
  /// left. Phones keep the full-page flow.
  void _cancelCreate() => setState(() => _creating = false);

  /// After a ticket is created: refresh the list and open the newest ticket.
  Future<void> _onCreated() async {
    setState(() => _creating = false);
    await _reload();
    if (!mounted || _list.items.isEmpty) return;
    _openIssue(_newestIssue());
  }

  Future<void> _openCreate() async {
    if (_isWide) {
      setState(() => _creating = true);
      return;
    }
    if (widget.onCreateIssue != null) {
      widget.onCreateIssue!();
      return;
    }
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => SupportIssueFormPage(api: _api)),
    );
    if (created == true) _reload();
  }

  void _openIssue(SupportIssue issue) {
    if (_creating) setState(() => _creating = false);
    if (widget.onSelectIssue != null) {
      widget.onSelectIssue!(issue.id);
      setState(() => _selectedId = issue.id);
      return;
    }
    if (widget.onOpenIssue != null) {
      widget.onOpenIssue!(issue.id);
      return;
    }
    final wide = MediaQuery.sizeOf(context).width >= 900;
    if (wide) {
      setState(() => _selectedId = issue.id);
      return;
    }
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => SupportIssueFormPage(api: _api, issueId: issue.id),
          ),
        )
        .then((_) => _reload());
  }

  void _clearSelection() {
    if (widget.onClearSelection != null) {
      widget.onClearSelection!();
    }
    setState(() => _selectedId = null);
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    _isWide = wide;
    final showDetailOnly = !wide && _selectedId != null;

    return Scaffold(
      backgroundColor: context.colors.scaffoldBackground,
      body: Stack(
        children: [
          const Positioned.fill(child: SupportAurora()),
          SafeArea(
            bottom: false,
            child: RefreshIndicator(
              color: supportAccent(context),
              onRefresh: _reload,
              child: showDetailOnly
                  ? _buildDetailPane(fullPage: true)
                  : wide
                  ? Row(
                      children: [
                        SizedBox(width: 520, child: _buildListPane()),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(child: _buildDetailPane()),
                      ],
                    )
                  : _buildListPane(),
            ),
          ),
        ],
      ),
    );
  }

  /// Toolbar on top, ticket list in the middle, pager at the bottom. Only the
  /// list scrolls. On phones the pager lifts above the floating bottom nav.
  Widget _buildListPane() {
    final visible = _visible;
    final pageCount = visible.isEmpty
        ? 1
        : (visible.length + _kTicketPageSize - 1) ~/ _kTicketPageSize;
    final pageIndex = _page >= pageCount ? pageCount - 1 : _page;
    final start = pageIndex * _kTicketPageSize;
    final end = (start + _kTicketPageSize) < visible.length
        ? start + _kTicketPageSize
        : visible.length;
    final pageItems = visible.sublist(start, end);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.sm,
          ),
          child: _buildToolbar(),
        ),
        Expanded(child: _buildTicketList(pageItems)),
        _liftAboveBottomNav(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              0,
            ),
            child: GlassSurface(
              radius: 16,
              padding: const EdgeInsets.fromLTRB(16, 0, 4, 8),
              child: AmPaginationBar(
                currentPage: pageIndex,
                totalPages: pageCount,
                totalItems: visible.length,
                onPageChanged: (p) => setState(() => _page = p),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Row 1: back (when hosted) and search. Row 2: status pills and New Ticket
  /// on one row. The pills scroll sideways if the phone is too narrow.
  Widget _buildToolbar() {
    final back = widget.onClose == null
        ? null
        : GlassSurface(
            radius: 24,
            child: IconButton(
              tooltip: 'Back',
              icon: Icon(Icons.arrow_back, color: context.colors.textPrimary),
              onPressed: widget.onClose,
            ),
          );
    final search = GlassField(
      controller: _searchController,
      hint: 'Search by title, ticket or module',
      prefix: Icon(Icons.search, size: 20, color: context.colors.textTertiary),
      onChanged: (v) => setState(() {
        _search = v;
        _page = 0;
      }),
    );
    final pills = GlassPills<_SupportFilter>(
      options: _SupportFilter.values,
      selected: _filter,
      labelBuilder: _filterLabel,
      onSelected: (f) => setState(() {
        _filter = f;
        _page = 0;
      }),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (back != null) ...[back, const SizedBox(width: AppSpacing.xs)],
            Expanded(child: search),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(child: pills),
            const SizedBox(width: AppSpacing.sm),
            SupportButton(
              text: 'New Ticket',
              icon: Icons.add,
              height: 40,
              onPressed: _openCreate,
            ),
          ],
        ),
      ],
    );
  }

  /// Lifts [child] above the floating company nav on phones. The nav slides
  /// away with [GlobalBottomNavVisibility.factor], so the lift follows it.
  Widget _liftAboveBottomNav({required Widget child}) {
    if (_isWide) return child;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    return ValueListenableBuilder<double>(
      valueListenable: GlobalBottomNavVisibility.factor,
      builder: (context, navFactor, _) {
        final t = navFactor.clamp(0.0, 1.0);
        final lift = PlatformConstants.mobileBottomNavHeight + AppSpacing.md;
        return Padding(
          padding: EdgeInsets.only(
            bottom: AppSpacing.sm + safeBottom + lift * t,
          ),
          child: child,
        );
      },
    );
  }

  String _filterLabel(_SupportFilter f) => switch (f) {
    _SupportFilter.all => 'All ${_list.total}',
    _SupportFilter.open => 'Open $_openCount',
    _SupportFilter.closed => 'Closed $_closedCount',
  };

  /// Scrollable list for the current page. Loading, error and empty states
  /// are also scrollable so pull-to-refresh still works.
  Widget _buildTicketList(List<SupportIssue> pageItems) {
    if (_loading) {
      return _scrollableMessage(
        CircularProgressIndicator(color: context.colors.actionPrimaryBg),
      );
    }
    if (_error != null) {
      return _scrollableMessage(
        Text(_error!, style: TextStyle(color: context.colors.statusError)),
      );
    }
    if (pageItems.isEmpty) {
      return _scrollableMessage(
        Text(
          _list.items.isEmpty
              ? 'No support tickets yet'
              : 'No tickets match this filter',
          style: TextStyle(color: context.colors.textSecondary),
        ),
      );
    }
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      itemCount: pageItems.length,
      itemBuilder: (_, i) => _ticketCard(pageItems[i]),
    );
  }

  Widget _scrollableMessage(Widget child) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(48),
      children: [Center(child: child)],
    );
  }

  Widget _buildDetailPane({bool fullPage = false}) {
    if (_creating) {
      return SupportIssueFormPage(
        key: const ValueKey('create'),
        api: _api,
        embedded: true,
        onClose: _cancelCreate,
        onCreated: _onCreated,
      );
    }
    if (_selectedId == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.headphones_outlined,
              size: 48,
              color: supportAccent(context).withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            Text(
              'Select a ticket',
              style: TextStyle(
                color: context.colors.textSecondary,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Choose a ticket from the list to view details.',
              style: TextStyle(
                color: context.colors.textTertiary,
                fontSize: 13,
              ),
            ),
          ],
        ),
      );
    }
    return SupportIssueFormPage(
      key: ValueKey(_selectedId),
      api: _api,
      issueId: _selectedId,
      embedded: !fullPage,
      onClose: _clearSelection,
    );
  }

  Widget _ticketCard(SupportIssue issue) {
    final c = context.colors;
    final moduleAccent = supportAccent(context);
    final selected = issue.id == _selectedId && !_creating;
    final open = issue.isOpenBucket;
    final statusTint = open ? c.statusSuccess : c.textSecondary;
    final icon = SupportUi.ticketIcon(
      category: issue.category,
      module: issue.module,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassSurface(
        radius: 16,
        // Selected follows the module color; otherwise open is green and
        // closed is grey so the two read apart at a glance.
        accent: selected ? moduleAccent : statusTint,
        accentStrength: selected ? 0.26 : 0.10,
        borderWidth: selected ? 1.6 : 1,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        onTap: () => _openIssue(issue),
        child: Row(
          children: [
            GlassSurface(
              radius: 12,
              accent: selected ? moduleAccent : null,
              accentStrength: 0.30,
              child: SizedBox(
                width: 40,
                height: 40,
                child: Icon(
                  icon,
                  color: selected ? c.textPrimary : c.textSecondary,
                  size: 20,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    issue.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: c.textPrimary,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${issue.ticketCode} \u00b7 ${SupportUi.categoryLabel(issue.category)} \u00b7 ${SupportUi.formatDate(issue.updatedAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.textSecondary, fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            _StatusBadge(status: issue.status, open: open),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right, color: c.textTertiary),
          ],
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status, required this.open});

  final String status;
  final bool open;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = open ? c.statusSuccess : c.textSecondary;
    return GlassSurface(
      radius: 20,
      accent: color,
      accentStrength: 0.22,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Text(
        SupportUi.statusLabel(status),
        style: TextStyle(
          color: open ? c.statusSuccess : c.textPrimary,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
