dynamic _envelope(dynamic raw) {
  if (raw is Map && raw['data'] != null) return raw['data'];
  return raw;
}

/// Optional derivative identity carried alongside the stable OMS order fields.
/// Keeping it nullable preserves the existing equity order contract.
class PaperOrderContract {
  const PaperOrderContract.option({
    this.instrumentKey,
    this.initialPrice = 0,
    this.initialChange = 0,
    this.initialChangePercent = 0,
    this.underlyingLtp = 0,
    required this.underlying,
    required this.expiry,
    required this.strike,
    required this.optionType,
    this.lotSize = 1,
  })  : instrumentType = 'OPTION',
        future = null;

  const PaperOrderContract.future({
    this.instrumentKey,
    this.initialPrice = 0,
    this.underlyingLtp = 0,
    required this.underlying,
    required this.expiry,
    this.lotSize = 1,
  })  : instrumentType = 'FUTURE',
        initialChange = 0,
        initialChangePercent = 0,
        optionType = null,
        strike = null,
        future = true;

  final String instrumentType;
  final String? instrumentKey;
  final double initialPrice;
  final double initialChange;
  final double initialChangePercent;
  final double underlyingLtp;
  final String underlying;
  final String expiry;
  final String? strike;
  final String? optionType;
  final int lotSize;
  final bool? future;

  Map<String, dynamic> toOrderFields() {
    if (instrumentType == 'OPTION') {
      return {
        'instrumentType': 'OPTION',
        'option': {
          'instrumentKey': instrumentKey,
          'underlying': underlying,
          'expiry': expiry,
          'strike': strike,
          'optionType': optionType,
          'lotSize': lotSize,
        },
      };
    }
    return {
      'instrumentType': 'FUTURE',
      'future': {
        'instrumentKey': instrumentKey,
        'underlying': underlying,
        'expiry': expiry,
        'lotSize': lotSize,
      },
    };
  }
}

class OmsWallet {
  const OmsWallet({
    required this.walletId,
    required this.kind,
    required this.currency,
    required this.available,
    required this.reserved,
    required this.portfolioId,
    required this.portfolioUuid,
  });

  factory OmsWallet.fromJson(Map<String, dynamic> json) => OmsWallet(
        walletId: json['walletId'] as String,
        kind: json['kind'] as String? ?? 'PAPER',
        currency: json['currency'] as String? ?? 'INR',
        available: '${json['available'] ?? '0'}',
        reserved: '${json['reserved'] ?? '0'}',
        portfolioId: json['portfolioId'] as String? ?? '',
        portfolioUuid: json['portfolioUuid'] as String? ?? '',
      );

  factory OmsWallet.fromEnvelope(dynamic raw) =>
      OmsWallet.fromJson(Map<String, dynamic>.from(_envelope(raw) as Map));

  final String walletId;
  final String kind;
  final String currency;
  final String available;
  final String reserved;
  final String portfolioId;
  final String portfolioUuid;

  bool get isPaper => kind == 'PAPER';

  static List<OmsWallet> listFromEnvelope(dynamic raw) {
    final data = _envelope(raw);
    final items = data is Map ? data['items'] : data;
    if (items is! List) return const [];
    return items
        .map((e) => OmsWallet.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }
}

class OmsOrder {
  const OmsOrder({
    required this.orderId,
    required this.walletId,
    required this.symbol,
    required this.side,
    required this.orderType,
    required this.quantity,
    required this.status,
    this.fillPrice,
    this.filledQuantity,
    this.rejectReason,
    this.limitPrice,
    this.triggerPrice,
    this.targetPrice,
    this.stopLoss,
    this.trailJump,
    this.available,
    this.reserved,
    this.createdAt,
    this.updatedAt,
    this.instrumentType,
    this.option,
    this.future,
  });

  factory OmsOrder.fromJson(Map<String, dynamic> json) {
    final snap = json['walletSnapshot'];
    return OmsOrder(
      orderId: json['orderId'] as String,
      walletId: json['walletId'] as String,
      symbol: json['symbol'] as String? ?? '',
      side: (json['side'] as String? ?? '').toUpperCase(),
      orderType: (json['orderType'] as String? ?? 'MARKET').toUpperCase(),
      quantity: '${json['quantity'] ?? ''}',
      status: (json['status'] as String? ?? '').toUpperCase(),
      fillPrice: json['fillPrice']?.toString(),
      filledQuantity: json['filledQuantity']?.toString(),
      rejectReason: json['rejectReason'] as String?,
      limitPrice: json['limitPrice']?.toString(),
      triggerPrice: json['triggerPrice']?.toString(),
      targetPrice: json['targetPrice']?.toString(),
      stopLoss: json['stopLoss']?.toString(),
      trailJump: json['trailJump']?.toString(),
      available: snap is Map ? '${snap['available'] ?? ''}' : null,
      reserved: snap is Map ? '${snap['reserved'] ?? ''}' : null,
      createdAt: parseOmsDateTime(json['createdAt'] ?? json['created_at']),
      updatedAt: parseOmsDateTime(json['updatedAt'] ?? json['updated_at']),
      instrumentType: json['instrumentType'] as String?,
      option: json['option'] is Map
          ? Map<String, dynamic>.from(json['option'] as Map)
          : null,
      future: json['future'] is Map
          ? Map<String, dynamic>.from(json['future'] as Map)
          : null,
    );
  }

  factory OmsOrder.fromEnvelope(dynamic raw) =>
      OmsOrder.fromJson(Map<String, dynamic>.from(_envelope(raw) as Map));

  final String orderId;
  final String walletId;
  final String symbol;
  final String side;
  final String orderType;
  final String quantity;
  final String status;
  final String? fillPrice;
  final String? filledQuantity;
  final String? rejectReason;
  final String? limitPrice;
  final String? triggerPrice;
  final String? targetPrice;
  final String? stopLoss;
  final String? trailJump;
  final String? available;
  final String? reserved;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? instrumentType;
  final Map<String, dynamic>? option;
  final Map<String, dynamic>? future;

  bool get isFilled => status == 'FILLED';
  bool get isRejected => status == 'REJECTED';
  bool get isCancelled => status == 'CANCELLED';
  bool get isWorking => status == 'ACCEPTED';

  /// UI label: ACCEPTED → OPEN (matches order.png).
  String get displayStatus {
    if (isWorking) return 'OPEN';
    return status;
  }

  /// Local calendar day for "today's orders". Naive OMS timestamps are UTC.
  bool get isCreatedToday {
    // Missing stamp (optimistic create) — keep visible in today's book.
    if (createdAt == null) return true;
    final d = createdAt!.toLocal();
    final now = DateTime.now();
    return d.year == now.year && d.month == now.month && d.day == now.day;
  }

  /// Prefer local wall-clock for the Time column.
  DateTime? get createdAtLocal => createdAt?.toLocal();

  double get quantityAsDouble => double.tryParse(quantity) ?? 0;
  double get filledQuantityAsDouble {
    if (filledQuantity == null || filledQuantity!.isEmpty) {
      return isFilled ? quantityAsDouble : 0;
    }
    return double.tryParse(filledQuantity!) ?? 0;
  }

  double get fillPriceAsDouble => double.tryParse(fillPrice ?? '') ?? 0;
  double get limitPriceAsDouble => double.tryParse(limitPrice ?? '') ?? 0;
  double get triggerPriceAsDouble => double.tryParse(triggerPrice ?? '') ?? 0;

  /// Price for table: fill if filled, else limit/trigger.
  double get displayPrice {
    if (isFilled && fillPriceAsDouble > 0) return fillPriceAsDouble;
    if (limitPriceAsDouble > 0) return limitPriceAsDouble;
    if (triggerPriceAsDouble > 0) return triggerPriceAsDouble;
    return 0;
  }

  String get qtyDisplayLabel {
    final q = quantityAsDouble;
    final qStr =
        q == q.roundToDouble() ? q.toStringAsFixed(0) : q.toStringAsFixed(2);
    if (isWorking || isRejected || isCancelled) {
      final f = filledQuantityAsDouble;
      final fStr =
          f == f.roundToDouble() ? f.toStringAsFixed(0) : f.toStringAsFixed(2);
      return '$fStr / $qStr';
    }
    final f = filledQuantityAsDouble > 0 ? filledQuantityAsDouble : q;
    return f == f.roundToDouble() ? f.toStringAsFixed(0) : f.toStringAsFixed(2);
  }

  static List<OmsOrder> listFromEnvelope(dynamic raw) {
    final data = _envelope(raw);
    final items = data is Map ? data['items'] : data;
    if (items is! List) return const [];
    return items
        .map((e) => OmsOrder.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }
}

class OmsPosition {
  const OmsPosition({
    required this.walletId,
    required this.symbol,
    required this.qty,
    this.instrumentType,
    this.option,
    this.future,
  });

  factory OmsPosition.fromJson(Map<String, dynamic> json) => OmsPosition(
        walletId: json['walletId'] as String? ?? '',
        symbol: json['symbol'] as String? ?? '',
        qty: '${json['qty'] ?? '0'}',
        instrumentType: json['instrumentType'] as String?,
        option: json['option'] is Map
            ? Map<String, dynamic>.from(json['option'] as Map)
            : null,
        future: json['future'] is Map
            ? Map<String, dynamic>.from(json['future'] as Map)
            : null,
      );

  final String walletId;
  final String symbol;
  final String qty;
  final String? instrumentType;
  final Map<String, dynamic>? option;
  final Map<String, dynamic>? future;

  static List<OmsPosition> listFromEnvelope(dynamic raw) {
    final data = _envelope(raw);
    final items = data is Map ? data['items'] : data;
    if (items is! List) return const [];
    return items
        .map((e) => OmsPosition.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }
}

/// OMS stores UTC; naive ISO strings must not be treated as local (breaks IST "today").
DateTime? parseOmsDateTime(Object? raw) {
  if (raw == null) return null;
  if (raw is DateTime) {
    return raw.isUtc
        ? raw
        : DateTime.utc(
            raw.year,
            raw.month,
            raw.day,
            raw.hour,
            raw.minute,
            raw.second,
            raw.millisecond,
            raw.microsecond,
          );
  }
  final s = raw.toString().trim();
  if (s.isEmpty) return null;
  final parsed = DateTime.tryParse(s);
  if (parsed == null) return null;
  if (parsed.isUtc) return parsed;
  // No offset in string → API meant UTC.
  return DateTime.utc(
    parsed.year,
    parsed.month,
    parsed.day,
    parsed.hour,
    parsed.minute,
    parsed.second,
    parsed.millisecond,
    parsed.microsecond,
  );
}

String omsRejectMessage(String? code) {
  switch (code) {
    case 'INSUFFICIENT_CASH':
      return 'Not enough virtual cash for this order.';
    case 'INSUFFICIENT_QTY':
      return 'Not enough paper quantity to sell.';
    case 'LTP_UNAVAILABLE':
      return 'Live price unavailable — order was not filled.';
    case 'MARKET_CLOSED':
      return 'Market closed — order was not filled.';
    case 'MARKET_PREOPEN':
      return 'Market pre-open — market orders not accepted yet.';
    case 'AMO_NOT_SUPPORTED':
      return 'After-market orders are not supported yet.';
    case 'PRODUCT_NOT_SUPPORTED':
      return 'This product mode is not supported for paper.';
    case 'OPTIONS_NOT_ENABLED':
      return 'Options are not enabled yet.';
    case 'OPTION_CONTRACT_REQUIRED':
      return 'Select a valid option contract before placing the order.';
    case 'FUTURE_CONTRACT_REQUIRED':
      return 'Select a valid futures contract before placing the order.';
    case 'LIVE_NOT_ENABLED':
      return 'Live broker orders are not enabled.';
    case 'VALIDATION':
      return 'Check price / quantity fields.';
    case 'INVALID_EDIT':
      return 'This order edit is invalid.';
    case 'INVALID_PRICE':
      return 'Enter a valid positive limit price.';
    case 'INVALID_QUANTITY':
      return 'Enter a valid whole-number quantity.';
    case 'ORDER_NOT_EDITABLE':
      return 'This order can no longer be edited.';
    case 'CONFLICT':
      return 'The order changed. Refresh and try again.';
    case 'IDEMPOTENCY_CONFLICT':
      return 'This edit request was already used with different values.';
    case 'JOURNAL_UNAVAILABLE':
      return 'Trade journal unavailable — try again shortly.';
    case 'SERVICE_UNAVAILABLE':
    case '503':
      return 'Paper trading service temporarily unavailable (503). Retry in a moment.';
    case '502':
      return 'Paper trading gateway error (502). Retry in a moment.';
    default:
      return code == null || code.isEmpty ? 'Order rejected.' : code;
  }
}

String? omsErrorCode(Object error) {
  try {
    final dynamic err = error;
    final status = err.statusCode ?? err.status;
    if (status == 503) return '503';
    if (status == 502) return '502';
    final data = err.data;
    if (data is Map) {
      final code = (data['error_code'] ?? data['errorCode'])?.toString();
      if (code != null && code.isNotEmpty) return code;
      final detail = data['detail'];
      if (detail is Map) {
        final nested =
            (detail['error_code'] ?? detail['errorCode'])?.toString();
        if (nested != null && nested.isNotEmpty) return nested;
      }
    }
    final msg = err.toString();
    if (msg.contains('503')) return '503';
    if (msg.contains('502')) return '502';
  } catch (_) {}
  return null;
}
