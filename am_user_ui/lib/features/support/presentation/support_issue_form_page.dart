import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:am_common/am_common.dart';
import 'package:am_design_system/am_design_system.dart';

import '../data/support_api_service.dart';
import '../data/support_models.dart';
import '../data/support_title_presets.dart';
import 'support_glass.dart';
import 'support_ui_tokens.dart';

class _Priority {
  const _Priority(this.id, this.label);

  final String id;
  final String label;
}

/// Priority choices for a new ticket. Not sent to the API yet (no field).
const _kPriorities = [
  _Priority('high', 'High'),
  _Priority('medium', 'Medium'),
  _Priority('low', 'Low'),
];

class SupportIssueFormPage extends ConsumerStatefulWidget {
  const SupportIssueFormPage({
    required this.api,
    this.issueId,
    this.onClose,
    this.onCreated,
    this.embedded = false,
    this.initialModule,
    this.initialTitle,
    this.initialPresetId,
    super.key,
  });

  final SupportApiService api;
  final String? issueId;
  final VoidCallback? onClose;

  /// Called after a new ticket is created. Falls back to [onClose], then pop.
  final VoidCallback? onCreated;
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
  String _priority = 'medium';
  String _module = 'other';
  String? _presetId;
  List<String> _attachmentUrls = [];
  SupportIssue? _issue;
  List<SupportComment> _comments = [];
  bool _loading = false;
  bool _saving = false;
  bool _uploading = false;
  String? _error;

  /// Comment-specific failures, shown in the Comments tab.
  String? _commentsLoadError;
  String? _commentError;

  bool _titleEditing = false;
  bool _descriptionEditing = false;
  String _savedTitle = '';
  String _savedDescription = '';

  bool get _isEdit => widget.issueId != null;

  bool get _descriptionDirty =>
      _description.text.trim() != _savedDescription.trim();

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _tabs.addListener(() {
      if (mounted) setState(() {});
    });
    final initialModule = widget.initialModule;
    _module = initialModule != null && supportModuleById(initialModule) != null
        ? initialModule
        : 'other';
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
    } else {
      _titleEditing = true;
      _descriptionEditing = true;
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
      if (!mounted) return;
      // Comments load separately so a failure there keeps the ticket usable.
      List<SupportComment> comments = const [];
      String? commentsError;
      try {
        comments = await widget.api.listComments(widget.issueId!);
      } catch (e) {
        commentsError = e.toString();
      }
      if (!mounted) return;
      setState(() {
        _issue = issue;
        _comments = comments;
        _commentsLoadError = commentsError;
        _title.text = issue.title;
        _description.text = issue.description;
        _savedTitle = issue.title;
        _savedDescription = issue.description;
        _category = issue.category;
        _module = issue.module;
        _presetId = issue.titlePresetId;
        _attachmentUrls = List.of(issue.attachmentUrls);
        _titleEditing = false;
        _descriptionEditing = false;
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

  Future<void> _reloadComments() async {
    final id = widget.issueId;
    if (id == null) return;
    setState(() => _commentsLoadError = null);
    try {
      final comments = await widget.api.listComments(id);
      if (!mounted) return;
      setState(() => _comments = comments);
    } catch (e) {
      if (!mounted) return;
      setState(() => _commentsLoadError = e.toString());
    }
  }

  Future<void> _pickAndUpload() async {
    if (_uploading) return;
    setState(() => _uploading = true);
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
      if (!mounted) return;
      setState(() => _attachmentUrls = [..._attachmentUrls, url]);
      if (_isEdit && (_issue?.isEditable ?? false)) {
        await _persistAttachments();
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Upload failed: $e')));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _persistAttachments() async {
    if (widget.issueId == null || _issue == null || !_issue!.isEditable) return;
    await widget.api.updateIssue(
      widget.issueId!,
      title: _title.text.trim(),
      description: _description.text.trim(),
      category: _category,
      module: _module,
      attachmentUrls: _attachmentUrls,
    );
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
        if (!mounted) return;
        setState(() {
          _savedTitle = title;
          _savedDescription = _description.text.trim();
          _titleEditing = false;
          _descriptionEditing = false;
        });
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Ticket updated')));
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
        if (!mounted) return;
        if (widget.onCreated != null) {
          widget.onCreated!();
        } else if (widget.onClose != null) {
          widget.onClose!();
        } else {
          Navigator.of(context).pop(true);
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveDescriptionOnly() async {
    if (!_isEdit || !_descriptionDirty) return;
    await _save();
  }

  Future<void> _cancelTicket() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: context.colors.cardSurface,
        title: const Text('Delete ticket?'),
        content: const Text(
          'This cancels the ticket. You can\u2019t undo this.',
        ),
        actions: [
          SupportButton(
            text: 'Keep',
            type: AppButtonType.text,
            width: 96,
            onPressed: () => Navigator.pop(ctx, false),
          ),
          SupportButton(
            text: 'Delete',
            width: 96,
            backgroundColor: context.colors.statusError,
            onPressed: () => Navigator.pop(ctx, true),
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
    setState(() {
      _saving = true;
      _commentError = null;
    });
    try {
      final c = await widget.api.addComment(widget.issueId!, body);
      if (!mounted) return;
      setState(() {
        _comments = [..._comments, c];
        // Only clear the draft that was sent, never a newer one.
        if (_comment.text.trim() == body) _comment.clear();
      });
    } catch (e) {
      if (!mounted) return;
      // The draft stays in the field so the user can retry.
      setState(() => _commentError = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openAttachment(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  /// Centered title with a close action on the right (create form).
  Widget _buildCreateHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: SizedBox(
        height: 48,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Text(
              'New ticket',
              style: TextStyle(
                color: context.colors.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
              ),
            ),
            Align(alignment: Alignment.centerRight, child: _closeButton()),
          ],
        ),
      ),
    );
  }

  Widget _closeButton() {
    return GlassSurface(
      radius: 24,
      child: IconButton(
        tooltip: 'Close',
        visualDensity: VisualDensity.compact,
        onPressed: _saving
            ? null
            : (widget.onClose ?? () => Navigator.of(context).maybePop()),
        icon: Icon(Icons.close, color: context.colors.textPrimary, size: 20),
      ),
    );
  }

  /// Icon and label for a ticket type, shown when the type can't be changed.
  Widget _categoryValue(String category) {
    return Row(
      children: [
        Icon(
          SupportUi.categoryIcon(category),
          size: 18,
          color: context.colors.textSecondary,
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            SupportUi.categoryLabel(category),
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: context.colors.textPrimary),
          ),
        ),
      ],
    );
  }

  Color _priorityColor(String id) => switch (id) {
    'high' => context.colors.statusError,
    'low' => context.colors.textSecondary,
    _ => supportAccent(context),
  };

  Color _statusColor(bool open) =>
      open ? context.colors.statusSuccess : context.colors.textSecondary;

  @override
  Widget build(BuildContext context) {
    final editable = !_isEdit || (_issue?.isEditable ?? false);
    final group = supportModuleById(_module) ?? kSupportModuleGroups.last;
    final accent = supportAccent(context);

    final Widget content;
    if (_loading) {
      content = Center(child: CircularProgressIndicator(color: accent));
    } else if (!_isEdit) {
      content = Column(
        children: [
          _buildCreateHeader(),
          Expanded(child: _constrained(_buildForm(editable, group))),
        ],
      );
    } else {
      content = Column(
        children: [
          if (_issue != null) _buildHero(editable),
          _buildTabs(),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _constrained(_buildForm(editable, group)),
                _constrained(_buildComments()),
              ],
            ),
          ),
        ],
      );
    }

    // Embedded in the hub: the hub paints the glow backdrop behind both panes.
    if (widget.embedded) {
      return Material(type: MaterialType.transparency, child: content);
    }
    return Scaffold(
      backgroundColor: context.colors.scaffoldBackground,
      body: Stack(
        children: [
          const Positioned.fill(child: SupportAurora()),
          SafeArea(child: content),
        ],
      ),
    );
  }

  /// Keeps forms readable on wide panes.
  Widget _constrained(Widget child) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: child,
      ),
    );
  }

  Widget _buildTabs() {
    final c = context.colors;
    final accent = supportAccent(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: GlassSurface(
        radius: 14,
        padding: const EdgeInsets.all(4),
        child: TabBar(
          controller: _tabs,
          dividerColor: Colors.transparent,
          indicatorSize: TabBarIndicatorSize.tab,
          indicator: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            color: accent.withValues(alpha: 0.30),
            border: Border.all(color: accent.withValues(alpha: 0.6)),
          ),
          labelColor: c.textPrimary,
          unselectedLabelColor: c.textSecondary,
          labelStyle: const TextStyle(fontWeight: FontWeight.w700),
          tabs: [
            const Tab(height: 38, text: 'Details'),
            Tab(height: 38, text: 'Comments ${_comments.length}'),
          ],
        ),
      ),
    );
  }

  Widget _buildHero(bool editable) {
    final issue = _issue!;
    final c = context.colors;
    final accent = supportAccent(context);
    final open = issue.isOpenBucket;
    final status = _statusColor(open);
    final icon = SupportUi.ticketIcon(
      category: issue.category,
      module: issue.module,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: GlassSurface(
        radius: 20,
        accent: accent,
        accentStrength: 0.10,
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            GlassSurface(
              radius: 14,
              accent: accent,
              accentStrength: 0.28,
              child: SizedBox(
                width: 52,
                height: 52,
                child: Icon(icon, color: c.textPrimary, size: 26),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    issue.title,
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${issue.ticketCode} \u00b7 ${SupportUi.categoryLabel(issue.category)}',
                    style: TextStyle(color: c.textSecondary, fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (editable)
                      IconButton(
                        tooltip: 'Delete',
                        visualDensity: VisualDensity.compact,
                        onPressed: _saving ? null : _cancelTicket,
                        icon: Icon(Icons.delete_outline, color: c.statusError),
                      ),
                    _closeButton(),
                  ],
                ),
                const SizedBox(height: 6),
                GlassSurface(
                  radius: 20,
                  accent: status,
                  accentStrength: 0.25,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: status,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        SupportUi.statusLabel(issue.status),
                        style: TextStyle(
                          color: c.textPrimary,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// The ticket form, shared by create and detail. Fields carry no captions;
  /// hints and values explain themselves.
  Widget _buildForm(bool editable, SupportModuleGroup group) {
    final c = context.colors;
    final canEdit = editable && !_saving;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.xl,
      ),
      children: [
        if (!_isEdit) ...[
          GlassDropdown<String>(
            key: ValueKey('module-$_module'),
            value: _module,
            enabled: canEdit,
            items: [
              for (final g in kSupportModuleGroups)
                DropdownMenuItem(value: g.id, child: Text(g.label)),
            ],
            onChanged: (v) {
              if (v == null) return;
              setState(() {
                _module = v;
                _presetId = null;
              });
            },
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in group.presets)
                AmToggleChip(
                  label: p.title,
                  selected: _presetId == p.id,
                  accentColor: supportAccent(context),
                  onTap: canEdit ? () => _applyPreset(p) : null,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        GlassField(
          controller: _title,
          hint: 'Title',
          bold: true,
          enabled: canEdit && (_titleEditing || !_isEdit),
          suffix: _isEdit && editable
              ? IconButton(
                  tooltip: _titleEditing ? 'Done' : 'Edit',
                  icon: Icon(
                    _titleEditing ? Icons.check : Icons.edit_outlined,
                    color: supportAccent(context),
                    size: 20,
                  ),
                  onPressed: () =>
                      setState(() => _titleEditing = !_titleEditing),
                )
              : null,
        ),
        const SizedBox(height: AppSpacing.sm + 4),
        // Type, and for new tickets Priority, on one row. Status is no longer
        // shown here; existing tickets show it in the header.
        Row(
          children: [
            Expanded(
              flex: 3,
              child: canEdit
                  ? GlassDropdown<String>(
                      key: ValueKey('type-$_category'),
                      value: _category,
                      items: [
                        for (final t in const [
                          'bug',
                          'feedback',
                          'question',
                          'other',
                        ])
                          DropdownMenuItem(
                            value: t,
                            child: Row(
                              children: [
                                Icon(SupportUi.categoryIcon(t), size: 18),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    SupportUi.categoryLabel(t),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _category = v);
                      },
                    )
                  : GlassValue(child: _categoryValue(_category)),
            ),
            if (!_isEdit) ...[
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                flex: 2,
                child: GlassDropdown<String>(
                  key: ValueKey('priority-$_priority'),
                  value: _priority,
                  enabled: canEdit,
                  items: [
                    for (final p in _kPriorities)
                      DropdownMenuItem(
                        value: p.id,
                        child: Row(
                          children: [
                            Icon(
                              Icons.flag_rounded,
                              size: 18,
                              color: _priorityColor(p.id),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                p.label,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _priority = v);
                  },
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpacing.sm + 4),
        if (_isEdit && editable) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              SupportButton(
                text: _descriptionEditing ? 'Cancel' : 'Edit',
                type: AppButtonType.text,
                height: 36,
                onPressed: _saving
                    ? null
                    : () => setState(
                        () => _descriptionEditing = !_descriptionEditing,
                      ),
              ),
              const SizedBox(width: AppSpacing.sm),
              SupportButton(
                text: 'Save',
                height: 36,
                onPressed: _saving || !_descriptionEditing || !_descriptionDirty
                    ? null
                    : _saveDescriptionOnly,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        GlassField(
          controller: _description,
          hint: 'Describe the issue\u2026',
          maxLines: 7,
          enabled: canEdit && (_descriptionEditing || !_isEdit),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: AppSpacing.md),
        ..._attachmentUrls.map((url) => _attachmentCard(url, editable)),
        if (editable) ...[
          if (_attachmentUrls.isNotEmpty) const SizedBox(height: 4),
          SupportButton(
            text: _attachmentUrls.isEmpty
                ? 'Add attachment'
                : 'Add another (${_attachmentUrls.length})',
            type: AppButtonType.secondary,
            icon: Icons.attach_file,
            onPressed: (_saving || _uploading) ? null : _pickAndUpload,
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: AppSpacing.md),
          Text(_error!, style: TextStyle(color: c.statusError)),
        ],
        if (!_isEdit && editable) ...[
          const SizedBox(height: AppSpacing.lg),
          SupportButton(
            text: 'Submit ticket',
            isLoading: _saving,
            width: double.infinity,
            // Wait for an in-flight upload so its URL is part of the request.
            onPressed: (_saving || _uploading) ? null : _save,
          ),
        ],
        if (_isEdit &&
            editable &&
            (_titleEditing || _title.text != _savedTitle)) ...[
          const SizedBox(height: AppSpacing.md),
          SupportButton(
            text: 'Save changes',
            width: double.infinity,
            onPressed: (_saving || _uploading) ? null : _save,
          ),
        ],
        if (_issue != null) ...[
          const SizedBox(height: AppSpacing.lg),
          GlassSurface(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _meta('Created', SupportUi.formatDateTime(_issue!.createdAt)),
                _meta(
                  'Last updated',
                  SupportUi.formatDateTime(_issue!.updatedAt),
                ),
                _meta('Created by', _createdByLabel(_issue!)),
                if (_issue!.closedByName != null &&
                    _issue!.closedByName!.isNotEmpty)
                  _meta('Closed by', _issue!.closedByName!),
              ],
            ),
          ),
        ],
      ],
    );
  }

  String _createdByLabel(SupportIssue issue) {
    final email = issue.email.trim();
    if (email.isEmpty) return 'You';
    // Tickets are user-owned; list/detail is the owner's view.
    return 'You';
  }

  Widget _attachmentCard(String url, bool editable) {
    final c = context.colors;
    final name = SupportUi.attachmentFilename(url);
    final image = SupportUi.looksLikeImage(url);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassSurface(
        radius: 14,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            Icon(
              image ? Icons.image_outlined : Icons.insert_drive_file_outlined,
              color: supportAccent(context),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.textPrimary),
              ),
            ),
            IconButton(
              tooltip: 'Open',
              onPressed: () => _openAttachment(url),
              icon: Icon(Icons.download_outlined, color: c.textSecondary),
            ),
            if (editable)
              IconButton(
                tooltip: 'Remove',
                onPressed: _saving
                    ? null
                    : () async {
                        setState(
                          () => _attachmentUrls = _attachmentUrls
                              .where((u) => u != url)
                              .toList(),
                        );
                        if (_isEdit) {
                          try {
                            await _persistAttachments();
                          } catch (e) {
                            if (!mounted) return;
                            setState(() => _error = e.toString());
                          }
                        }
                      },
                icon: Icon(Icons.delete_outline, color: c.statusError),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildComments() {
    final c = context.colors;
    final accent = supportAccent(context);
    return Column(
      children: [
        if (_commentsLoadError != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              0,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Couldn\u2019t load comments. $_commentsLoadError',
                    style: TextStyle(color: c.statusError, fontSize: 12),
                  ),
                ),
                SupportButton(
                  text: 'Retry',
                  type: AppButtonType.text,
                  height: 36,
                  onPressed: _reloadComments,
                ),
              ],
            ),
          ),
        Expanded(
          child: _comments.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.chat_bubble_outline,
                        size: 36,
                        color: accent.withValues(alpha: 0.5),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'No comments yet',
                        style: TextStyle(color: c.textTertiary),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.sm,
                    AppSpacing.md,
                    AppSpacing.sm,
                  ),
                  itemCount: _comments.length,
                  itemBuilder: (context, i) {
                    final cm = _comments[i];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: GlassSurface(
                        radius: 16,
                        accent: cm.isResolver ? accent : null,
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    cm.isResolver
                                        ? '${cm.authorName} (Support)'
                                        : cm.authorName,
                                    style: TextStyle(
                                      color: c.textPrimary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Text(
                                  SupportUi.formatDateTime(cm.createdAt),
                                  style: TextStyle(
                                    color: c.textTertiary,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              cm.body,
                              style: TextStyle(color: c.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        if (_commentError != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              0,
              AppSpacing.md,
              0,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _commentError!,
                style: TextStyle(color: c.statusError, fontSize: 12),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Expanded(
                child: GlassField(
                  controller: _comment,
                  hint: 'Add a comment\u2026',
                  enabled: !_saving,
                ),
              ),
              const SizedBox(width: 8),
              SupportButton(
                text: 'Send',
                width: 96,
                onPressed: _saving ? null : _sendComment,
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// One cell of the meta row. Cells share the row width equally.
  Widget _meta(String label, String value) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(color: context.colors.textTertiary, fontSize: 11),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(color: context.colors.textSecondary, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
