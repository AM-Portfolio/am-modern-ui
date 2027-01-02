import 'package:am_common/core/config/config_service.dart';
import 'package:am_common/core/di/network_providers.dart';
import 'package:am_library/am_library.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Minimal read-only snapshot of the signed-in user's OMS paper wallet.
class DashboardPaperWallet {
  const DashboardPaperWallet({
    required this.walletId,
    required this.currency,
    required this.available,
    required this.reserved,
    required this.portfolioId,
    required this.portfolioUuid,
  });

  factory DashboardPaperWallet.fromJson(Map<String, dynamic> json) {
    return DashboardPaperWallet(
      walletId: json['walletId']?.toString() ?? '',
      currency: json['currency']?.toString() ?? 'INR',
      available: json['available']?.toString() ?? '0',
      reserved: json['reserved']?.toString() ?? '0',
      portfolioId: json['portfolioId']?.toString() ?? '',
      portfolioUuid: json['portfolioUuid']?.toString() ?? '',
    );
  }

  final String walletId;
  final String currency;
  final String available;
  final String reserved;
  final String portfolioId;
  final String portfolioUuid;

  double get availableValue => double.tryParse(available) ?? 0;
  double get reservedValue => double.tryParse(reserved) ?? 0;

  /// Preferred portfolio identifier for dashboard dropdown selection.
  String get selectorPortfolioId {
    if (portfolioId.isNotEmpty) return portfolioId;
    if (portfolioUuid.isNotEmpty) return portfolioUuid;
    return 'paper';
  }
}

/// Minimal read-only snapshot of an open OMS paper position.
class DashboardPaperPosition {
  const DashboardPaperPosition({
    required this.walletId,
    required this.symbol,
    required this.qty,
    required this.avgPrice,
    required this.blockedMargin,
    required this.realizedPnl,
    this.instrumentType,
  });

  factory DashboardPaperPosition.fromJson(Map<String, dynamic> json) {
    return DashboardPaperPosition(
      walletId: json['walletId']?.toString() ?? '',
      symbol: json['symbol']?.toString() ?? '',
      qty: json['qty']?.toString() ?? '0',
      avgPrice: json['avgPrice']?.toString() ?? '0',
      blockedMargin: json['blockedMargin']?.toString() ?? '0',
      realizedPnl: json['realizedPnl']?.toString() ?? '0',
      instrumentType: json['instrumentType']?.toString(),
    );
  }

  final String walletId;
  final String symbol;
  final String qty;
  final String avgPrice;
  final String blockedMargin;
  final String realizedPnl;
  final String? instrumentType;

  double get qtyValue => double.tryParse(qty) ?? 0;
  double get avgPriceValue => double.tryParse(avgPrice) ?? 0;
  double get blockedMarginValue => double.tryParse(blockedMargin) ?? 0;
  double get realizedPnlValue => double.tryParse(realizedPnl) ?? 0;
  double get investedValue => qtyValue.abs() * avgPriceValue;
  bool get isOpen => qtyValue != 0;
}

List<DashboardPaperPosition> _parsePaperPositionsEnvelope(dynamic raw) {
  final inner = raw is Map && raw['data'] != null ? raw['data'] : raw;
  final items = inner is Map ? inner['items'] : inner;
  if (items is! List) return const [];
  return items
      .whereType<Map>()
      .map(
        (item) =>
            DashboardPaperPosition.fromJson(Map<String, dynamic>.from(item)),
      )
      .where((p) => p.isOpen)
      .toList();
}

/// Returns true when the dashboard portfolio selector points at the user's
/// paper trading wallet rather than an `am-portfolio` book.
bool isPaperDashboardSelection({
  required String? selectedPortfolioId,
  DashboardPaperWallet? paperWallet,
  Iterable<String> paperPortfolioIds = const [],
}) {
  final id = selectedPortfolioId?.trim();
  if (id == null || id.isEmpty || id == 'all') return false;
  if (id.toLowerCase() == 'paper') return true;
  if (paperWallet != null) {
    if (id == paperWallet.selectorPortfolioId) return true;
    if (paperWallet.portfolioId.isNotEmpty && id == paperWallet.portfolioId) {
      return true;
    }
    if (paperWallet.portfolioUuid.isNotEmpty &&
        id == paperWallet.portfolioUuid) {
      return true;
    }
  }
  return paperPortfolioIds.contains(id);
}

List<DashboardPaperWallet> _parsePaperWalletsEnvelope(dynamic raw) {
  final inner = raw is Map && raw['data'] != null ? raw['data'] : raw;
  final items = inner is Map ? inner['items'] : inner;
  if (items is! List) return const [];
  return items
      .whereType<Map>()
      .map((item) => DashboardPaperWallet.fromJson(Map<String, dynamic>.from(item)))
      .toList();
}

/// Fetches the user's primary `PAPER` wallet from OMS without depending on
/// `am_paper_ui`. Soft-fails to `null` when OMS is unconfigured, offline, or
/// the user has not enabled paper trading yet.
final dashboardPaperWalletProvider =
    FutureProvider<DashboardPaperWallet?>((ref) async {
  final config = ConfigService.config.api.oms;
  if (config == null || config.baseUrl.isEmpty) return null;

  try {
    final client = await ref.watch(omsApiClientProvider.future);
    final base = config.baseUrl.endsWith('/')
        ? config.baseUrl.substring(0, config.baseUrl.length - 1)
        : config.baseUrl;
    final path = config.walletsResource.startsWith('/')
        ? config.walletsResource
        : '/${config.walletsResource}';
    final wallets = await client.get<List<DashboardPaperWallet>>(
      '$base$path',
      queryParams: const {'kind': 'PAPER'},
      parser: _parsePaperWalletsEnvelope,
    );
    if (wallets.isEmpty) return null;
    return wallets.first;
  } catch (e, st) {
    AppLogger.warning(
      'dashboardPaperWalletProvider failed; hiding live paper balance',
      error: e,
      stackTrace: st,
      tag: 'Dashboard',
    );
    return null;
  }
});

/// Fetches open paper positions for [walletId] from OMS without depending on
/// `am_paper_ui`. Soft-fails to `[]` when OMS is unconfigured or offline.
final dashboardPaperPositionsProvider = FutureProvider.autoDispose
    .family<List<DashboardPaperPosition>, String>((ref, walletId) async {
  if (walletId.trim().isEmpty) return const [];
  final config = ConfigService.config.api.oms;
  if (config == null || config.baseUrl.isEmpty) return const [];

  try {
    final client = await ref.watch(omsApiClientProvider.future);
    final base = config.baseUrl.endsWith('/')
        ? config.baseUrl.substring(0, config.baseUrl.length - 1)
        : config.baseUrl;
    final path = config.walletsResource.startsWith('/')
        ? config.walletsResource
        : '/${config.walletsResource}';
    return await client.get<List<DashboardPaperPosition>>(
      '$base$path/$walletId/positions',
      parser: _parsePaperPositionsEnvelope,
    );
  } catch (e, st) {
    AppLogger.warning(
      'dashboardPaperPositionsProvider failed; returning empty positions',
      error: e,
      stackTrace: st,
      tag: 'Dashboard',
    );
    return const [];
  }
});

final NumberFormat _inrWhole = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 0,
);

/// Formats paper wallet cash in Indian Rupees. Uses compact Cr/L notation when
/// [compact] is true and the value is large enough to benefit from it.
String formatPaperWalletCash(double amount, {bool compact = false}) {
  if (compact) {
    final abs = amount.abs();
    final sign = amount < 0 ? '-' : '';
    if (abs >= 1e7) {
      final cr = abs / 1e7;
      return '$sign₹${cr.toStringAsFixed(cr >= 10 ? 1 : 2)}Cr';
    }
    if (abs >= 1e5) {
      final l = abs / 1e5;
      return '$sign₹${l.toStringAsFixed(l >= 10 ? 1 : 2)}L';
    }
    if (abs >= 1e3) {
      final k = abs / 1e3;
      return '$sign₹${k.toStringAsFixed(k >= 10 ? 0 : 1)}K';
    }
  }
  return _inrWhole.format(amount);
}
