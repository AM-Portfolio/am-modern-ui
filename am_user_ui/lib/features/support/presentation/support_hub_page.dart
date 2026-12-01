import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:am_auth_ui/am_auth_ui.dart';
import 'package:am_design_system/am_design_system.dart';

import '../data/support_api_service.dart';
import '../data/support_models.dart';
import 'support_issue_form_page.dart';

enum _SupportFilter { all, open, closed }

class SupportHubPage extends StatefulWidget {
  const SupportHubPage({
    this.onClose,
    this.onOpenIssue,
    this.onCreateIssue,
    super.key,
  });

  final VoidCallback? onClose;
  final void Function(String issueId)? onOpenIssue;
  final VoidCallback? onCreateIssue;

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

  @override
  void initState() {
    super.initState();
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

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _api.listIssues();
      if (!mounted) return;
      setState(() {
        _list = list;
        _loading = false;
        if (_selectedId != null &&
            !_list.items.any((i) => i.id == _selectedId)) {
          _selectedId = null;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  List<SupportIssue> get _visible {
    switch (_filter) {
      case _SupportFilter.open:
        return _list.items.where((i) => i.isOpenBucket).toList();
      case _SupportFilter.closed:
        return _list.items.where((i) => i.isClosedBucket).toList();
      case _SupportFilter.all:
        return _list.items;
    }
  }

  int get _openCount => _list.items.where((i) => i.isOpenBucket).length;
  int get _closedCount => _list.items.where((i) => i.isClosedBucket).length;

  Future<void> _openCreate() async {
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

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Help & Support'),
            Text(
              'Track, view and manage your support tickets.',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400),
            ),
          ],
        ),
        leading: widget.onClose == null
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: widget.onClose,
              ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _reload,
            icon: const Icon(Icons.refresh),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              onPressed: _openCreate,
              icon: const Icon(Icons.add),
              label: const Text('New Ticket'),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: wide
            ? Row(
                children: [
                  SizedBox(width: 360, child: _buildListPane()),
                  const VerticalDivider(width: 1),
                  Expanded(child: _buildDetailPane()),
                ],
              )
            : _buildListPane(),
      ),
    );
  }

  Widget _buildListPane() {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        SegmentedButton<_SupportFilter>(
          segments: [
            ButtonSegment(
              value: _SupportFilter.all,
              label: Text('All (${_list.total})'),
            ),
            ButtonSegment(
              value: _SupportFilter.open,
              label: Text('Open ($_openCount)'),
            ),
            ButtonSegment(
              value: _SupportFilter.closed,
              label: Text('Closed ($_closedCount)'),
            ),
          ],
          selected: {_filter},
          onSelectionChanged: (s) => setState(() => _filter = s.first),
        ),
        const SizedBox(height: AppSpacing.md),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(48),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_error != null)
          Text(_error!, style: TextStyle(color: context.colors.statusError))
        else if (_visible.isEmpty)
          const Padding(
            padding: EdgeInsets.all(48),
            child: Center(child: Text('No support tickets yet')),
          )
        else
          ..._visible.map(_ticketCard),
      ],
    );
  }

  Widget _buildDetailPane() {
    if (_selectedId == null) {
      return const Center(child: Text('Select a ticket'));
    }
    return SupportIssueFormPage(
      key: ValueKey(_selectedId),
      api: _api,
      issueId: _selectedId,
      embedded: true,
      onClose: () {
        setState(() => _selectedId = null);
        _reload();
      },
    );
  }

  Widget _ticketCard(SupportIssue issue) {
    final selected = issue.id == _selectedId;
    final open = issue.isOpenBucket;
    return Card(
      elevation: selected ? 2 : 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).dividerColor,
          width: selected ? 2 : 1,
        ),
      ),
      child: ListTile(
        leading: Icon(
          issue.category == 'bug' ? Icons.bug_report_outlined : Icons.help_outline,
        ),
        title: Text(issue.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          '${issue.ticketCode} · ${issue.category} · ${_fmt(issue.updatedAt)}',
        ),
        trailing: _StatusChip(status: issue.status, open: open),
        onTap: () => _openIssue(issue),
      ),
    );
  }

  String _fmt(DateTime dt) {
    final local = dt.toLocal();
    return '${local.day.toString().padLeft(2, '0')} '
        '${_month(local.month)} ${local.year}';
  }

  String _month(int m) {
    const names = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return names[m - 1];
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status, required this.open});

  final String status;
  final bool open;

  @override
  Widget build(BuildContext context) {
    final color = open ? Colors.green : Colors.blueGrey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status.replaceAll('_', ' '),
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
