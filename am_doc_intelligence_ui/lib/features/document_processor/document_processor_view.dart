import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_dropzone/flutter_dropzone.dart';
import 'package:intl/intl.dart';
import 'package:am_design_system/am_design_system.dart';
import 'package:am_library/am_library.dart';
import 'package:am_doc_intelligence_ui/features/document_processor/document_processor_layout.dart';
import 'package:am_doc_intelligence_ui/features/document_processor/pending_batch_intake.dart';
import 'package:am_doc_intelligence_ui/features/document_processor/pending_sync_file.dart';
import 'package:am_doc_intelligence_ui/features/broker_logo.dart';
import 'package:am_common/am_common.dart';
import 'package:am_doc_intelligence_ui/features/import_holdings_shared_controls.dart';
import 'package:am_doc_intelligence_ui/features/import_portfolio_sync.dart';
import 'package:am_doc_intelligence_ui/features/import_process_banner.dart';
import 'package:am_doc_intelligence_ui/features/recent_imports_store.dart';
import 'package:am_doc_intelligence_ui/models/batch_sync_models.dart';
import 'package:am_doc_intelligence_ui/models/sync_unavailable_exception.dart';
import 'package:am_doc_intelligence_ui/services/api_service.dart';
import 'package:am_doc_intelligence_ui/utils/file_downloader.dart';
import 'package:url_launcher/url_launcher.dart';

class DocumentProcessorView extends StatefulWidget {
  const DocumentProcessorView({
    super.key,
    this.embeddedInImportShell = false,
    this.onImportCompleted,
    this.useSharedImportControls = false,
    this.sharedBrokerDocCode,
    this.sharedSourceDocCodes,
    this.sharedDocumentType,
    this.portfolioNameController,
    this.passwordController,
    this.npsPasswordController,
    this.onOpenPortfolio,
    this.onOpenTrade,
  });

  /// When true, uses Import holdings rail styling (capabilities/privacy/recent).
  final bool embeddedInImportShell;

  /// Pushes one Recent Imports entry after a batch finishes.
  final ValueChanged<RecentImportEntry>? onImportCompleted;

  /// Parent owns broker / doc type / name / password.
  final bool useSharedImportControls;
  final String? sharedBrokerDocCode;

  /// Multi-select doc codes (e.g. GROWW, CDSL, NPS). First used as default broker hint.
  final List<String>? sharedSourceDocCodes;
  final String? sharedDocumentType;
  final TextEditingController? portfolioNameController;
  final TextEditingController? passwordController;
  final TextEditingController? npsPasswordController;
  final void Function(String portfolioId, String portfolioName)?
  onOpenPortfolio;
  final void Function(String portfolioId, String portfolioName)? onOpenTrade;

  @override
  State<DocumentProcessorView> createState() => _DocumentProcessorViewState();
}

class _DocumentProcessorViewState extends State<DocumentProcessorView> {
  static const int _maxFiles = PendingBatchIntake.maxFiles;

  List<String> _docTypes = [];
  String? _selectedDocType;
  String? _selectedBrokerType;
  bool _loadingTypes = true;
  String _status = '';
  Map<String, dynamic>? _lastResult;
  bool _processing = false;
  DateTime? _busyStartedAt;
  bool _dragHover = false;
  bool _intakeBusy = false;
  DropzoneViewController? _dropzoneController;

  /// Serializes drop / pick intake so concurrent drops cannot overrun max files.
  Future<void> _intakeChain = Future<void>.value();

  bool? _isServiceConnected;
  bool _checkingHealth = true;
  bool _showRawJson = false;
  bool _samePortfolioForAll = true;

  /// Mobile-only: Parser Configuration starts expanded (design image 3).
  bool _parserConfigExpanded = true;

  final List<PendingSyncFile> _pendingFiles = [];
  BatchSyncStatus? _batchStatus;
  Timer? _pollTimer;
  final TextEditingController _sharedPortfolioController =
      TextEditingController();
  final ScrollController _pageScroll = ScrollController();
  Widget? _bannerActions;
  ImportProcessPhase? _phaseOverride;

  final currencyFormatter = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );

  TextEditingController get _effectivePortfolioController =>
      widget.portfolioNameController ?? _sharedPortfolioController;

  @override
  void initState() {
    super.initState();
    _applySharedSelections();
    _checkHealthAndLoad();
  }

  @override
  void didUpdateWidget(covariant DocumentProcessorView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sharedBrokerDocCode != widget.sharedBrokerDocCode ||
        oldWidget.sharedSourceDocCodes != widget.sharedSourceDocCodes ||
        oldWidget.sharedDocumentType != widget.sharedDocumentType) {
      _applySharedSelections();
    }
  }

  void _applySharedSelections() {
    if (!widget.useSharedImportControls) return;
    final multi = widget.sharedSourceDocCodes;
    if (multi != null && multi.isNotEmpty) {
      _selectedBrokerType = multi.first;
    } else {
      _selectedBrokerType = widget.sharedBrokerDocCode;
    }
    _selectedDocType = widget.sharedDocumentType;
    final autoDoc = defaultDocTypeForBrokerCode(_selectedBrokerType);
    if (autoDoc != null &&
        (_selectedDocType == null ||
            _selectedDocType!.isEmpty ||
            _selectedDocType == kImportDocTypeAuto)) {
      _selectedDocType = autoDoc;
    }
    // Keep per-file cards in sync with the shared source (CDSL/NPS auto-select).
    for (final file in _pendingFiles) {
      if (_selectedBrokerType != null && _selectedBrokerType!.isNotEmpty) {
        file.brokerType = _selectedBrokerType;
      }
      if (_selectedDocType != null && _selectedDocType!.isNotEmpty) {
        file.documentType = _selectedDocType;
      }
    }
  }

  String _passwordForBroker(String? brokerCode) {
    if (brokerCode == 'NPS') {
      final nps = widget.npsPasswordController?.text.trim() ?? '';
      if (nps.isNotEmpty) return nps;
    }
    return widget.passwordController?.text.trim() ?? '';
  }

  bool _isExtractorBroker(String? brokerCode) {
    final b = (brokerCode ?? '').toUpperCase();
    return b == 'CDSL' || b == 'NPS';
  }

  String? _extractorBrokerId(String? brokerCode) {
    final key = normalizeBrokerKey(brokerCode);
    return brokerKeyToEmailId(key);
  }

  Future<void> _probeExtractorPasswords(List<PendingSyncFile> files) async {
    for (final file in files) {
      if (!_isExtractorBroker(file.brokerType)) {
        file.needsPassword = false;
        continue;
      }
      final brokerId = _extractorBrokerId(file.brokerType);
      if (brokerId == null) continue;
      if (!file.filename.toLowerCase().endsWith('.pdf')) {
        file.needsPassword = false;
        continue;
      }
      try {
        file.needsPassword = await apiProvider.probePdfEncrypted(
          broker: brokerId,
          fileBytes: file.bytes,
          filename: file.filename,
        );
      } catch (e) {
        debugPrint('[DocProcessor] probe failed for ${file.filename}: $e');
        // Fail open: require password for CDSL/NPS PDFs if probe fails.
        file.needsPassword = true;
      }
    }
  }

  bool _validateExtractorPasswords() {
    var ok = true;
    for (final file in _pendingFiles) {
      if (!_isExtractorBroker(file.brokerType)) {
        file.passwordError = null;
        continue;
      }
      final unlock = file.passwordController.text.trim();
      if (file.needsPassword && unlock.isEmpty) {
        file.passwordError = file.brokerType?.toUpperCase() == 'NPS'
            ? 'NPS statement password is required'
            : 'PAN is required to unlock this CAS PDF';
        ok = false;
      } else {
        file.passwordError = null;
      }
    }
    return ok;
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _pageScroll.dispose();
    if (widget.portfolioNameController == null) {
      _sharedPortfolioController.dispose();
    }
    for (final file in _pendingFiles) {
      file.dispose();
    }
    super.dispose();
  }

  void _applyBatchStatus(BatchSyncStatus status, {String? statusMessage}) {
    _batchStatus = status;
    _parserConfigExpanded = false;
    if (statusMessage != null) _status = statusMessage;
  }

  void _beginBusy(String message) {
    _processing = true;
    _busyStartedAt = DateTime.now();
    _status = message;
    showImportSnackBar(
      context,
      message: message,
      phase: ImportProcessPhase.busy,
    );
  }

  void _endBusy({required String message, required ImportProcessPhase phase}) {
    _processing = false;
    _busyStartedAt = null;
    _status = message;
    showImportSnackBar(context, message: message, phase: phase);
  }

  Future<void> _notifyRecentImportsFromBatch(BatchSyncStatus status) async {
    final files = status.files
        .map((f) => f.fileName)
        .where((n) => n.isNotEmpty)
        .toList();
    final overall = status.overallStatus.toUpperCase();
    String entryStatus;
    if (status.failed > 0 && status.completed > 0) {
      entryStatus = 'partial';
    } else if (status.failed > 0 && status.completed == 0) {
      entryStatus = 'failed';
    } else if (overall.contains('FAIL')) {
      entryStatus = 'failed';
    } else {
      entryStatus = 'success';
    }
    final title = files.length == 1
        ? files.first
        : 'Upload · ${status.completed}/${status.total} files';
    final entry = RecentImportEntry(
      id: 'up-${status.batchId}',
      source: 'upload',
      title: title,
      status: entryStatus,
      at: DateTime.now().toUtc(),
      files: files.isEmpty ? ['Batch ${status.batchId}'] : files,
      detail:
          '${status.completed} of ${status.total} completed'
          '${status.failed > 0 ? ', ${status.failed} failed' : ''}',
    );
    widget.onImportCompleted?.call(entry);
    if (entryStatus == 'failed') return;
    await _waitForPortfolioSyncAfterParse(
      holdingsHint: '${status.completed} file(s)',
    );
  }

  Widget? _deepLinkActions({String? id, String? name}) {
    final portfolioId = id ?? '';
    final portfolioName = name ?? 'Portfolio';
    if (widget.onOpenPortfolio == null && widget.onOpenTrade == null) {
      return null;
    }
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        if (widget.onOpenPortfolio != null)
          ActionChip(
            label: const Text('Open Portfolio'),
            onPressed: () =>
                widget.onOpenPortfolio!(portfolioId, portfolioName),
          ),
        if (widget.onOpenTrade != null)
          ActionChip(
            label: const Text('Open Trade'),
            onPressed: () => widget.onOpenTrade!(portfolioId, portfolioName),
          ),
      ],
    );
  }

  Future<void> _waitForPortfolioSyncAfterParse({
    required String holdingsHint,
  }) async {
    final brokerCode = _selectedBrokerType ?? widget.sharedBrokerDocCode;
    final brokerKey = normalizeBrokerKey(brokerCode);
    final targetName = _effectivePortfolioController.text.trim();

    if (!mounted) return;
    setState(() {
      _processing = true;
      _busyStartedAt = DateTime.now();
      _phaseOverride = ImportProcessPhase.syncing;
      _bannerActions = null;
      _status = 'Parsed $holdingsHint — syncing to portfolio (up to ~60s)…';
    });

    final sync = await waitForImportedPortfolio(
      brokerKey: brokerKey ?? brokerCode ?? '',
      targetPortfolioName: targetName.isEmpty ? null : targetName,
    );
    if (!mounted) return;

    if (sync != null) {
      PortfolioDataRefresh.instance.notifyImported(
        portfolioId: sync.portfolioId,
      );
      setState(() {
        _processing = false;
        _phaseOverride = ImportProcessPhase.success;
        _bannerActions = _deepLinkActions(
          id: sync.portfolioId,
          name: sync.portfolioName,
        );
        _status = 'Import synced · ${sync.portfolioName}';
        _busyStartedAt = null;
      });
      showImportSnackBar(
        context,
        message: _status,
        phase: ImportProcessPhase.success,
      );
    } else {
      PortfolioDataRefresh.instance.notifyImported();
      setState(() {
        _processing = false;
        _phaseOverride = ImportProcessPhase.success;
        _bannerActions = _deepLinkActions(
          name: targetName.isEmpty ? null : targetName,
        );
        _status = 'Import saved; portfolio may still update';
        _busyStartedAt = null;
      });
      showImportSnackBar(
        context,
        message: _status,
        phase: ImportProcessPhase.success,
      );
    }
  }

  ImportProcessPhase get _bannerPhase {
    if (_phaseOverride != null) return _phaseOverride!;
    if (_processing) return ImportProcessPhase.busy;
    final lower = _status.toLowerCase();
    if (lower.contains('error') ||
        lower.contains('failed') ||
        lower.contains('not available')) {
      return ImportProcessPhase.error;
    }
    if (lower.contains('completed') ||
        lower.contains('success') ||
        lower.contains('synced') ||
        lower.contains('review needed') ||
        lower.contains('import saved')) {
      return ImportProcessPhase.success;
    }
    return ImportProcessPhase.idle;
  }

  void _clearPendingFiles() {
    for (final file in _pendingFiles) {
      file.dispose();
    }
    _pendingFiles.clear();
  }

  void _scrollResultsToTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_pageScroll.hasClients) return;
      _pageScroll.animateTo(
        0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Future<void> _checkHealthAndLoad() async {
    setState(() => _checkingHealth = true);
    final isConnected = await apiProvider.checkDocProcessorHealth();

    setState(() {
      _isServiceConnected = isConnected;
      _checkingHealth = false;
    });

    if (isConnected) {
      _loadDocTypes();
    } else {
      setState(() {
        _status = 'Service disconnected. Cannot load types.';
        _loadingTypes = false;
      });
    }
  }

  String _getDocTypeDisplayName(String type) {
    switch (type) {
      case 'COMBINE_PORTFOLIO':
        return 'Combined Portfolio';
      case 'MUTUAL_FUND':
        return 'Mutual Funds';
      case 'NPS_STATEMENT':
        return 'NPS Statement';
      case 'COMPANY_FINANCIAL_REPORT':
        return 'Financial Report';
      case 'STOCK_PORTFOLIO':
        return 'Stock Portfolio';
      case 'TRADE_FNO':
        return 'F&O Tradebook';
      case 'TRADE_EQ':
        return _selectedBrokerType == 'ANGEL_ONE'
            ? 'Trading History'
            : 'Stock Trading History';
      case 'TRADE_MF':
        return 'Mutual Fund Transaction History';
      case 'NSE_INDICES':
        return 'NSE Indices';
      default:
        return type
            .split('_')
            .map((word) {
          if (word.isEmpty) return '';
          return word[0].toUpperCase() + word.substring(1).toLowerCase();
            })
            .join(' ');
    }
  }

  List<String> _getFilteredDocTypes() {
    if (_selectedBrokerType == null) {
      return _docTypes;
    }
    switch (_selectedBrokerType) {
      case 'ZERODHA':
        return _docTypes
            .where(
              (t) =>
                  t == 'STOCK_PORTFOLIO' || t == 'TRADE_EQ' || t == 'TRADE_FNO',
            )
            .toList();
      case 'GROWW':
        return _docTypes
            .where(
              (t) =>
                t == 'STOCK_PORTFOLIO' ||
                t == 'MUTUAL_FUND' ||
                  t == 'TRADE_EQ',
            )
            .toList();
      case 'DHAN':
        return ['PORTFOLIO_EQUITY', 'PORTFOLIO_ETF'];

      case 'ANGEL_ONE':
        return _docTypes
            .where((t) => t == 'STOCK_PORTFOLIO' || t == 'TRADE_EQ')
            .toList();
      case 'MSTOCK':
        return _docTypes
            .where((t) => t == 'STOCK_PORTFOLIO' || t == 'TRADE_EQ')
            .toList();
      case 'CDSL':
        final cas = _docTypes
            .where((t) => t == 'MUTUAL_FUND' || t == 'STOCK_PORTFOLIO')
            .toList();
        return cas.isNotEmpty ? cas : const ['MUTUAL_FUND', 'STOCK_PORTFOLIO'];
      case 'NPS':
        final nps = _docTypes.where((t) => t == 'NPS_STATEMENT').toList();
        return nps.isNotEmpty ? nps : const ['NPS_STATEMENT'];
      default:
        return _docTypes;
    }
  }

  Future<void> _loadDocTypes() async {
    try {
      final types = await apiProvider.getSupportedDocumentTypes();
      setState(() {
        _docTypes = types;
        _loadingTypes = false;
      });
    } catch (e) {
      setState(() {
        _status = 'Error loading types: $e';
        _loadingTypes = false;
      });
    }
  }

  void _downloadSample() {
    FileDownloader.downloadCSV(
      FileDownloader.getDummyPortfolioCSV(),
      'sample_portfolio.csv',
    );
    setState(() => _status = 'Sample file downloaded!');
  }

  Future<void> _pickAndUpload() async {
    if (_processing || _intakeBusy) return;

    // Prefer the dropzone native picker on web so click + browse share one path.
    if (kIsWeb && _dropzoneController != null) {
      try {
        final picked = await _dropzoneController!.pickFiles(
          multiple: true,
          mime: PendingBatchIntake.acceptedMimeTypes,
        );
        if (picked.isEmpty) return;
        await _enqueueDropzoneFiles(picked);
        return;
      } catch (e) {
        // Fall through to FilePicker if the HTML dialog fails.
        debugPrint('[DocProcessor] dropzone pickFiles failed: $e');
      }
    }

    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: PendingBatchIntake.allowedExtensions.toList(),
      withData: true,
      allowMultiple: true,
    );
    if (result == null) return;

    final staged = <StagedFileBytes>[];
    for (final file in result.files) {
      if (file.bytes == null) {
        setState(() => _status = 'Could not read file bytes for ${file.name}');
        continue;
      }
      staged.add(StagedFileBytes(bytes: file.bytes!, filename: file.name));
    }
    if (staged.isEmpty) return;
    await _stageIncoming(staged);
  }

  Future<void> _stageIncoming(List<StagedFileBytes> incoming) {
    final next = _intakeChain.then((_) async {
      if (!mounted || _processing || incoming.isEmpty) return;
      _applySharedSelections();
      setState(() => _intakeBusy = true);
      try {
        final result = PendingBatchIntake.addAll(
          pending: _pendingFiles,
          incoming: incoming,
          defaultBroker: _selectedBrokerType,
          defaultDocType: _selectedDocType,
        );
        await _probeExtractorPasswords(_pendingFiles);
        if (!mounted) return;
        setState(() {
          _dragHover = false;
          _status = result.statusMessage(pendingCount: _pendingFiles.length);
        });
      } finally {
        if (mounted) setState(() => _intakeBusy = false);
      }
    });
    _intakeChain = next.catchError((_) {});
    return next;
  }

  void _onPendingBrokerChanged(PendingSyncFile file, String? broker) {
    setState(() {
      file.brokerType = broker;
      if (broker == null || broker.isEmpty) return;
      final replaced = PendingBatchIntake.evictBroker(
        _pendingFiles,
        broker,
        except: file,
      );
      if (replaced != null) {
        _status =
            'Replaced earlier $broker file with ${file.filename} (latest wins)';
      }
    });
    if (_isExtractorBroker(broker)) {
      _probeExtractorPasswords([file]).then((_) {
        if (mounted) setState(() {});
      });
    } else {
      file.needsPassword = false;
      file.passwordError = null;
    }
  }

  void _removePendingFile(int index) {
    setState(() {
      _pendingFiles.removeAt(index).dispose();
      _status = _pendingFiles.isEmpty
          ? ''
          : '${_pendingFiles.length} file${_pendingFiles.length == 1 ? '' : 's'} ready to sync';
    });
  }

  Future<void> _submitBatch() async {
    if (_pendingFiles.isEmpty || _processing) return;

    _applySharedSelections();

    if (widget.useSharedImportControls) {
      final broker = _selectedBrokerType;
      // null / empty doc type = Auto (backend detect / leave unset).
      var docType =
          (_selectedDocType == null ||
              _selectedDocType!.isEmpty ||
              _selectedDocType == kImportDocTypeAuto ||
              kUnsupportedImportDocTypes.contains(_selectedDocType))
          ? null
          : _selectedDocType;
      // CDSL/NPS always have a canonical type — never block the upload gate.
      docType ??= defaultDocTypeForBrokerCode(broker);
      if (docType != null) {
        _selectedDocType = docType;
      }
      var name = _effectivePortfolioController.text.trim();
      if (broker == null || broker.isEmpty) {
        setState(() {
          _phaseOverride = ImportProcessPhase.error;
          _status = 'Select a broker before uploading';
        });
        showImportSnackBar(
          context,
          message: _status,
          phase: ImportProcessPhase.error,
        );
        return;
      }
      if (!_isExtractorBroker(broker) && (docType == null || docType.isEmpty)) {
        setState(() {
          _phaseOverride = ImportProcessPhase.error;
          _status = 'Select a document type before uploading';
        });
        showImportSnackBar(
          context,
          message: _status,
          phase: ImportProcessPhase.error,
        );
        return;
      }
      if (name.isEmpty) {
        name = brokerDisplayName(broker);
        _effectivePortfolioController.text = name;
      }
      for (final file in _pendingFiles) {
        file.brokerType = broker;
        file.documentType = docType;
        file.portfolioController.text = name;
        final unlock = _passwordForBroker(broker);
        if (unlock.isNotEmpty && file.passwordController.text.trim().isEmpty) {
          file.passwordController.text = unlock;
        }
      }
      _samePortfolioForAll = true;
    }

    if (_pendingFiles.any((file) => file.brokerType?.toLowerCase() == 'cdsl')) {
      PortfolioDataRefresh.instance.beginImport(
        message: 'Preparing your statement…',
      );
    }
    // Ensure CDSL/NPS encryption probe is current before password gate.
    await _probeExtractorPasswords(_pendingFiles);
    if (!_validateExtractorPasswords()) {
      PortfolioDataRefresh.instance.failImport(
        message: 'Enter the statement password to continue.',
      );
      if (!mounted) return;
      setState(() {
        _phaseOverride = ImportProcessPhase.error;
        _status = 'Enter the unlock password for encrypted CDSL/NPS PDFs';
      });
      showImportSnackBar(
        context,
        message: _status,
        phase: ImportProcessPhase.error,
      );
      return;
    }

    setState(() {
      _lastResult = null;
      _batchStatus = null;
      _bannerActions = null;
      _phaseOverride = null;
      _beginBusy(
        'Submitting ${_pendingFiles.length} file${_pendingFiles.length == 1 ? '' : 's'}…',
      );
    });

    final sharedName = _effectivePortfolioController.text.trim();
    ProductTelemetry.instance.featureAction(
      'doc_upload',
      tag: 'docs',
      metadata: {
        'file_count': _pendingFiles.length,
        'multi_portfolio': !_samePortfolioForAll,
      },
    );

    final extractorFiles = _pendingFiles
        .where((f) => _isExtractorBroker(f.brokerType))
        .toList();
    final docProcFiles = _pendingFiles
        .where((f) => !_isExtractorBroker(f.brokerType))
        .toList();

    try {
      if (extractorFiles.isNotEmpty) {
        await _submitExtractorUploads(extractorFiles);
      }
      if (docProcFiles.isEmpty) {
        return;
      }
      final submitted = await apiProvider.submitBatchSync(
        fileBytes: docProcFiles.map((f) => f.bytes).toList(),
        filenames: docProcFiles.map((f) => f.filename).toList(),
        brokerTypes: docProcFiles
            .map((f) => apiProvider.mapBrokerForApi(f.brokerType))
            .toList(),
        documentTypes: docProcFiles
            .map((f) => apiProvider.mapDocumentTypeForApi(f.documentType))
            .toList(),
        passwords: docProcFiles
            .map(
              (f) => f.passwordController.text.trim().isEmpty
                ? null
                  : f.passwordController.text.trim(),
            )
            .toList(),
        portfolioIds: _samePortfolioForAll
            ? List<String?>.filled(
                docProcFiles.length,
                sharedName.isEmpty ? null : sharedName,
              )
            : docProcFiles
                  .map(
                    (f) => f.portfolioController.text.trim().isEmpty
                    ? null
                        : f.portfolioController.text.trim(),
                  )
                .toList(),
        portfolioId: _samePortfolioForAll && sharedName.isNotEmpty
            ? sharedName
            : null,
      );
      if (!mounted) return;
      setState(() {
        _applyBatchStatus(
          submitted,
          statusMessage:
              'Sync started (${submitted.total} file${submitted.total == 1 ? '' : 's'}). Detecting brokers...',
        );
      });
      _scrollResultsToTop();
      _startPolling(submitted.batchId);
    } on ExtractUploadException catch (e) {
      ProductTelemetry.instance.clientError(errorType: 'doc_process');
      if (!mounted) return;
      setState(() {
        _endBusy(message: e.message, phase: ImportProcessPhase.error);
      });
    } on SyncUnavailableException catch (e) {
      await _handleSyncUnavailable(e);
    } catch (e) {
      if (SyncUnavailableException.looksLikeNetworkOrMissingRoute(e)) {
        await _handleSyncUnavailable(
          SyncUnavailableException(message: e.toString(), cause: e),
        );
        return;
      }
      if (_pendingFiles.any((file) => file.brokerType?.toLowerCase() == 'cdsl')) {
        PortfolioDataRefresh.instance.failImport(
          message: 'Upload failed: ${shortImportError(e)}',
        );
      }
      ProductTelemetry.instance.clientError(errorType: 'doc_process');
      if (!mounted) return;
      setState(() {
        _endBusy(
          message: 'Upload failed: ${shortImportError(e)}',
          phase: ImportProcessPhase.error,
        );
      });
    }
  }

  Future<void> _submitExtractorUploads(List<PendingSyncFile> files) async {
    var okCount = 0;
    String? lastError;
    for (final file in files) {
      final brokerId = _extractorBrokerId(file.brokerType);
      if (brokerId == null) continue;
      final tracksImport = brokerId == 'cdsl';
      try {
        if (tracksImport) {
          PortfolioDataRefresh.instance.updateImport(
            stage: 'PARSING',
            message: 'Reading ${file.filename}…',
          );
          if (mounted) {
            setState(() {
              _phaseOverride = ImportProcessPhase.busy;
              _status = 'Reading ${file.filename}…';
            });
          }
        }
        final response = await apiProvider.extractFromUpload(
          broker: brokerId,
          fileBytes: file.bytes,
          filename: file.filename,
          password: file.passwordController.text.trim().isEmpty
              ? null
              : file.passwordController.text.trim(),
        );
        final importId = (response['import_id'] ?? response['importId'])
            ?.toString();
        if (tracksImport && (importId == null || importId.isEmpty)) {
          throw ExtractUploadException(
            message: 'The statement was parsed, but progress tracking is unavailable. Please refresh shortly.',
          );
        }
        if (tracksImport && importId != null && importId.isNotEmpty) {
          final ready = await _waitForPortfolioImport(importId);
          if (!ready) {
            PortfolioDataRefresh.instance.updateImport(
              stage: 'SAVING_PORTFOLIOS',
              message: 'Still saving your portfolios. You can keep using the app while this finishes.',
              importId: importId,
            );
          }
        }
        file.passwordError = null;
        okCount++;
      } on ExtractUploadException catch (e) {
        if (tracksImport) PortfolioDataRefresh.instance.failImport(message: e.message);
        file.passwordError = e.isPasswordRequired || e.isPasswordInvalid
            ? e.message
            : null;
        lastError = shortImportError(e);
        if (!mounted) return;
        setState(() {});
        if (e.isPasswordRequired || e.isPasswordInvalid) {
          throw e;
        }
        if (okCount == 0) {
          throw e;
        }
      }
    }
    if (!mounted) return;
    if (okCount > 0 && lastError == null) {
      for (final f in List<PendingSyncFile>.from(files)) {
        _pendingFiles.remove(f);
        f.dispose();
      }
      final names = files.map((f) => f.filename).toList();
      final stillProcessing = PortfolioDataRefresh.instance.importActive;
      setState(() {
        _endBusy(
          message: stillProcessing
              ? 'Statement accepted. Your portfolios are still saving; progress is shown on the dashboard.'
              : 'Imported $okCount CDSL/NPS file${okCount == 1 ? '' : 's'}. Your portfolios are ready.',
          phase: stillProcessing
              ? ImportProcessPhase.syncing
              : ImportProcessPhase.success,
        );
      });
      widget.onImportCompleted?.call(
        RecentImportEntry(
        id: 'up-extractor-${DateTime.now().millisecondsSinceEpoch}',
        source: 'upload',
        title: names.length == 1 ? names.first : 'CDSL/NPS · $okCount files',
          status: stillProcessing ? 'processing' : 'success',
        at: DateTime.now().toUtc(),
        files: names,
          detail: stillProcessing ? 'Saving portfolios' : 'Portfolios ready',
        ),
      );
      _scrollResultsToTop();
    } else if (lastError != null && okCount == 0) {
      throw ExtractUploadException(message: lastError);
    }
  }

  Future<bool> _waitForPortfolioImport(String importId) async {
    final deadline = DateTime.now().add(const Duration(minutes: 4));
    Map<String, dynamic>? lastStatus;
    while (mounted && DateTime.now().isBefore(deadline)) {
      try {
        lastStatus = await apiProvider.getPortfolioImportStatus(importId);
      } catch (e) {
        debugPrint(
          '[ImportHoldings] import status temporarily unavailable: ${e.runtimeType}',
        );
      }
      if (lastStatus != null) {
        final completed =
            int.tryParse('${lastStatus['completedPortfolios']}') ?? 0;
        final expected =
            int.tryParse('${lastStatus['expectedPortfolios']}') ?? 0;
        final ready =
            '${lastStatus['status']}'.toUpperCase() == 'READY' ||
            '${lastStatus['stage']}'.toUpperCase() == 'HOLDINGS_READY';
        PortfolioDataRefresh.instance.updateImport(
          stage: ready ? 'HOLDINGS_READY' : 'SAVING_PORTFOLIOS',
          message: ready
              ? 'Your portfolios are ready.'
              : expected > 0
              ? 'Saving portfolios: $completed of $expected…'
              : 'Saving your portfolios…',
          importId: importId,
          completedPortfolios: completed,
          expectedPortfolios: expected,
        );
        if (mounted) {
          setState(() {
            _phaseOverride = ready ? ImportProcessPhase.success : ImportProcessPhase.syncing;
            _status = expected > 0
                ? 'Saving portfolios: $completed of $expected…'
                : ready
                    ? 'Your portfolios are ready.'
                    : 'Saving your portfolios…';
          });
        }
        if (ready) {
          PortfolioDataRefresh.instance.finishImport(
            message: 'Your portfolios are ready.',
          );
          return true;
        }
      } else {
        PortfolioDataRefresh.instance.updateImport(
          stage: 'SAVING_PORTFOLIOS',
          message: 'Statement parsed. Saving your portfolios…',
          importId: importId,
        );
        if (mounted) {
          setState(() {
            _phaseOverride = ImportProcessPhase.syncing;
            _status = 'Statement parsed. Saving your portfolios…';
          });
        }
      }
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    return false;
  }

  Future<void> _handleSyncUnavailable(SyncUnavailableException e) async {
    final missingTypes = _pendingFiles
        .where((f) => !f.hasExplicitTypes)
        .toList();
    if (missingTypes.isNotEmpty) {
      ProductTelemetry.instance.clientError(errorType: 'doc_process');
      if (!mounted) return;
      setState(() {
        _endBusy(
          message: 'Auto-detect unavailable — set broker and document type, then Sync again.',
          phase: ImportProcessPhase.error,
        );
      });
      return;
    }

    if (!mounted) return;
    setState(() {
      _busyStartedAt ??= DateTime.now();
      _processing = true;
      _status = 'Parsing ${_pendingFiles.length} file(s)…';
    });
    showImportSnackBar(
      context,
      message: _status,
      phase: ImportProcessPhase.busy,
    );

    try {
      await _runSequentialProcessFallback();
    } catch (fallbackError) {
      if (_pendingFiles.any((file) => file.brokerType?.toLowerCase() == 'cdsl')) {
        PortfolioDataRefresh.instance.failImport(
          message: 'Upload failed: ${shortImportError(fallbackError)}',
        );
      }
      ProductTelemetry.instance.clientError(errorType: 'doc_process');
      if (!mounted) return;
      setState(() {
        _endBusy(
          message: 'Upload failed: ${shortImportError(fallbackError)}',
          phase: ImportProcessPhase.error,
        );
      });
    }
  }

  String? _portfolioNameForPending(PendingSyncFile file) {
    if (_samePortfolioForAll) {
      final shared = _effectivePortfolioController.text.trim();
      return shared.isEmpty ? null : shared;
    }
    final perFile = file.portfolioController.text.trim();
    return perFile.isEmpty ? null : perFile;
  }

  Future<void> _runSequentialProcessFallback() async {
    final results = <Map<String, dynamic>>[];
    var completed = 0;
    var failed = 0;
    final fileStatuses = <FileSyncStatus>[];

    for (var i = 0; i < _pendingFiles.length; i++) {
      final file = _pendingFiles[i];
      if (!mounted) return;
      setState(() {
        _status =
            'Parsing ${i + 1} of ${_pendingFiles.length}: ${file.filename}...';
      });

      try {
        final response = await apiProvider.processDocument(
          file.bytes,
          file.filename,
          file.documentType!,
          brokerType: file.brokerType!,
          portfolioId: _portfolioNameForPending(file),
        );
        completed++;
        final data = response['data'];
        final recordCount = data is List ? data.length : 0;
        results.add({
          'fileName': file.filename,
          'broker': file.brokerType,
          'documentType': file.documentType,
          'response': response,
          'ok': true,
          'records': recordCount,
        });
        fileStatuses.add(
          FileSyncStatus(
          fileId: 'fallback-$i',
          fileName: file.filename,
          detectedBroker: file.brokerType,
          detectedDocumentType: file.documentType,
          status: 'COMPLETED',
          recordsProcessed: recordCount,
          ),
        );
      } catch (err) {
        failed++;
        results.add({
          'fileName': file.filename,
          'broker': file.brokerType,
          'documentType': file.documentType,
          'ok': false,
          'error': err.toString(),
          'records': 0,
        });
        fileStatuses.add(
          FileSyncStatus(
          fileId: 'fallback-$i',
          fileName: file.filename,
          detectedBroker: file.brokerType,
          detectedDocumentType: file.documentType,
          status: 'FAILED',
          errorMessage: err.toString(),
          ),
        );
      }
    }

    final overall = failed == 0
        ? 'COMPLETED'
        : (completed == 0 ? 'FAILED' : 'PARTIAL');

    if (!mounted) return;
    Map<String, dynamic>? lastOk;
    for (final r in results) {
      if (r['ok'] == true && r['response'] is Map) {
        lastOk = Map<String, dynamic>.from(r['response'] as Map);
      }
    }
    final totalFiles = _pendingFiles.length;
    final msg =
        'Parse $overall: $completed of $totalFiles completed'
        '${failed > 0 ? ', $failed failed' : ''}';
    setState(() {
      _busyStartedAt = null;
      _processing = false;
      _applyBatchStatus(
        BatchSyncStatus(
          batchId: 'legacy-process',
          total: totalFiles,
          completed: completed,
          failed: failed,
          overallStatus: overall,
          files: fileStatuses,
        ),
        statusMessage: msg,
      );
      _lastResult = lastOk;
      _clearPendingFiles();
    });
    _scrollResultsToTop();
    if (failed > 0 && completed == 0) {
      showImportSnackBar(
        context,
        message: msg,
        phase: ImportProcessPhase.error,
      );
    }
    if (_batchStatus != null) {
      await _notifyRecentImportsFromBatch(_batchStatus!);
    }

    ProductTelemetry.instance.featureAction(
      'doc_process',
      tag: 'docs',
      metadata: {
        'mode': 'legacy_fallback',
        'overall_status': overall,
        'completed': completed,
        'failed': failed,
      },
    );
  }

  void _startPolling(String batchId) {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _pollStatus(batchId);
    });
    _pollStatus(batchId);
  }

  Future<void> _pollStatus(String batchId) async {
    try {
      final status = await apiProvider.getBatchSyncStatus(batchId);
      if (!mounted) return;
      final waiting = status.needsConfirm + status.needsInput;
      final statusMessage = waiting > 0 && status.isTerminal
          ? 'Review needed: $waiting file${waiting == 1 ? '' : 's'} · '
              '${status.completed} completed'
              '${status.failed > 0 ? ', ${status.failed} failed' : ''}'
          : 'Sync ${status.overallStatus.toLowerCase()}: ${status.completed} of ${status.total} completed'
              '${status.failed > 0 ? ', ${status.failed} failed' : ''}'
              '${waiting > 0 ? ', $waiting need review' : ''}';
      setState(() {
        _applyBatchStatus(status, statusMessage: statusMessage);
        if (status.isTerminal) {
          _busyStartedAt = null;
          _processing = false;
          // Clear intake queue so compact UI enters resultsIdle.
          _clearPendingFiles();
        }
      });
      if (status.isTerminal) {
        _pollTimer?.cancel();
        _pollTimer = null;
        _scrollResultsToTop();
        final failed = status.failed > 0 && status.completed == 0;
        if (failed) {
          showImportSnackBar(
            context,
            message: statusMessage,
            phase: ImportProcessPhase.error,
          );
        }
        await _notifyRecentImportsFromBatch(status);
        ProductTelemetry.instance.featureAction(
          'doc_process',
          tag: 'docs',
          metadata: {
            'overall_status': status.overallStatus,
            'completed': status.completed,
            'failed': status.failed,
            'needs_confirm': status.needsConfirm,
            'needs_input': status.needsInput,
          },
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _endBusy(
          message: 'Status check failed: ${shortImportError(e)}',
          phase: ImportProcessPhase.error,
        );
      });
    }
  }

  Future<void> _enqueueDropzoneFiles(List<DropzoneFileInterface> files) async {
    final controller = _dropzoneController;
    if (_processing || controller == null || files.isEmpty) return;
    try {
      final staged = <StagedFileBytes>[];
      for (final ev in files) {
        final name = await controller.getFilename(ev);
        final bytes = await controller.getFileData(ev);
        staged.add(StagedFileBytes(bytes: bytes, filename: name));
      }
      await _stageIncoming(staged);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _dragHover = false;
        _status = 'Drop failed: $e';
      });
    }
  }

  Future<void> _onDropFiles(List<DropzoneFileInterface>? files) async {
    if (files == null || files.isEmpty) return;
    await _enqueueDropzoneFiles(files);
  }

  void _onDropInvalid(String? mime) {
    if (!mounted) return;
    setState(() {
      _dragHover = false;
      _status = mime == null || mime.isEmpty
          ? 'That file type is not supported — use XLSX, XLS, PDF, or CSV'
          : 'Unsupported type ($mime) — use XLSX, XLS, PDF, or CSV';
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double contentWidth = constraints.maxWidth;
        final bool isWide = contentWidth >= 920;
        final bool isMedium = contentWidth >= 560 && contentWidth < 920;
        final bool isCompact = contentWidth < 560;
        final bool stackConfigDropdowns = contentWidth < 620;

        final hasBatch = _batchStatus != null;
        final compactHasBatch = isCompact && hasBatch;

        final embed = widget.embeddedInImportShell;
        // Shell already pads; keep cards flush with the title bar.
        final pagePadH = embed
            ? 0.0
            : (isCompact ? 12.0 : (isMedium ? 16.0 : 32.0));
        final pagePadV = embed ? 0.0 : (isCompact ? 8.0 : 24.0);

        return SingleChildScrollView(
          controller: _pageScroll,
          // No scroll on Import empty state; allow scroll only for batch results.
          physics: embed && !hasBatch
              ? const NeverScrollableScrollPhysics()
              : const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.symmetric(
            horizontal: pagePadH,
            vertical: pagePadV,
          ),
          child: Column(
            // Compact: stretch so GlassCards fill width (no left-clustered black gutter).
            crossAxisAlignment: isCompact
                ? CrossAxisAlignment.stretch
                : CrossAxisAlignment.start,
            children: [
              if (_checkingHealth)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(
                    child: Column(
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 16),
                        Text(
                          'Checking service connectivity...',
                          style: TextStyle(color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                )
              else if (_isServiceConnected == false)
                _buildConnectionError()
              else ...[
                if (isWide) ...[
                  // Results-first when batch/status active — wide layout used to
                  // omit these widgets entirely (web desktop regression).
                  if (docProcessorWideShowsStatusSlots(
                    isWide: isWide,
                    hasStatusOrProcessing: _status.isNotEmpty || _processing,
                    hasBatch: _batchStatus != null,
                  )) ...[
                    if (_status.isNotEmpty || _processing) ...[
                      _buildStatusLog(),
                      const SizedBox(height: 16),
                    ],
                    if (_batchStatus != null) ...[
                      _buildBatchResultSection(
                        contentWidth: contentWidth,
                        isCompact: false,
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (_lastResult != null) ...[
                      _buildResultSection(),
                      const SizedBox(height: 16),
                    ],
                  ],
                  // Import shell owns the info rail — main column only when embedded.
                  if (embed)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildUploadSection(
                          contentWidth: contentWidth,
                          isCompact: isCompact,
                        ),
                        if (!widget.useSharedImportControls) ...[
                          const SizedBox(height: 8),
                          _buildConfigurationSection(
                            stackDropdowns: stackConfigDropdowns,
                            isCompact: isCompact,
                          ),
                        ],
                      ],
                    )
                  else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 3,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildUploadSection(
                                contentWidth: contentWidth * 0.6,
                                isCompact: isCompact,
                              ),
                              const SizedBox(height: 20),
                              _buildConfigurationSection(
                                stackDropdowns: stackConfigDropdowns,
                                isCompact: isCompact,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 24),
                        Expanded(
                          flex: 2,
                          child: _buildDetailsPanel(
                            isGrid: false,
                            isCompact: isCompact,
                          ),
                        ),
                      ],
                    ),
                ] else if (compactHasBatch) ...[
                  // Results-first, then restore upload + parser + capabilities.
                  if (_status.isNotEmpty || _processing) ...[
                    _buildStatusLog(),
                    const SizedBox(height: 8),
                  ],
                  _buildBatchResultSection(
                    contentWidth: contentWidth,
                    isCompact: true,
                  ),
                  if (_lastResult != null) ...[
                    const SizedBox(height: 8),
                    _buildResultSection(),
                  ],
                  const SizedBox(height: 8),
                  _buildUploadSection(
                    contentWidth: contentWidth,
                    isCompact: true,
                  ),
                  if (!widget.useSharedImportControls) ...[
                    const SizedBox(height: 8),
                    _buildConfigurationSection(
                      stackDropdowns: false,
                      isCompact: true,
                    ),
                  ],
                  if (!embed) ...[
                    const SizedBox(height: 8),
                    _buildDetailsPanel(isGrid: true, isCompact: true),
                  ],
                ] else ...[
                  // Empty / medium: Upload → Parser → Capabilities
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildUploadSection(
                        contentWidth: contentWidth,
                        isCompact: isCompact,
                      ),
                      if (!widget.useSharedImportControls) ...[
                        SizedBox(height: isCompact ? 8 : 18),
                        _buildConfigurationSection(
                          stackDropdowns: isCompact
                              ? false
                              : stackConfigDropdowns,
                          isCompact: isCompact,
                        ),
                      ],
                      if (!embed) ...[
                        SizedBox(height: isCompact ? 8 : 18),
                        _buildDetailsPanel(
                          isGrid: isCompact || isMedium,
                          isCompact: isCompact,
                        ),
                      ],
                    ],
                  ),
                  SizedBox(height: isCompact ? 8 : 20),
                  if (_status.isNotEmpty || _processing) _buildStatusLog(),
                  if (_batchStatus != null) ...[
                    SizedBox(height: isCompact ? 8 : 24),
                    _buildBatchResultSection(
                      contentWidth: contentWidth,
                      isCompact: isCompact,
                    ),
                  ],
                  if (_lastResult != null) ...[
                    SizedBox(height: isCompact ? 8 : 24),
                    _buildResultSection(),
                  ],
                ],
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildConnectionError() {
    return GlassCard(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(40.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: 64,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 20),
            Text(
              'Backend service is unreachable',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'The Document Processor service in the "${apiProvider.environment == AppEnvironment.local ? "Local" : "Dev"}" cluster is currently offline.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 32),
            AppButton(
              text: 'Retry Connection',
              onPressed: _checkHealthAndLoad,
              type: AppButtonType.primary,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailsPanel({required bool isGrid, required bool isCompact}) {
    // Shell owns the right rail — do not duplicate it inside the main panel.
    if (widget.embeddedInImportShell) {
      return const SizedBox.shrink();
    }

    final mfDesc = isCompact
        ? 'CAS, AMFI statements and holdings.'
        : 'CAS, AMFI statements';
    final multiDesc = isCompact
        ? 'Upload multiple files in one batch.'
        : 'Upload multiple files';

    final Widget cap1;
    final Widget cap2;
    final Widget cap3;
    if (isCompact) {
      cap1 = _buildCompactCapabilityTile(
        Icons.assignment_outlined,
        'Equity Portfolios',
        'Zerodha, Angel One and more.',
      );
      cap2 = _buildCompactCapabilityTile(
        Icons.pie_chart_outline,
        'Mutual Funds',
        mfDesc,
      );
      cap3 = _buildCompactCapabilityTile(
        Icons.layers_outlined,
        'Multi-portfolio sync',
        multiDesc,
      );
    } else {
      cap1 = _buildCapabilityTile(
        Icons.assignment_outlined,
        'Equity Portfolios',
        'Zerodha, Angel One and more',
      );
      cap2 = _buildCapabilityTile(
        Icons.pie_chart_outline,
        'Mutual Funds',
        mfDesc,
      );
      cap3 = _buildCapabilityTile(
        Icons.layers_outlined,
        'Multi-portfolio sync',
        multiDesc,
      );
    }

    return GlassCard(
      child: Padding(
        padding: EdgeInsets.all(isCompact ? 12.0 : 20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.auto_awesome_outlined,
                  size: isCompact ? 16 : 20,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Supported Capabilities',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: isCompact ? 13 : 15,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ],
            ),
            SizedBox(height: isCompact ? 10 : 16),
            if (isGrid)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: cap1),
                  SizedBox(width: isCompact ? 8 : 12),
                  Expanded(child: cap2),
                  SizedBox(width: isCompact ? 8 : 12),
                  Expanded(child: cap3),
                ],
              )
            else
              Column(
                children: [
                  cap1,
                  const SizedBox(height: 12),
                  cap2,
                  const SizedBox(height: 12),
                  cap3,
                ],
              ),
          ],
        ),
      ),
    );
  }

  /// Compact mobile mini-card: icon above title (design image 3).
  Widget _buildCompactCapabilityTile(IconData icon, String title, String desc) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: primary.withOpacity(0.04),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: primary.withOpacity(0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: primary, size: 16),
          const SizedBox(height: 6),
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 11,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            desc,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 9,
              height: 1.25,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCapabilityTile(IconData icon, String title, String desc) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: primary.withOpacity(0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: primary.withOpacity(0.1)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: primary.withOpacity(0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: primary, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  desc,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.3,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConfigurationSection({
    required bool stackDropdowns,
    required bool isCompact,
  }) {
    final brokerSelect = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Broker (Optional)',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: widget.embeddedInImportShell ? 10 : 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
            color: Theme.of(context).colorScheme.onSurfaceVariant
                .withOpacity(0.8),
          ),
        ),
        SizedBox(height: widget.embeddedInImportShell ? 4 : 8),
        CustomDropdown<String>(
          height: widget.embeddedInImportShell ? 36 : 40,
          // Closed field shows Select; __AUTO__/null still means auto-detect.
          value: _selectedBrokerType,
          items: [
            ...apiProvider.brokerTypes.map(
              (e) => DropdownMenuItem<String>(
                value: e,
                child: brokerDropdownLabel(e),
              ),
            ),
            DropdownMenuItem<String>(
              value: '__AUTO__',
              child: Row(
                children: [
                  Icon(
                    Icons.auto_awesome_outlined,
                    size: 16,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  const Text('Auto-detect', style: TextStyle(fontSize: 13)),
                ],
              ),
            ),
          ],
          hint: 'Select',
          onChanged: (v) {
            setState(() {
              _selectedBrokerType = (v == null || v == '__AUTO__') ? null : v;
              final filtered = _getFilteredDocTypes();
              if (_selectedDocType != null &&
                  !filtered.contains(_selectedDocType)) {
                _selectedDocType = null;
              }
            });
          },
        ),
      ],
    );

    final docTypeSelect = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Document Type (Optional)',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: widget.embeddedInImportShell ? 10 : 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
            color: Theme.of(context).colorScheme.onSurfaceVariant
                .withOpacity(0.8),
          ),
        ),
        SizedBox(height: widget.embeddedInImportShell ? 4 : 8),
        _loadingTypes
            ? ShimmerLoading(
                child: SkeletonBox(
                  height: widget.embeddedInImportShell ? 36 : 42,
                  width: double.infinity,
                ),
              )
            : CustomDropdown<String>(
                height: widget.embeddedInImportShell ? 36 : 40,
                value: _selectedDocType,
                items: [
                  ..._getFilteredDocTypes().map(
                    (e) =>
                        e.toSimpleDropdownItem(text: _getDocTypeDisplayName(e)),
                  ),
                  '__AUTO__'.toSimpleDropdownItem(
                    text: 'Auto-detect (recommended)',
                  ),
                ],
                hint: 'Select',
                onChanged: (v) => setState(
                  () => _selectedDocType = (v == null || v == '__AUTO__')
                      ? null
                      : v,
                ),
              ),
      ],
    );

    final embed = widget.embeddedInImportShell;
    final gapSm = embed ? 4.0 : (isCompact ? 8.0 : 12.0);
    final gapMd = embed ? 6.0 : (isCompact ? 10.0 : 16.0);

    final parserBody = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (stackDropdowns) ...[
          brokerSelect,
          SizedBox(height: gapSm),
          docTypeSelect,
        ] else ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: brokerSelect),
              SizedBox(width: embed ? 10 : (isCompact ? 10 : 16)),
              Expanded(child: docTypeSelect),
            ],
          ),
        ],
        SizedBox(height: gapSm),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: _samePortfolioForAll,
          onChanged: _processing
              ? null
              : (v) => setState(() => _samePortfolioForAll = v ?? true),
          title: Text(
            embed || isCompact
                ? 'Same portfolio name for all files'
                : 'Use the same portfolio name for every file',
            style: TextStyle(
              fontSize: embed ? 12 : (isCompact ? 12 : 13),
              fontWeight: FontWeight.w500,
            ),
          ),
          controlAffinity: ListTileControlAffinity.leading,
          dense: true,
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        if (_samePortfolioForAll) ...[
          SizedBox(height: embed ? 2 : (isCompact ? 4 : 6)),
          AppTextField(
            controller: _effectivePortfolioController,
            labelText: 'Portfolio name',
            hintText: embed || isCompact
                ? 'Portfolio name'
                : 'Optional — leave blank to use the broker name',
          ),
        ],
      ],
    );

    final accent = Theme.of(context).colorScheme.primary;
    final header = Row(
      children: [
        Icon(
          Icons.settings_outlined,
          color: accent,
          size: embed ? 15 : (isCompact ? 16 : 20),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            embed ? 'Parser & security' : 'Parser Configuration',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: embed ? 13 : (isCompact ? 13 : 15),
            ),
          ),
        ),
        if (isCompact && !embed)
          Icon(
            _parserConfigExpanded ? Icons.expand_less : Icons.expand_more,
            size: 22,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
      ],
    );

    return GlassCard(
      child: Padding(
        padding: EdgeInsets.all(embed ? 10.0 : (isCompact ? 12.0 : 20.0)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isCompact && !embed)
              InkWell(
                onTap: () => setState(
                  () => _parserConfigExpanded = !_parserConfigExpanded,
                ),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: header,
                ),
              )
            else
              header,
            if (!isCompact || embed || _parserConfigExpanded) ...[
              SizedBox(height: gapMd),
              parserBody,
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildUploadSection({
    required double contentWidth,
    required bool isCompact,
  }) {
    final bool isInteractable = !_processing && !_intakeBusy;
    final primary = Theme.of(context).colorScheme.primary;
    final batchFull = _pendingFiles.length >= _maxFiles;
    final showBrokerDownload =
        (_selectedBrokerType == 'ZERODHA') ||
        (_selectedBrokerType == 'GROWW') ||
        (_selectedBrokerType == 'ANGEL_ONE') ||
        (_selectedBrokerType == 'UPSTOX') ||
        (_selectedBrokerType == 'DHAN');

    String headline;
    if (_processing) {
      headline =
          'Processing ${_pendingFiles.length} file${_pendingFiles.length == 1 ? '' : 's'}...';
    } else if (_intakeBusy) {
      headline = 'Adding files…';
    } else if (_dragHover) {
      headline = batchFull
          ? 'Batch full — drop to replace after clearing a slot'
          : 'Drop to add up to ${_maxFiles - _pendingFiles.length} more';
    } else if (batchFull) {
      headline = 'Batch ready · $_maxFiles of $_maxFiles files';
    } else {
      headline = widget.embeddedInImportShell
          ? 'Drag & drop your statement here'
          : 'Upload broker files';
    }

    final onPrimary =
        ThemeData.estimateBrightnessForColor(primary) == Brightness.dark
        ? Colors.white
        : const Color(0xFF0B0D0F);

    final selectFilesButton = FilledButton.icon(
      onPressed: isInteractable && !batchFull ? _pickAndUpload : null,
      icon: const Icon(Icons.folder_open, size: 18),
      label: Text(
        batchFull ? 'Batch full' : 'Select files',
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
      ),
      style: FilledButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: onPrimary,
        disabledBackgroundColor: primary.withValues(alpha: 0.35),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );

    final sampleLink = TextButton.icon(
      onPressed: _downloadSample,
      icon: Icon(Icons.star_outline, size: 16, color: primary),
      label: Text(
        'Sample Portfolio CSV',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: primary,
        ),
      ),
    );

    final radius = BorderRadius.circular(isCompact ? 14 : 16);
    final zoneFill = _dragHover
        ? primary.withValues(alpha: 0.10)
        : Colors.transparent;
    final dashColor = primary.withValues(
      alpha: _dragHover ? 0.9 : (isInteractable ? 0.65 : 0.3),
    );

    final embeddedActions = Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: [selectFilesButton, sampleLink],
    );

    final uploadHeadline = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _processing || _intakeBusy
            ? SizedBox(
                height: isCompact ? 32 : 48,
                width: isCompact ? 32 : 48,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: primary,
                ),
              )
            : Icon(
                _dragHover
                    ? Icons.file_download_outlined
                    : Icons.cloud_upload_outlined,
                size: isCompact ? 36 : 52,
                color: isInteractable ? primary : context.colors.textMuted,
              ),
        SizedBox(height: isCompact ? 10 : 14),
        Text(
          headline,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: isInteractable ? primary : context.colors.textMuted,
            fontWeight: FontWeight.w700,
            fontSize: isCompact ? 14 : 16,
          ),
        ),
        SizedBox(height: isCompact ? 4 : 6),
        Text(
          batchFull
              ? 'Remove a file to add another · Max 10 MB each'
              : 'PDF • CSV • XLSX | Up to $_maxFiles files',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: isCompact ? 11 : 12,
            color: isInteractable
                ? primary.withValues(alpha: 0.85)
                : Theme.of(context).colorScheme.onSurfaceVariant
                    .withValues(alpha: 0.8),
          ),
        ),
        if (widget.embeddedInImportShell) ...[
          SizedBox(height: isCompact ? 14 : 18),
          embeddedActions,
        ],
      ],
    );

    // Dropzone sits behind content; buttons use IgnorePointer so clicks pass
    // through only on empty area — buttons stay tappable above.
    final dropTarget = ClipRRect(
      borderRadius: radius,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (kIsWeb && isInteractable)
            Positioned.fill(
              child: DropzoneView(
                operation: DragOperation.copy,
                cursor: CursorType.pointer,
                onCreated: (ctrl) => _dropzoneController = ctrl,
                onHover: () {
                  if (!_dragHover) setState(() => _dragHover = true);
                },
                onLeave: () {
                  if (_dragHover) setState(() => _dragHover = false);
                },
                onDropFiles: _onDropFiles,
                onDropInvalid: _onDropInvalid,
              ),
            ),
          if (!kIsWeb && !isCompact)
            Positioned.fill(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: isInteractable ? _pickAndUpload : null,
                  borderRadius: radius,
                ),
              ),
            ),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: isCompact ? 14 : 24,
              vertical: widget.embeddedInImportShell
                  ? (isCompact ? 16 : 22)
                  : (isCompact ? 14 : 28),
            ),
            child: uploadHeadline,
          ),
        ],
      ),
    );

    final uploadZone = CustomPaint(
      painter: _DashedRRectPainter(
        color: dashColor,
        strokeWidth: _dragHover ? 2 : 1.6,
        radius: isCompact ? 14 : 16,
      ),
      child: Container(
        width: double.infinity,
        constraints: BoxConstraints(
          minHeight: widget.embeddedInImportShell ? (isCompact ? 150 : 168) : 0,
        ),
        decoration: BoxDecoration(color: zoneFill, borderRadius: radius),
        child: dropTarget,
      ),
    );

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: widget.embeddedInImportShell
                ? const EdgeInsets.fromLTRB(12, 10, 12, 10)
                : EdgeInsets.zero,
            child: uploadZone,
          ),
          // Legacy (non-shell): Select Files + Sample below the zone.
          if (!widget.embeddedInImportShell && !isCompact)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  selectFilesButton,
                  sampleLink,
                  if (showBrokerDownload)
                    TextButton.icon(
                      onPressed: () {
                        _showDownloadStepsDialog(
                          context,
                          _selectedBrokerType!,
                          _selectedDocType ?? 'STOCK_PORTFOLIO',
                        );
                      },
                      style: TextButton.styleFrom(
                        backgroundColor:
                            Theme.of(context).brightness == Brightness.dark
                                ? primary.withValues(alpha: 0.3)
                                : primary.withValues(alpha: 0.12),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      icon: Icon(
                        Icons.open_in_new,
                        size: 15,
                        color: Theme.of(context).brightness == Brightness.dark
                            ? Colors.white.withValues(alpha: 0.9)
                            : primary,
                      ),
                      label: Text(
                        "Download from ${_brokerDownloadLabel(_selectedBrokerType!)}",
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).brightness == Brightness.dark
                                  ? context.colors.surface
                                  : primary,
                        ),
                      ),
                    ),
                ],
              ),
            )
          else if (!widget.embeddedInImportShell && isCompact)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: selectFilesButton,
            ),
          if (_pendingFiles.isNotEmpty) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 4),
              child: Row(
                children: [
                  Text(
                    'Selected files · ${_pendingFiles.length} of $_maxFiles',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const Spacer(),
                  if (!_processing)
                    TextButton(
                      onPressed: () {
                        setState(() {
                          for (final file in _pendingFiles) {
                            file.dispose();
                          }
                          _pendingFiles.clear();
                          _status = '';
                          _batchStatus = null;
                        });
                      },
                      child: const Text('Clear all'),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Text(
                'Set broker and document type for each file, or leave as Select.',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            ...List.generate(
              _pendingFiles.length,
              (index) =>
                  _buildPendingFileCard(index, contentWidth: contentWidth),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              child: SizedBox(
                width: double.infinity,
                child: AppButton(
                  text: widget.embeddedInImportShell
                      ? 'Process & import (${_pendingFiles.length})'
                      : 'Sync portfolios (${_pendingFiles.length})',
                  onPressed: _submitBatch,
                  isLoading: _processing,
                  type: AppButtonType.primary,
                  backgroundColor: widget.embeddedInImportShell
                      ? Theme.of(context).colorScheme.primary
                      : null,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPendingFileCard(int index, {double? contentWidth}) {
    final file = _pendingFiles[index];
    final primary = Theme.of(context).colorScheme.primary;
    // Ensure CDSL/NPS appear even if an older ApiService list is in memory.
    final brokerCodes = <String>{
      ...apiProvider.brokerTypes,
      'CDSL',
      'NPS',
      if (file.brokerType != null && file.brokerType!.isNotEmpty)
        file.brokerType!,
    }.toList();
    final brokerItems = [
      ...brokerCodes.map(
        (e) =>
            DropdownMenuItem<String>(value: e, child: brokerDropdownLabel(e)),
      ),
      DropdownMenuItem<String>(
        value: '__AUTO__',
        child: Row(
          children: [
            Icon(
              Icons.auto_awesome_outlined,
              size: 16,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 8),
            const Text('Auto-detect', style: TextStyle(fontSize: 13)),
          ],
        ),
      ),
    ];
    final docTypeValues = <String>{
      ..._getFilteredDocTypes(),
      ..._docTypes,
      if (file.documentType != null) file.documentType!,
      'MUTUAL_FUND',
      'NPS_STATEMENT',
      'STOCK_PORTFOLIO',
    };
    final docItems = [
      ...docTypeValues.map(
        (e) => e.toSimpleDropdownItem(text: _getDocTypeDisplayName(e)),
      ),
      '__AUTO__'.toSimpleDropdownItem(text: 'Auto-detect (recommended)'),
    ];

    final bool stackDropdowns = contentWidth != null && contentWidth < 480;

    final brokerDropdown = CustomDropdown<String>(
      value: file.brokerType,
      items: brokerItems,
      hint: 'Select',
      onChanged: _processing
          ? null
          : (v) => _onPendingBrokerChanged(
                file,
                (v == null || v == '__AUTO__') ? null : v,
              ),
    );

    final docTypeDropdown = CustomDropdown<String>(
      value: file.documentType,
      items: docItems,
      hint: 'Select',
      onChanged: _processing
          ? null
          : (v) => setState(() {
              file.documentType = (v == null || v == '__AUTO__') ? null : v;
              }),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(
            color: Theme.of(context).dividerColor.withOpacity(0.8),
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: primary.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      file.extensionLabel,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          file.filename,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          file.sizeLabel,
                          style: TextStyle(
                            fontSize: 11,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    file.hasExplicitTypes
                        ? Icons.check_circle
                        : Icons.check_circle_outline,
                    size: 20,
                    color: file.hasExplicitTypes
                        ? context.colors.statusSuccess
                        : Colors.grey,
                  ),
                  if (!_processing)
                    IconButton(
                      tooltip: 'Remove',
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => _removePendingFile(index),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!_samePortfolioForAll) ...[
                    AppTextField(
                      controller: file.portfolioController,
                      labelText: 'Portfolio name',
                      hintText: 'e.g. Family Zerodha',
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (stackDropdowns) ...[
                    brokerDropdown,
                    const SizedBox(height: 8),
                    docTypeDropdown,
                  ] else ...[
                    Row(
                      children: [
                        Expanded(child: brokerDropdown),
                        const SizedBox(width: 8),
                        Expanded(child: docTypeDropdown),
                      ],
                    ),
                  ],
                  if (!widget.useSharedImportControls ||
                      file.passwordError != null) ...[
                  const SizedBox(height: 10),
                  AppTextField(
                    controller: file.passwordController,
                    labelText: file.brokerType?.toUpperCase() == 'NPS'
                        ? 'NPS statement password'
                        : file.brokerType?.toUpperCase() == 'CDSL'
                            ? 'PAN (CAS unlock)'
                            : 'Password (if encrypted)',
                    hintText: file.needsPassword
                        ? (file.brokerType?.toUpperCase() == 'NPS'
                            ? 'Required'
                            : 'Required PAN')
                        : 'Optional',
                    obscureText: true,
                    errorText: file.passwordError,
                    suffix: IconButton(
                      tooltip: 'Clear password',
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () {
                        file.passwordController.clear();
                        file.passwordError = null;
                        setState(() {});
                      },
                    ),
                  ),
                ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusLog() {
    if (_status.isEmpty && !_processing && _bannerActions == null) {
      return const SizedBox.shrink();
    }
    return ImportProcessBanner(
      phase: _bannerPhase,
      message: _status.isEmpty ? 'Working…' : _status,
      busyStartedAt: _busyStartedAt,
      syncTimeout: const Duration(seconds: 60),
      actions: _bannerActions,
    );
  }

  Future<void> _resolveBatchFile({
    required FileSyncStatus file,
    bool confirm = false,
    String? brokerType,
    String? documentType,
    String? password,
  }) async {
    final batch = _batchStatus;
    if (batch == null) return;
    setState(() {
      _beginBusy(
        confirm
            ? 'Confirming ${file.fileName}…'
            : (password != null
                ? 'Retrying ${file.fileName}…'
                : 'Resolving ${file.fileName}…'),
      );
    });
    try {
      final updated = await apiProvider.resolveBatchFile(
        batchId: batch.batchId,
        fileId: file.fileId,
        confirm: confirm,
        brokerType: brokerType,
        documentType: documentType,
        password: password,
      );
      if (!mounted) return;
      setState(() => _applyBatchStatus(updated));
      _startPolling(batch.batchId);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _endBusy(
          message: 'Resolve failed: ${shortImportError(e)}',
          phase: ImportProcessPhase.error,
        );
      });
    }
  }

  Future<void> _promptPasswordAndResolve(FileSyncStatus file) async {
    final controller = TextEditingController();
    final password = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Password required'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Enter the password for ${file.fileName}',
              style: TextStyle(
                color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              obscureText: true,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Document password',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('Unlock & sync'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (password == null || password.isEmpty || !mounted) return;
    await _resolveBatchFile(file: file, password: password);
  }

  Future<void> _promptOverrideAndResolve(FileSyncStatus file) async {
    String? broker = file.detectedBroker;
    String? docType = file.detectedDocumentType;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) => AlertDialog(
            title: const Text('Set broker & type'),
            content: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    value:
                        broker != null &&
                            apiProvider.brokerTypes.contains(broker)
                        ? broker
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Broker',
                      border: OutlineInputBorder(),
                    ),
                    items: apiProvider.brokerTypes
                        .map((b) => DropdownMenuItem(value: b, child: Text(b)))
                        .toList(),
                    onChanged: (v) => setLocal(() => broker = v),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: docType != null && _docTypes.contains(docType)
                        ? docType
                        : (_docTypes.contains('STOCK_PORTFOLIO')
                            ? 'STOCK_PORTFOLIO'
                            : null),
                    decoration: const InputDecoration(
                      labelText: 'Document type',
                      border: OutlineInputBorder(),
                    ),
                    items: _docTypes
                        .map(
                          (d) => DropdownMenuItem(
                              value: d,
                              child: Text(_getDocTypeDisplayName(d)),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setLocal(() => docType = v),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Sync'),
              ),
            ],
          ),
        );
      },
    );
    if (ok != true || broker == null || docType == null || !mounted) return;
    await _resolveBatchFile(
      file: file,
      brokerType: broker,
      documentType: docType,
    );
  }

  Widget _buildBatchResultSection({
    double? contentWidth,
    bool isCompact = false,
  }) {
    final batch = _batchStatus;
    if (batch == null) return const SizedBox.shrink();

    Color statusColor(String status) {
      switch (status) {
        case 'COMPLETED':
          return context.colors.statusSuccess;
        case 'FAILED':
          return context.colors.statusError;
        case 'SKIPPED':
          return Colors.orange;
        case 'NEEDS_INPUT':
          return Colors.amber.shade700;
        case 'NEEDS_CONFIRM':
          return Colors.blueGrey;
        case 'PARTIAL':
          return Colors.orange;
        default:
          return Theme.of(context).colorScheme.primary;
      }
    }

    IconData statusIcon(String status) {
      switch (status) {
        case 'COMPLETED':
          return Icons.check_circle_outline;
        case 'FAILED':
          return Icons.error_outline;
        case 'SKIPPED':
          return Icons.skip_next_outlined;
        case 'NEEDS_INPUT':
          return Icons.help_outline;
        case 'NEEDS_CONFIRM':
          return Icons.verified_outlined;
        case 'PROCESSING':
          return Icons.hourglass_empty;
        default:
          return Icons.schedule;
      }
    }

    String friendlyDetail(FileSyncStatus file) {
      final raw = file.errorMessage?.trim();
      if (raw == null || raw.isEmpty) {
        return [
          if (file.detectedBroker != null) file.detectedBroker,
          if (file.detectedDocumentType != null) file.detectedDocumentType,
          if (file.detectionConfidence != null) '${file.detectionConfidence}%',
          if (file.status == 'COMPLETED') '${file.recordsProcessed} records',
        ].whereType<String>().join(' · ');
      }
      if (file.isNeedsConfirm) {
        return [
          'Confirm',
          if (file.detectedBroker != null) file.detectedBroker,
          if (file.detectedDocumentType != null) file.detectedDocumentType,
          if (file.detectionConfidence != null) '${file.detectionConfidence}%',
        ].whereType<String>().join(' · ');
      }
      if (file.isNeedsInput ||
          raw.contains('Could not detect broker') ||
          raw.contains('Could not auto-detect') ||
          raw.contains('Password required') ||
          raw.contains('Scanned or image-only') ||
          raw.contains('Conflicting broker')) {
        final evidence = file.detectionEvidenceSummary.isNotEmpty
            ? ' (${file.detectionEvidenceSummary.first})'
            : '';
        return '$raw$evidence';
      }
      if (raw.startsWith('Duplicate ') && raw.contains('(latest)')) {
        return raw;
      }
      return raw;
    }

    Widget actionRow(FileSyncStatus file) {
      if (file.isNeedsConfirm) {
        final label = [
          file.detectedBroker,
          file.detectedDocumentType,
        ].whereType<String>().join(' · ');
        return Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            FilledButton.tonal(
              onPressed: _processing
                  ? null
                  : () => _resolveBatchFile(file: file, confirm: true),
              child: Text(
                label.isEmpty ? 'Confirm & sync' : 'Confirm $label',
                style: const TextStyle(fontSize: 12),
              ),
            ),
            TextButton(
              onPressed: _processing
                  ? null
                  : () => _promptOverrideAndResolve(file),
              child: const Text('Change', style: TextStyle(fontSize: 12)),
            ),
          ],
        );
      }
      if (file.isNeedsInput) {
        return Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            if (file.needsPassword)
              FilledButton.tonal(
                onPressed: _processing
                    ? null
                    : () => _promptPasswordAndResolve(file),
                child: const Text(
                  'Enter password',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            TextButton(
              onPressed: _processing
                  ? null
                  : () => _promptOverrideAndResolve(file),
              child: Text(
                file.needsPassword ? 'Set types instead' : 'Set broker & type',
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ],
        );
      }
      return const SizedBox.shrink();
    }

    final bool wrapStats = contentWidth != null && contentWidth < 640;
    final filePadV = isCompact ? 8.0 : 10.0;

    final statusChip = _buildCompactStatChip(
      'Status',
      batch.overallStatus,
      Icons.flag_outlined,
      statusColor(batch.overallStatus),
      expand: isCompact,
    );
    final doneChip = _buildCompactStatChip(
      'Done',
      '${batch.completed}/${batch.total}',
      Icons.done_all_outlined,
      context.colors.statusSuccess,
      expand: isCompact,
    );
    final confirmChip = _buildCompactStatChip(
      'Confirm',
      '${batch.needsConfirm}',
      Icons.verified_outlined,
      batch.needsConfirm > 0
          ? context.colors.statusInfo
          : context.colors.textMuted,
      expand: isCompact,
    );
    final needsChip = _buildCompactStatChip(
      'Needs input',
      '${batch.needsInput}',
      Icons.help_outline,
      batch.needsInput > 0
          ? context.colors.statusWarning
          : context.colors.textMuted,
      expand: isCompact,
    );
    final failedChip = _buildCompactStatChip(
      'Failed',
      '${batch.failed}',
      Icons.error_outline,
      batch.failed > 0 ? context.colors.statusError : context.colors.textMuted,
      expand: isCompact,
    );

    final Widget statsBody;
    if (isCompact) {
      // Full-width 2-column grid — uses the right side instead of left-clustered Wrap.
      statsBody = Column(
        children: [
          Row(
            children: [
              Expanded(child: statusChip),
              const SizedBox(width: 8),
              Expanded(child: doneChip),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: confirmChip),
              const SizedBox(width: 8),
              Expanded(child: needsChip),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: failedChip),
              const SizedBox(width: 8),
              const Expanded(child: SizedBox.shrink()),
            ],
          ),
        ],
      );
    } else if (wrapStats) {
      statsBody = Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.spaceAround,
        children: [statusChip, doneChip, confirmChip, needsChip, failedChip],
      );
    } else {
      statsBody = Row(
        children: [
          _buildCompactStat(
            'Status',
            batch.overallStatus,
            Icons.flag_outlined,
            statusColor(batch.overallStatus),
          ),
          _buildCompactStat(
            'Done',
            '${batch.completed}/${batch.total}',
            Icons.done_all_outlined,
            context.colors.statusSuccess,
          ),
          _buildCompactStat(
            'Confirm',
            '${batch.needsConfirm}',
            Icons.verified_outlined,
            batch.needsConfirm > 0
                ? context.colors.statusInfo
                : context.colors.textMuted,
          ),
          _buildCompactStat(
            'Needs input',
            '${batch.needsInput}',
            Icons.help_outline,
            batch.needsInput > 0
                ? context.colors.statusWarning
                : context.colors.textMuted,
          ),
          _buildCompactStat(
            'Failed',
            '${batch.failed}',
            Icons.error_outline,
            batch.failed > 0
                ? context.colors.statusError
                : context.colors.textMuted,
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              Icons.sync,
                color: Theme.of(context).colorScheme.primary,
              size: isCompact ? 18 : 20,
            ),
            const SizedBox(width: 8),
            Text(
              'Batch results',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: isCompact ? 15 : null,
                  ),
            ),
          ],
        ),
        SizedBox(height: isCompact ? 8 : 12),
        GlassCard(
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: isCompact ? 10 : 10,
              vertical: isCompact ? 10 : 8,
            ),
            child: SizedBox(width: double.infinity, child: statsBody),
          ),
        ),
        SizedBox(height: isCompact ? 8 : 12),
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < batch.files.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                Builder(
                  builder: (context) {
                  final file = batch.files[i];
                  final color = statusColor(file.status);
                  final detail = friendlyDetail(file);
                  return Padding(
                    padding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: filePadV,
                      ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(statusIcon(file.status), color: color, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                file.fileName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (detail.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  detail,
                                    style: TextStyle(
                                      color: color,
                                      fontSize: 12,
                                    ),
                                ),
                              ],
                              if (file.isNeedsConfirm ||
                                  file.isNeedsInput) ...[
                                const SizedBox(height: 8),
                                actionRow(file),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                          decoration: BoxDecoration(
                            color: color.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            file.status,
                            style: TextStyle(
                              color: color,
                              fontWeight: FontWeight.bold,
                              fontSize: 10,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                  },
                ),
              ],
            ],
          ),
        ),
        if (batch.isTerminal && batch.completed > 0) ...[
          const SizedBox(height: 10),
          Text(
            'Holdings appear under Portfolio — refresh that page if needed.',
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildCompactStat(
    String label,
    String value,
    IconData icon,
    Color color,
  ) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Row(
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                      style: TextStyle(
                          fontSize: 10,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompactStatChip(
    String label,
    String value,
    IconData icon,
    Color color, {
    bool expand = false,
  }) {
    final row = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      children: [
        Icon(icon, color: color, size: 16),
        const SizedBox(width: 6),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            ],
          ),
        ),
      ],
    );

    if (!expand) {
      return Container(
        constraints: const BoxConstraints(minWidth: 100),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: row,
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: row,
    );
  }

  Widget _buildResultSection() {
    if (_lastResult == null) return const SizedBox.shrink();

    final List<dynamic> parsedDataList = _lastResult!['data'] ?? [];

    final bool isTrade =
        (_selectedDocType != null && _selectedDocType!.startsWith('TRADE_')) ||
            (parsedDataList.isNotEmpty &&
                parsedDataList.first is Map &&
                (parsedDataList.first as Map).containsKey('basicInfo'));

    double totalValuation = 0.0;

    if (isTrade) {
      for (var item in parsedDataList) {
        if (item is Map) {
          final exec = item['executionInfo'] is Map
              ? item['executionInfo']
              : {};
          final double quantity =
              (exec['quantity'] ?? exec['qty'] ?? item['quantity'] ?? 0.0)
                  .toDouble();
          final double price = (exec['price'] ?? item['price'] ?? 0.0)
              .toDouble();
          totalValuation += quantity * price;
        }
      }
    } else {
      // Sum total assets dynamically using same fallback logic as datatable rows
      for (var item in parsedDataList) {
        if (item is Map) {
          final double quantity = (item['quantity'] ?? item['qty'] ?? 0.0)
              .toDouble();
          final double currentPrice =
              (item['currentPrice'] ??
                  (item['marketData'] != null
                      ? item['marketData']['marketPrice']
                      : null) ??
                  (item['currentValue'] != null && quantity > 0
                      ? (item['currentValue'] / quantity)
                      : null) ??
                  item['avgBuyingPrice'] ??
                  item['averagePrice'] ??
                  item['buyPrice'] ??
                  item['nav'] ??
                  item['price'] ??
                  0.0)
              .toDouble();
          final double totalValue = item['currentValue'] != null
              ? (item['currentValue'] as num).toDouble()
              : quantity * currentPrice;
          totalValuation += totalValue;
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(
                  Icons.analytics_outlined,
                  color: Theme.of(context).colorScheme.primary,
                  size: 22,
                ),
                const SizedBox(width: 12),
                Text(
                    isTrade
                        ? 'Extracted Trade Log Details'
                        : 'Extracted Holdings Details',
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            Row(
              children: [
                IconButton(
                  icon: Icon(
                    _showRawJson
                      ? Icons.visibility_off_outlined
                        : Icons.code_outlined,
                  ),
                  onPressed: () => setState(() => _showRawJson = !_showRawJson),
                  tooltip: 'View Raw JSON Data',
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),

        Row(
          children: [
            _buildResultStatCard(
                isTrade ? 'TOTAL VOLUME' : 'TOTAL VALUATION',
                currencyFormatter.format(totalValuation),
                Icons.account_balance_wallet_outlined,
              context.colors.statusSuccess,
            ),
            const SizedBox(width: 16),
            _buildResultStatCard(
                'PARSED RECORDS',
                '${parsedDataList.length} Items',
                Icons.format_list_bulleted_outlined,
              Colors.blue,
            ),
            const SizedBox(width: 16),
            _buildResultStatCard(
                'PROCESS CODE',
                _lastResult!['processId']
                        ?.toString()
                        .substring(0, 8)
                        .toUpperCase() ??
                    'N/A',
                Icons.vpn_key_outlined,
              Colors.purple,
            ),
          ],
        ),

        const SizedBox(height: 24),

        if (_showRawJson) ...[
          const Text(
            'Raw JSON Payload',
              style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(16),
            width: double.infinity,
            constraints: const BoxConstraints(maxHeight: 280),
            decoration: BoxDecoration(
              color: Colors.black87,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.withOpacity(0.2)),
            ),
            child: SingleChildScrollView(
              child: Text(
                JsonEncoder.withIndent('  ').convert(_lastResult),
                style: TextStyle(
                  color: context.colors.statusSuccess,
                  fontFamily: 'monospace',
                  fontSize: 12,
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],

        // Beautiful Interactive holdings/trade datatable
        GlassCard(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            child: parsedDataList.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Center(
                      child: Text(
                        isTrade
                            ? 'No trade records found in this file.'
                            : 'No holding assets found in this statement file.',
                      ),
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 8.0, bottom: 12.0),
                        child: Text(
                          isTrade
                              ? 'TRADE LOG BREAKDOWN'
                              : 'HOLDING ASSETS BREAKDOWN',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.8,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ),
                      Container(
                        constraints: const BoxConstraints(maxHeight: 500),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.vertical,
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: DataTable(
                              columnSpacing: 38.0,
                              horizontalMargin: 8.0,
                              columns: isTrade
                                  ? const [
                                      DataColumn(
                                        label: Text(
                                          'DATE',
                                              style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      DataColumn(
                                        label: Text(
                                          'ASSET / SYMBOL',
                                              style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      DataColumn(
                                        label: Text(
                                          'TRADE ID',
                                              style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      DataColumn(
                                        label: Text(
                                          'TYPE',
                                              style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      DataColumn(
                                          numeric: true,
                                        label: Text(
                                          'QTY',
                                              style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      DataColumn(
                                          numeric: true,
                                        label: Text(
                                          'PRICE',
                                              style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      DataColumn(
                                          numeric: true,
                                        label: Text(
                                          'TOTAL AMOUNT',
                                              style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ]
                                  : const [
                                      DataColumn(
                                        label: Text(
                                          'ASSET / SYMBOL',
                                              style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      DataColumn(
                                        label: Text(
                                          'IDENTIFIER',
                                              style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      DataColumn(
                                          numeric: true,
                                        label: Text(
                                          'QTY',
                                              style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      DataColumn(
                                          numeric: true,
                                        label: Text(
                                          'BUY PRICE',
                                              style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      DataColumn(
                                          numeric: true,
                                        label: Text(
                                          'CURRENT PRICE',
                                              style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      DataColumn(
                                          numeric: true,
                                        label: Text(
                                          'TOTAL VALUATION',
                                              style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                              rows: parsedDataList.map((item) {
                                final map = item is Map ? item : {};

                                if (isTrade) {
                                  final basic = map['basicInfo'] is Map
                                      ? map['basicInfo']
                                      : {};
                                  final instrument =
                                      map['instrumentInfo'] is Map
                                          ? map['instrumentInfo']
                                          : {};
                                  final exec = map['executionInfo'] is Map
                                      ? map['executionInfo']
                                      : {};

                                  final String tradeDate =
                                      basic['tradeDate'] ??
                                      basic['orderExecutionTime']
                                          ?.toString()
                                          .split('T')
                                          .first ??
                                      'N/A';
                                  final String assetName =
                                      instrument['symbol'] ??
                                          instrument['name'] ??
                                          map['symbol'] ??
                                          'Unknown Asset';
                                  final String tradeId =
                                      basic['tradeId'] ??
                                      map['tradeId'] ??
                                      'N/A';
                                  final String tradeType =
                                      (exec['tradeType'] ??
                                          basic['tradeType'] ??
                                          map['type'] ??
                                          'BUY')
                                      .toString()
                                      .toUpperCase();
                                  final double quantity =
                                      (exec['quantity'] ??
                                          exec['qty'] ??
                                          map['quantity'] ??
                                          0.0)
                                      .toDouble();
                                  final double price =
                                      (exec['price'] ?? map['price'] ?? 0.0)
                                          .toDouble();
                                  final double totalValue = quantity * price;

                                  final Color typeColor =
                                      tradeType.contains('BUY')
                                          ? context.colors.statusSuccess
                                          : context.colors.statusError;

                                  return DataRow(
                                    cells: [
                                      DataCell(
                                        Text(
                                          tradeDate,
                                          style: const TextStyle(fontSize: 13),
                                        ),
                                      ),
                                      DataCell(
                                        Container(
                                          constraints: const BoxConstraints(
                                            maxWidth: 220,
                                          ),
                                          child: Text(
                                            assetName,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                              fontSize: 13,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ),
                                      DataCell(
                                        Text(
                                          tradeId,
                                          style: const TextStyle(
                                              fontFamily: 'monospace',
                                              fontSize: 12,
                                            color: Colors.grey,
                                          ),
                                        ),
                                      ),
                                      DataCell(
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: typeColor.withOpacity(0.1),
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                          child: Text(
                                            tradeType,
                                            style: TextStyle(
                                              color: typeColor,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 11,
                                            ),
                                          ),
                                        ),
                                      ),
                                      DataCell(
                                        Text(quantity.toStringAsFixed(0)),
                                      ),
                                      DataCell(
                                        Text(currencyFormatter.format(price)),
                                      ),
                                      DataCell(
                                        Text(
                                          currencyFormatter.format(totalValue),
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .primary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  );
                                } else {
                                  final String assetName =
                                      map['name'] ??
                                      map['securityName'] ??
                                      map['schemeName'] ??
                                      map['symbol'] ??
                                      'Unknown Asset';
                                  final String identifier =
                                      map['isin'] ??
                                      map['amfiCode'] ??
                                      map['symbol'] ??
                                      'N/A';
                                  final double quantity =
                                      (map['quantity'] ?? map['qty'] ?? 0.0)
                                          .toDouble();
                                  final double buyPrice =
                                      (map['avgBuyingPrice'] ??
                                              map['averagePrice'] ??
                                              map['buyPrice'] ??
                                              map['price'] ??
                                              0.0)
                                          .toDouble();
                                  final double currentPrice =
                                      (map['currentPrice'] ??
                                              (map['marketData'] != null
                                                  ? map['marketData']['marketPrice']
                                                  : null) ??
                                              (map['currentValue'] != null &&
                                                      quantity > 0
                                                  ? (map['currentValue'] /
                                                      quantity)
                                                  : null) ??
                                              map['avgBuyingPrice'] ??
                                              map['nav'] ??
                                              map['price'] ??
                                              0.0)
                                          .toDouble();
                                  final double totalValue =
                                      map['currentValue'] != null
                                      ? (map['currentValue'] as num).toDouble()
                                          : quantity * currentPrice;

                                  return DataRow(
                                    cells: [
                                      DataCell(
                                        Container(
                                          constraints: const BoxConstraints(
                                            maxWidth: 220,
                                          ),
                                          child: Text(
                                            assetName,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                              fontSize: 13,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ),
                                      DataCell(
                                        Text(
                                          identifier,
                                          style: const TextStyle(
                                              fontFamily: 'monospace',
                                              fontSize: 12,
                                            color: Colors.grey,
                                          ),
                                        ),
                                      ),
                                      DataCell(
                                        Text(quantity.toStringAsFixed(2)),
                                      ),
                                      DataCell(
                                        Text(
                                          currencyFormatter.format(buyPrice),
                                        ),
                                      ),
                                      DataCell(
                                        Text(
                                          currencyFormatter.format(
                                            currentPrice,
                                          ),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      DataCell(
                                        Text(
                                          currencyFormatter.format(totalValue),
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .primary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  );
                                }
                              }).toList(),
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

  Widget _buildResultStatCard(
    String label,
    String value,
    IconData icon,
    Color color,
  ) {
    return Expanded(
      child: GlassCard(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.08),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                        style: TextStyle(
                            fontSize: 10,
                            color: Colors.grey,
                            fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      value,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDownloadStepsDialog(
    BuildContext context,
    String broker,
    String docType,
  ) {
    String title = 'How to Download Document';
    String url = '';
    List<Widget> steps = [];

    if (broker == 'ZERODHA') {
      if (docType == 'STOCK_PORTFOLIO') {
        url = 'https://console.zerodha.com/portfolio/holdings';
        title = 'Download Zerodha Portfolio';
        steps = [
          _buildStep(
            1,
            'Log in to Zerodha Console and go to Portfolio > Holdings',
            imagePath: 'assets/images/holdings_step1.png',
          ),
          _buildStep(
            2,
              'Scroll down to the bottom of the page and click "Download: XLSX"',
            imagePath: 'assets/images/holdings_step2.png',
          ),
          _buildStep(3, 'Upload the downloaded file here'),
        ];
      } else if (docType == 'TRADE_FNO' || docType == 'TRADE_EQ') {
        url = 'https://console.zerodha.com/reports/tradebook';
        title = 'Download Zerodha Tradebook';
        String segment = docType == 'TRADE_FNO'
            ? 'Futures & Options'
            : 'Equity';
        steps = [
          _buildStep(
            1,
            'Go to Zerodha Console > Reports > Tradebook',
            imagePath: 'assets/images/step1.png',
          ),
          _buildStep(
            2,
            'Under the Segment dropdown, select "$segment"',
            imagePath: 'assets/images/step2.png',
          ),
          _buildStep(
            3,
              'Select your desired Date Range (e.g. current FY) and click the blue arrow (→) button',
            imagePath: 'assets/images/step3.png',
          ),
          _buildStep(
            4,
            'Scroll down to the results and click "Download: XLSX"',
            imagePath: 'assets/images/step4.png',
          ),
          _buildStep(5, 'Upload the downloaded file here'),
        ];
      }
    } else if (broker == 'GROWW') {
      if (docType == 'STOCK_PORTFOLIO') {
        url = 'https://groww.in/user/profile/report';
        title = 'Download Groww Stock Holdings';
        steps = [
          _buildStep(
            1,
              'Log in to Groww and click on your Profile picture at the top right',
            imagePath: 'assets/images/groww_step1.png',
          ),
          _buildStep(
            2,
            'Navigate to the "Holdings" section and select "Stocks - Holdings statement"',
          ),
          _buildStep(
            3,
            'Select the current date and click the "Download" button',
            imagePath: 'assets/images/groww_step2.png',
          ),
          _buildStep(4, 'Upload the downloaded file here'),
        ];
      } else {
        url = 'https://groww.in/user/profile/report';
        title = 'Download Groww Report';
        steps = [
          _buildStep(1, 'Go to Groww > Profile > Reports'),
          _buildStep(2, 'Download your Tax Report or P&L Report'),
          _buildStep(3, 'Upload the downloaded file here'),
        ];
      }
    } else if (broker == 'ANGEL_ONE') {
      if (docType == 'COMBINE_PORTFOLIO') {
        url = 'https://www.angelone.in/trade/reports/download-reports';
        title = 'Download Angel One Portfolio';
        steps = [
          _buildStep(
            1,
            'Log in to Angel One and go to your Profile section',
            imagePath: 'assets/images/angel_step1.png',
          ),
          _buildStep(
            2,
              'Under Reports, select Statements (or any option) to open the reports page',
            imagePath: 'assets/images/angel_step2.png',
          ),
          _buildStep(
            3,
            'Navigate to the "Download Reports" tab',
            imagePath: 'assets/images/angel_step3.png',
          ),
          _buildStep(
            4,
              'In the Others section, click "DOWNLOAD REPORT" for "Combined Holding Statement"',
            imagePath: 'assets/images/angel_step4.png',
          ),
          _buildStep(5, 'Upload the downloaded file here'),
        ];
      } else if (docType == 'TRADE_EQ') {
        url = 'https://www.angelone.in/trade/reports/download-reports';
        title = 'Download Angel One Trading History';
        steps = [
          _buildStep(
            1,
            'Log in to Angel One and go to your Profile section',
            imagePath: 'assets/images/angel_step1.png',
          ),
          _buildStep(
            2,
              'Under Reports, select Statements (or any option) to open the reports page',
            imagePath: 'assets/images/angel_step2.png',
          ),
          _buildStep(
            3,
            'Navigate to the "Download Reports" tab',
            imagePath: 'assets/images/angel_step3.png',
          ),
          _buildStep(
            4,
              'In the Stocks, SGBs, Bonds and FnO section, click "DOWNLOAD REPORT" for "DP Transaction and Holding Statement"',
            imagePath: 'assets/images/angel_trade_step4.png',
          ),
          _buildStep(5, 'Upload the downloaded file here'),
        ];
      } else {
        url = 'https://www.angelone.in/trade/reports/download-reports';
        title = 'Download Angel One Report';
        steps = [
          _buildStep(1, 'Go to Angel One > Reports > Download Reports'),
          _buildStep(2, 'Download your Portfolio or Trade History'),
          _buildStep(3, 'Upload the downloaded file here'),
        ];
      }
    } else if (broker == 'UPSTOX') {
      if (docType == 'STOCK_PORTFOLIO') {
        url = 'https://pro.upstox.com/';
        title = 'Download Upstox Portfolio';
        steps = [
          _buildStep(
            1,
            'Log in to Upstox Pro and go to Holdings, then click the three-dot menu (⋮) at the top right of the holdings table',
            imagePath: 'assets/images/upstox_step1.png',
          ),
          _buildStep(
            2,
            'Select "Stock holdings report" from the menu',
            imagePath: 'assets/images/upstox_step2.png',
          ),
          _buildStep(
            3,
            'On the Reports > Holding page, select a date if needed, then click the download icon at the top right',
            imagePath: 'assets/images/upstox_step3.png',
          ),
          _buildStep(
            4,
            'Choose "Download XLSX" from the format menu',
            imagePath: 'assets/images/upstox_step4.png',
          ),
          _buildStep(5, 'Upload the downloaded file here'),
        ];
      }
    } else if (broker == 'DHAN') {
      if (docType == 'PORTFOLIO_EQUITY' || docType == 'PORTFOLIO_ETF') {
        url = 'https://web.dhan.co/';
        title = 'Download Dhan Portfolio';
        steps = [
          _buildStep(
            1,
            'Log in to Dhan Web and click the profile icon at the top right',
            imagePath: 'assets/images/dhan_step1.png',
          ),
          _buildStep(
            2,
            'Select "My Profile on Dhan" from the menu',
            imagePath: 'assets/images/dhan_step2.png',
          ),
          _buildStep(
            3,
            'In Manage Account, click "Statements & Reports"',
            imagePath: 'assets/images/dhan_step3.png',
          ),
          _buildStep(
            4,
            'Under "General Statement for:", select "Holding Summary"',
            imagePath: 'assets/images/dhan_step4.png',
          ),
          _buildStep(
            5,
            'Choose the date and click "Email Holding Summary", then download the attachment from your registered email',
            imagePath: 'assets/images/dhan_step5.png',
          ),
          _buildStep(6, 'Upload the downloaded file here'),
        ];
      }
    }

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        content: SizedBox(
          width: 700,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ...steps,
                const SizedBox(height: 24),
                Center(
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      final uri = Uri.parse(url);
                      if (await canLaunchUrl(uri)) {
                        await launchUrl(uri);
                      }
                    },
                    icon: const Icon(Icons.open_in_new, size: 18),
                    label: Text('Open ${_brokerDownloadLabel(broker)}'),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                    ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  String _brokerDownloadLabel(String broker) {
    switch (broker) {
      case 'ZERODHA':
        return 'Zerodha Console';
      case 'ANGEL_ONE':
        return 'Angel One';
      case 'UPSTOX':
        return 'Upstox';
      case 'DHAN':
        return 'Dhan';
      case 'GROWW':
        return 'Groww';
      default:
        return broker;
    }
  }

  Widget _buildStep(int stepNumber, String text, {String? imagePath}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Text(
              stepNumber.toString(),
              style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 4.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(text, style: const TextStyle(fontSize: 14)),
                  if (imagePath != null) ...[
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        constraints: const BoxConstraints(maxHeight: 280),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: Colors.grey.withOpacity(0.3),
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Image.asset(
                          imagePath,
                          package: 'am_doc_intelligence_ui',
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Dashed rounded rect for the import drop zone (design-system accent color).
class _DashedRRectPainter extends CustomPainter {
  _DashedRRectPainter({
    required this.color,
    required this.strokeWidth,
    required this.radius,
  });

  final Color color;
  final double strokeWidth;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        strokeWidth / 2,
        strokeWidth / 2,
        size.width - strokeWidth,
        size.height - strokeWidth,
      ),
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);
    const dash = 6.0;
    const gap = 4.0;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = (distance + dash).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRRectPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.radius != radius;
}
