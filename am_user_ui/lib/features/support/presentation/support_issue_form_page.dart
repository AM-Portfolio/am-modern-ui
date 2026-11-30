import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:am_common/am_common.dart';
import 'package:am_design_system/am_design_system.dart';

import '../data/support_api_service.dart';
import '../data/support_models.dart';

class SupportIssueFormPage extends ConsumerStatefulWidget {
  const SupportIssueFormPage({
    required this.api,
    this.issueId,
    this.onClose,
    super.key,
  });

  final SupportApiService api;
  final String? issueId;
  final VoidCallback? onClose;

  @override
  ConsumerState<SupportIssueFormPage> createState() =>
      _SupportIssueFormPageState();
}

class _SupportIssueFormPageState extends ConsumerState<SupportIssueFormPage> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  String _category = 'bug';
  List<String> _attachmentUrls = [];
  SupportIssue? _issue;
  bool _loading = false;
  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.issueId != null;

  @override
  void initState() {
    super.initState();
    if (_isEdit) {
      _load();
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final issue = await widget.api.getIssue(widget.issueId!);
      if (!mounted) return;
      setState(() {
        _issue = issue;
        _title.text = issue.title;
        _description.text = issue.description;
        _category = issue.category;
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
      if (url.isEmpty) {
        throw Exception('Upload returned empty URL');
      }
      setState(() => _attachmentUrls = [..._attachmentUrls, url]);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Upload failed: $e')),
      );
    }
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
          attachmentUrls: _attachmentUrls,
        );
      } else {
        await widget.api.createIssue(
          title: title,
          description: _description.text.trim(),
          category: _category,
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
        content: const Text(
          'This cancels the ticket. You can’t undo this.',
        ),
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

  @override
  Widget build(BuildContext context) {
    final editable = !_isEdit || (_issue?.isEditable ?? false);
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Ticket' : 'New ticket'),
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
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [
                if (_issue != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: Text(
                      'Status: ${_issue!.status}',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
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
                  initialValue: _category,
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
                        label: Text(
                          url.length > 40 ? '${url.substring(0, 40)}…' : url,
                        ),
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
            ),
    );
  }
}
