import 'dart:math' as math;
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:am_market_common/models/market_data.dart';
import 'package:am_market_common/providers/market_provider.dart';
import 'index_card.dart';

class PinnedIndicesGrid extends StatelessWidget {
  final List<StockIndicesMarketData> indices;
  final String selectedIndexSymbol;
  final ValueChanged<StockIndicesMarketData> onIndexSelected;

  const PinnedIndicesGrid({
    required this.indices,
    required this.selectedIndexSymbol,
    required this.onIndexSelected,
    super.key,
  });

  static const double mobileCardWidth = 148;
  static const double mobileCardHeight = 68;
  static const double mobileSeparator = 8;

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 768;

    final roster = uniqueIndices(indices);
    return LayoutBuilder(
      builder: (context, constraints) => _IndicesStrip(
        indices: isMobile ? roster.take(12).toList() : roster,
        desktop: !isMobile,
        cardWidth: isMobile
            ? mobileCardWidth
            : ((constraints.maxWidth - 50) / 6)
                .clamp(172.0, double.infinity)
                .toDouble(),
        selectedIndexSymbol: selectedIndexSymbol,
        onIndexSelected: onIndexSelected,
      ),
    );
  }

  static List<StockIndicesMarketData> uniqueIndices(
      Iterable<StockIndicesMarketData> indices) {
    final seen = <String>{};
    return indices.where((item) {
      final symbol = item.indexSymbol.trim().toUpperCase();
      return symbol.isNotEmpty && seen.add(symbol);
    }).toList();
  }
}

/// Full-width horizontal indices with slow continuous LTR marquee.
class _IndicesStrip extends StatefulWidget {
  const _IndicesStrip({
    required this.indices,
    required this.desktop,
    required this.cardWidth,
    required this.selectedIndexSymbol,
    required this.onIndexSelected,
  });

  final List<StockIndicesMarketData> indices;
  final bool desktop;
  final double cardWidth;
  final String selectedIndexSymbol;
  final ValueChanged<StockIndicesMarketData> onIndexSelected;

  @override
  State<_IndicesStrip> createState() => _IndicesStripState();
}

class _IndicesStripState extends State<_IndicesStrip>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const double _speedPxPerSec = 14;
  static const Duration _resumeIdle = Duration(seconds: 2);
  static const double _minExtentForAutoScroll = 8;

  final ScrollController _controller = ScrollController();
  Timer? _resumeTimer;
  Timer? _sparklineTimer;
  Ticker? _ticker;
  Duration _lastElapsed = Duration.zero;
  bool _paused = false;
  bool _focused = false;
  bool _appVisible = true;
  bool _surfaceActive = true;
  bool _autoScrolling = false;
  bool _marqueeEnabled = false;
  MarketProvider? _marketProvider;
  String? _lastSparklineRange;
  List<String> _lastSparklineSymbols = const [];

  int get _baseCount => widget.indices.length;

  double get _separator =>
      widget.desktop ? 10 : PinnedIndicesGrid.mobileSeparator;
  double get _cardHeight =>
      widget.desktop ? 72 : PinnedIndicesGrid.mobileCardHeight;
  double get _itemExtent => widget.cardWidth + _separator;

  double get _halfExtent => _baseCount * _itemExtent;

  bool get _reduceMotion => MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.addListener(_scheduleVisibleSparklines);
    _ticker = createTicker(_onTick);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _evaluateMarquee();
      _warmSparklines();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _surfaceActive = TickerMode.valuesOf(context).enabled;
    if (!_surfaceActive) _stopTicker();
    final provider = context.read<MarketProvider>();
    if (!identical(_marketProvider, provider)) {
      _marketProvider?.removeListener(_onMarketProviderChanged);
      _marketProvider = provider;
      _marketProvider?.addListener(_onMarketProviderChanged);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _evaluateMarquee();
      _warmSparklines();
    });
  }

  void _onMarketProviderChanged() {
    final range = _marketProvider?.selectedIndicesTimeframe;
    if (range == null || range == _lastSparklineRange) return;
    _warmSparklines();
  }

  @override
  void didUpdateWidget(covariant _IndicesStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cardWidth != widget.cardWidth ||
        oldWidget.desktop != widget.desktop ||
        !listEquals(oldWidget.indices.map((item) => item.indexSymbol).toList(),
            widget.indices.map((item) => item.indexSymbol).toList())) {
      final oldExtent = oldWidget.cardWidth +
          (oldWidget.desktop ? 10 : PinnedIndicesGrid.mobileSeparator);
      final oldPosition =
          _controller.hasClients ? _controller.offset / oldExtent : 0.0;
      final anchor = oldWidget.indices.isEmpty
          ? null
          : oldWidget.indices[oldPosition.floor() % oldWidget.indices.length]
              .indexSymbol;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final index =
            widget.indices.indexWhere((item) => item.indexSymbol == anchor);
        if (index >= 0 && _controller.hasClients) {
          final offset = (index + oldPosition % 1) * _itemExtent;
          _controller
              .jumpTo(offset.clamp(0.0, _controller.position.maxScrollExtent));
        }
        _evaluateMarquee();
        _warmSparklines();
      });
    }
  }

  void _warmSparklines() {
    // Mobile cards intentionally omit sparklines; avoid fetching data that is
    // not rendered and keep the strip responsive to the user's horizontal drag.
    if (!widget.desktop ||
        !mounted ||
        !_surfaceActive ||
        !_appVisible ||
        widget.indices.isEmpty) {
      return;
    }
    final provider = context.read<MarketProvider>();
    final first = widget.desktop && _controller.hasClients
        ? (_controller.offset / _itemExtent).floor()
        : 0;
    final count = widget.desktop && _controller.hasClients
        ? (_controller.position.viewportDimension / _itemExtent).ceil() + 2
        : _baseCount;
    final symbols = <String>{
      for (var i = first; i < first + count; i++)
        if (_marqueeEnabled || i < _baseCount)
          widget.indices[i % _baseCount].indexSymbol,
    }.toList();
    final range = provider.selectedIndicesTimeframe;
    if (range == _lastSparklineRange &&
        listEquals(symbols, _lastSparklineSymbols)) {
      return;
    }
    _lastSparklineRange = range;
    _lastSparklineSymbols = symbols;
    unawaited(provider.ensureIndexSparklines(symbols, range: range));
  }

  void _scheduleVisibleSparklines() {
    if (!widget.desktop || (_sparklineTimer?.isActive ?? false)) return;
    _sparklineTimer = Timer(const Duration(milliseconds: 180), _warmSparklines);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appVisible = state == AppLifecycleState.resumed;
    if (_appVisible) {
      _scheduleVisibleSparklines();
      _scheduleResume();
    } else {
      _stopTicker();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _marketProvider?.removeListener(_onMarketProviderChanged);
    _resumeTimer?.cancel();
    _sparklineTimer?.cancel();
    _ticker?.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _evaluateMarquee() {
    if (!mounted) return;
    // The cards are horizontally scrollable on every surface. Keep the
    // marquee independent from sparkline loading: mobile hides sparklines but
    // still needs the same rolling index strip as web.
    if (_reduceMotion ||
        _baseCount == 0 ||
        !_controller.hasClients) {
      _stopTicker();
      if (_marqueeEnabled) {
        _marqueeEnabled = false;
        setState(() {});
      }
      return;
    }
    // Overflow means we should loop with a duplicated list.
    final max =
        _halfExtent - _separator - _controller.position.viewportDimension;
    final shouldEnable = max > _minExtentForAutoScroll;
    if (shouldEnable == _marqueeEnabled) {
      if (_marqueeEnabled && !_paused) {
        _startTicker();
      }
      return;
    }
    _stopTicker();
    _marqueeEnabled = shouldEnable;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _paused || !_marqueeEnabled) return;
      _startTicker();
    });
  }

  void _startTicker() {
    if (!_appVisible ||
        !_surfaceActive ||
        _focused ||
        _ticker == null ||
        _ticker!.isActive) {
      return;
    }
    _lastElapsed = Duration.zero;
    _ticker!.start();
  }

  void _stopTicker() {
    if (_ticker == null || !_ticker!.isActive) return;
    _ticker!.stop();
    _lastElapsed = Duration.zero;
  }

  void _onTick(Duration elapsed) {
    if (!mounted || _paused || !_marqueeEnabled) return;
    if (!_controller.hasClients) return;

    final dt = _lastElapsed == Duration.zero
        ? 0.0
        : (elapsed - _lastElapsed).inMicroseconds / 1e6;
    _lastElapsed = elapsed;
    if (dt <= 0 || dt > 0.1) return;

    final half = _halfExtent;
    if (half <= 0) return;

    var next = _controller.offset + _speedPxPerSec * dt;
    if (next >= half) {
      next -= half;
    }
    _autoScrolling = true;
    try {
      _controller.jumpTo(next.clamp(0.0, _controller.position.maxScrollExtent));
    } finally {
      _autoScrolling = false;
    }
  }

  void _pauseInteraction() {
    _paused = true;
    _resumeTimer?.cancel();
    _stopTicker();
  }

  void _scheduleResume() {
    _resumeTimer?.cancel();
    _resumeTimer = Timer(_resumeIdle, () {
      if (!mounted) return;
      _paused = false;
      if (_marqueeEnabled) _startTicker();
    });
  }

  void _onIndexTap(StockIndicesMarketData data) {
    _pauseInteraction();
    _scheduleResume();
    widget.onIndexSelected(data);
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (_autoScrolling) return false;
    if (notification is ScrollStartNotification &&
        (widget.desktop || notification.dragDetails != null)) {
      _pauseInteraction();
    } else if (notification is ScrollEndNotification) {
      // Mobile drag-start pauses the ticker too; resume after the same idle
      // window as desktop so the marquee cannot remain permanently stopped.
      _scheduleResume();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final base = widget.indices;
    if (base.isEmpty) {
      return SizedBox(height: _cardHeight);
    }

    final useLoop = _marqueeEnabled && !_reduceMotion;
    final display = useLoop ? [...base, ...base] : base;

    final strip = SizedBox(
      height: _cardHeight,
      child: Listener(
        onPointerDown: (_) => _pauseInteraction(),
        onPointerUp: (_) => _scheduleResume(),
        onPointerCancel: (_) => _scheduleResume(),
        child: NotificationListener<ScrollMetricsNotification>(
          onNotification: (_) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _evaluateMarquee();
              _warmSparklines();
            });
            return false;
          },
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScrollNotification,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final contentWidth = (_baseCount * widget.cardWidth) +
                    (math.max(0, _baseCount - 1) * _separator);
                final centerInset =
                    !widget.desktop && contentWidth < constraints.maxWidth
                        ? (constraints.maxWidth - contentWidth) / 2
                        : 0.0;
                final leadingInset = widget.desktop ? 0.0 : centerInset;

                return ListView.separated(
                  controller: _controller,
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.symmetric(horizontal: leadingInset),
                  itemCount: display.length,
                  separatorBuilder: (_, __) => SizedBox(width: _separator),
                  itemBuilder: (context, index) {
                    final data = display[index];
                    final isSelected =
                        data.indexSymbol == widget.selectedIndexSymbol;
                    return SizedBox(
                      key: ValueKey('idx-$index-${data.indexSymbol}'),
                      width: widget.cardWidth,
                      height: _cardHeight,
                      child: IndexCard(
                        data: data,
                        isSelected: isSelected,
                        onTap: () => _onIndexTap(data),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
    if (!widget.desktop) return strip;
    return Focus(
      onFocusChange: (focused) {
        _focused = focused;
        if (focused) {
          _pauseInteraction();
        } else {
          _scheduleResume();
        }
      },
      onKeyEvent: (_, event) {
        if (event is! KeyDownEvent || !_controller.hasClients) {
          return KeyEventResult.ignored;
        }
        final direction = switch (event.logicalKey) {
          LogicalKeyboardKey.arrowLeft => -1,
          LogicalKeyboardKey.arrowRight => 1,
          _ => 0,
        };
        if (direction == 0) return KeyEventResult.ignored;
        _pauseInteraction();
        final next = _controller.offset + direction * _itemExtent;
        _controller
            .jumpTo(next.clamp(0.0, _controller.position.maxScrollExtent));
        return KeyEventResult.handled;
      },
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(
          dragDevices: {
            ...ScrollConfiguration.of(context).dragDevices,
            PointerDeviceKind.mouse,
          },
        ),
        child: strip,
      ),
    );
  }
}
