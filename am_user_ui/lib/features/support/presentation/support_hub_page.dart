import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:am_auth_ui/am_auth_ui.dart';
import 'package:am_design_system/am_design_system.dart';

import '../data/support_api_service.dart';
import '../data/support_models.dart';
import 'support_issue_form_page.dart';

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
  bool _showCancelled = false;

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
    if (_showCancelled) return _list.items;
    return _list.items.where((i) => i.status != 'cancelled').toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Help & Support'),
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
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          if (widget.onCreateIssue != null) {
            widget.onCreateIssue!();
            return;
          }
          final created = await Navigator.of(context).push<bool>(
            MaterialPageRoute(
              builder: (_) => SupportIssueFormPage(api: _api),
            ),
          );
          if (created == true) _reload();
        },
        icon: const Icon(Icons.add),
        label: const Text('New ticket'),
      ),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Show cancelled'),
              value: _showCancelled,
              onChanged: (v) => setState(() => _showCancelled = v),
            ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_error!, style: TextStyle(color: context.colors.statusError)),
              )
            else if (_visible.isEmpty)
              const Padding(
                padding: EdgeInsets.all(48),
                child: Center(child: Text('No support tickets yet')),
              )
            else
              ..._visible.map((issue) {
                final muted = issue.status == 'cancelled';
                return Card(
                  color: muted
                      ? (isDark ? Colors.white10 : Colors.black12)
                      : null,
                  child: ListTile(
                    title: Text(
                      issue.title,
                      style: muted
                          ? const TextStyle(
                              decoration: TextDecoration.lineThrough,
                            )
                          : null,
                    ),
                    subtitle: Text(
                      '${issue.status} · ${issue.category} · ${_fmt(issue.updatedAt)}',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      if (widget.onOpenIssue != null) {
                        widget.onOpenIssue!(issue.id);
                        return;
                      }
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => SupportIssueFormPage(
                            api: _api,
                            issueId: issue.id,
                          ),
                        ),
                      ).then((_) => _reload());
                    },
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  String _fmt(DateTime dt) {
    final local = dt.toLocal();
    return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
  }
}
