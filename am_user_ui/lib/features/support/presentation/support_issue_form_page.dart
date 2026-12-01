import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:am_common/am_common.dart';
import 'package:am_design_system/am_design_system.dart';

import '../data/support_api_service.dart';
import '../data/support_models.dart';
import '../data/support_title_presets.dart';

class SupportIssueFormPage extends ConsumerStatefulWidget {
  const SupportIssueFormPage({
    required this.api,
    this.issueId,
    this.onClose,
    this.embedded = false,
    this.initialModule,
    this.initialTitle,
    this.initialPresetId,
    super.key,
  });

  final SupportApiService api;
  final String? issueId;
  final VoidCallback? onClose;
  final bool embedded;
  final String? initialModule;
  final String? initialTitle;
  final String? initialPresetId;

  @override
  ConsumerState<SupportIssueFormPage> createState() =>
      _SupportIssueFormPageState();
}

class _SupportIssueFormPageState extends ConsumerState<SupportIssueFormPage>
    with SingleTickerProviderStateMixin {
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _comment = TextEditingController();
  late TabController _tabs;
  String _category = 'bug';
  String _module = 'other';
  String? _presetId;
  List<String> _attachmentUrls = [];
  SupportIssue? _issue;
  List<SupportComment> _comments = [];
  bool _loading = false;
  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.issueId != null;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _module = widget.initialModule ?? 'other';
    _presetId = widget.initialPresetId;
    if (widget.initialTitle != null && widget.initialTitle!.isNotEmpty) {
      _title.text = widget.initialTitle!;
    } else if (_presetId != null) {
      final p = supportPresetById(_presetId!);
      if (p != null && p.id != 'other.custom') {
        _title.text = p.title;
        if (p.hintDescription.isNotEmpty) {
          _description.text = p.hintDescription;
        }
      }
    }
    if (_isEdit) {
      _load();
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    _title.dispose();
    _description.dispose();
    _comment.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final issue = await widget.api.getIssue(widget.issueId!);
      final comments = await widget.api.listComments(widget.issueId!);
      if (!mounted) return;
      setState(() {
        _issue = issue;
        _comments = comments;
        _title.text = issue.title;
        _description.text = issue.description;
        _category = issue.category;
        _module = issue.module;
        _presetId = issue.titlePresetId;
        _attachmentUrls = List.of(issue.attachmentUrls);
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

  Future<void> _pickAndUpload() async {
    try {
      final picker = ImagePicker();
      final file = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final b64 = base64Encode(bytes);
      final uploader = await ref.read(fileUploadServiceProvider.future);
      final url = await uploader.uploadFile(
        file.name,
        folder: 'support',
        metadata: {'fileContent': b64},
      );
      if (url.isEmpty) throw Exception('Upload returned empty URL');
      setState(() => _attachmentUrls = [..._attachmentUrls, url]);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Upload failed: $e')),
      );
    }
  }

  void _applyPreset(SupportTitlePreset preset) {
    setState(() {
      _presetId = preset.id;
      if (preset.id != 'other.custom') {
        _title.text = preset.title;
        if (preset.hintDescription.isNotEmpty && _description.text.isEmpty) {
          _description.text = preset.hintDescription;
        }
      }
    });
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Title is required');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (_isEdit) {
        if (_issue == null || !_issue!.isEditable) {
          throw Exception('This ticket can no longer be edited');
        }
        await widget.api.updateIssue(
          widget.issueId!,
          title: title,
          description: _description.text.trim(),
          category: _category,
          module: _module,
          attachmentUrls: _attachmentUrls,
        );
      } else {
        await widget.api.createIssue(
          title: title,
          description: _description.text.trim(),
          category: _category,
          module: _module,
          titlePresetId: _presetId,
          attachmentUrls: _attachmentUrls,
          pageUrl: kIsWeb ? Uri.base.toString() : null,
        );
      }
      if (!mounted) return;
      if (widget.onClose != null) {
        widget.onClose!();
      } else {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _cancelTicket() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete ticket?'),
        content: const Text('This cancels the ticket. You can’t undo this.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _saving = true);
    try {
      await widget.api.cancelIssue(widget.issueId!);
      if (!mounted) return;
      if (widget.onClose != null) {
        widget.onClose!();
      } else {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _sendComment() async {
    final body = _comment.text.trim();
    if (body.isEmpty || widget.issueId == null) return;
    setState(() => _saving = true);
    try {
      final c = await widget.api.addComment(widget.issueId!, body);
      if (!mounted) return;
      setState(() {
        _comments = [..._comments, c];
        _comment.clear();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editable = !_isEdit || (_issue?.isEditable ?? false);
    final group = supportModuleById(_module) ?? kSupportModuleGroups.last;
    final body = _loading
        ? const Center(child: CircularProgressIndicator())
        : Column(
            children: [
              if (_isEdit) ...[
                TabBar(
                  controller: _tabs,
                  tabs: [
                    const Tab(text: 'Details'),
                    Tab(text: 'Comments (${_comments.length})'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabs,
                    children: [
                      _buildDetails(editable, group),
                      _buildComments(),
                    ],
                  ),
                ),
              ] else
                Expanded(child: _buildDetails(editable, group)),
            ],
          );

    if (widget.embedded) {
      return Material(child: body);
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isEdit
              ? (_issue?.ticketCode ?? 'Ticket')
              : 'New ticket',
        ),
        leading: widget.onClose == null
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: widget.onClose,
              ),
        actions: [
          if (_isEdit && editable)
            IconButton(
              tooltip: 'Delete',
              onPressed: _saving ? null : _cancelTicket,
              icon: Icon(Icons.delete_outline, color: context.colors.statusError),
            ),
        ],
      ),
      body: body,
    );
  }

  Widget _buildDetails(bool editable, SupportModuleGroup group) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        if (_issue != null) ...[
          Text(
            '${_issue!.ticketCode} · ${_issue!.status}',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              _meta('Created', _fmt(_issue!.createdAt)),
              _meta('Last updated', _fmt(_issue!.updatedAt)),
              if (_issue!.closedByName != null &&
                  _issue!.closedByName!.isNotEmpty)
                _meta('Closed by', _issue!.closedByName!),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (!_isEdit) ...[
          DropdownButtonFormField<String>(
            value: _module,
            decoration: const InputDecoration(
              labelText: 'Module',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final g in kSupportModuleGroups)
                DropdownMenuItem(value: g.id, child: Text(g.label)),
            ],
            onChanged: editable && !_saving
                ? (v) {
                    if (v == null) return;
                    setState(() {
                      _module = v;
                      _presetId = null;
                    });
                  }
                : null,
          ),
          const SizedBox(height: AppSpacing.md),
          Text('Suggested titles', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in group.presets)
                ChoiceChip(
                  label: Text(p.title),
                  selected: _presetId == p.id,
                  onSelected: editable && !_saving
                      ? (_) => _applyPreset(p)
                      : null,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        TextField(
          controller: _title,
          enabled: editable && !_saving,
          decoration: const InputDecoration(
            labelText: 'Title',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        DropdownButtonFormField<String>(
          value: _category,
          decoration: const InputDecoration(
            labelText: 'Category',
            border: OutlineInputBorder(),
          ),
          items: const [
            DropdownMenuItem(value: 'bug', child: Text('Bug')),
            DropdownMenuItem(value: 'feedback', child: Text('Feedback')),
            DropdownMenuItem(value: 'question', child: Text('Question')),
            DropdownMenuItem(value: 'other', child: Text('Other')),
          ],
          onChanged: editable && !_saving
              ? (v) {
                  if (v != null) setState(() => _category = v);
                }
              : null,
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: _description,
          enabled: editable && !_saving,
          maxLines: 6,
          decoration: const InputDecoration(
            labelText: 'Description',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text('Screenshots', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final url in _attachmentUrls)
              Chip(
                label: Text(url.length > 40 ? '${url.substring(0, 40)}…' : url),
                onDeleted: editable && !_saving
                    ? () => setState(
                          () => _attachmentUrls =
                              _attachmentUrls.where((u) => u != url).toList(),
                        )
                    : null,
              ),
            if (editable)
              OutlinedButton.icon(
                onPressed: _saving ? null : _pickAndUpload,
                icon: const Icon(Icons.attach_file),
                label: const Text('Add screenshot'),
              ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: AppSpacing.md),
          Text(_error!, style: TextStyle(color: context.colors.statusError)),
        ],
        const SizedBox(height: AppSpacing.xl),
        if (editable)
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(_isEdit ? 'Save changes' : 'Submit ticket'),
          ),
      ],
    );
  }

  Widget _buildComments() {
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(AppSpacing.md),
            itemCount: _comments.length,
            itemBuilder: (context, i) {
              final c = _comments[i];
              return Card(
                child: ListTile(
                  title: Text(
                    c.isResolver ? '${c.authorName} (Support)' : c.authorName,
                  ),
                  subtitle: Text(c.body),
                  trailing: Text(
                    _fmt(c.createdAt),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _comment,
                  decoration: const InputDecoration(
                    hintText: 'Add a comment…',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _saving ? null : _sendComment,
                child: const Text('Send'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _meta(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelSmall),
        Text(value, style: Theme.of(context).textTheme.bodyMedium),
      ],
    );
  }

  String _fmt(DateTime dt) {
    final local = dt.toLocal();
    return '${local.day.toString().padLeft(2, '0')} '
        '${local.month.toString().padLeft(2, '0')} ${local.year}, '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }
}
