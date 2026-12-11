import 'package:flutter/foundation.dart';

/// Cross-module signal: holdings were imported / synced — reload portfolio UIs.
///
/// Doc-intel and Gmail sync call [notifyImported]; Portfolio / Trade / Dashboard
/// listen and refetch without requiring a full page refresh.
class PortfolioDataRefresh extends ChangeNotifier {
  PortfolioDataRefresh._();
  static final PortfolioDataRefresh instance = PortfolioDataRefresh._();

  int _generation = 0;
  String? _lastPortfolioId;
  bool _importActive = false;
  String _importStage = '';
  String _importMessage = '';
  DateTime? _importStartedAt;
  DateTime? _importFinishedAt;
  int _completedPortfolios = 0;
  int _expectedPortfolios = 0;
  String? _activeImportId;

  final Set<String> _deletedFamilyMemberIds = <String>{};
  int _deleteRevision = 0;

  int get generation => _generation;
  String? get lastPortfolioId => _lastPortfolioId;
  bool get importActive => _importActive;
  String get importStage => _importStage;
  String get importMessage => _importMessage;
  DateTime? get importStartedAt => _importStartedAt;
  DateTime? get importFinishedAt => _importFinishedAt;
  int get completedPortfolios => _completedPortfolios;
  int get expectedPortfolios => _expectedPortfolios;
  String? get activeImportId => _activeImportId;
  Set<String> get deletedFamilyMemberIds =>
      Set.unmodifiable(_deletedFamilyMemberIds);
  int get deleteRevision => _deleteRevision;

  void beginImport({required String message, DateTime? startedAt}) {
    _importActive = true;
    _importStage = 'PARSING';
    _importMessage = message;
    _importStartedAt = startedAt ?? DateTime.now();
    _importFinishedAt = null;
    _completedPortfolios = 0;
    _expectedPortfolios = 0;
    _activeImportId = null;
    notifyListeners();
  }

  void updateImport({
    required String stage,
    required String message,
    String? importId,
    int? completedPortfolios,
    int? expectedPortfolios,
  }) {
    _importActive = true;
    _importStage = stage;
    _importMessage = message;
    _activeImportId = importId ?? _activeImportId;
    _completedPortfolios = completedPortfolios ?? _completedPortfolios;
    _expectedPortfolios = expectedPortfolios ?? _expectedPortfolios;
    _importStartedAt ??= DateTime.now();
    notifyListeners();
  }

  void finishImport({required String message, String? portfolioId}) {
    _importActive = false;
    _importStage = 'HOLDINGS_READY';
    _importFinishedAt = DateTime.now();
    _importMessage = message;
    _generation++;
    _lastPortfolioId = portfolioId;
    notifyListeners();
  }

  void failImport({required String message}) {
    _importActive = false;
    _importStage = 'FAILED';
    _importMessage = message;
    notifyListeners();
  }

  void clearImport() {
    _importActive = false;
    _importStage = '';
    _importMessage = '';
    _importStartedAt = null;
    _importFinishedAt = null;
    _activeImportId = null;
    _deletedFamilyMemberIds.clear();
    notifyListeners();
  }

  void notifyImported({String? portfolioId}) {
    _lastPortfolioId = portfolioId;
    _generation++;
    notifyListeners();
  }

  void markFamilyMemberDeleting(String familyMemberId) {
    final id = familyMemberId.trim();
    if (id.isEmpty) return;
    if (_deletedFamilyMemberIds.add(id)) {
      _deleteRevision++;
      notifyListeners();
    }
  }

  void unmarkFamilyMemberDeleting(String familyMemberId) {
    final id = familyMemberId.trim();
    if (_deletedFamilyMemberIds.remove(id)) {
      _deleteRevision++;
      notifyListeners();
    }
  }

  void finishFamilyMemberDelete(String familyMemberId) {
    _generation++;
    notifyListeners();
  }
}
