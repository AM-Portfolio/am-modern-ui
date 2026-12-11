import 'package:intl/intl.dart';

import '../../../internal/domain/entities/metrics/trade_metrics_response.dart';

/// Builds CSV text summarizing realized trade metrics, risk, strategy,
/// and timing buckets for clipboard copy or export preview.
class AnalysisCsvExporter {
  static String buildSummaryCsv({
    required TradeMetricsResponse response,
    required String portfolioId,
    required String rangeLabel,
  }) {
    final buf = StringBuffer();
    final p = response.performanceMetrics;
    final r = response.riskMetrics;
    final d = response.distributionMetrics;
    final excludedOpen = _readIntMeta(response.metadata, 'excludedOpenTradesCount') ??
        d.openOrMissingPnlCount;

    buf.writeln('Section,Metric,Value,Extra');
    buf.writeln(_row(['Scope', 'Portfolio ID', portfolioId, 'Realized trades only']));
    buf.writeln(_row(['Scope', 'Date Range', rangeLabel, '']));
    buf.writeln(_row(['Scope', 'Closed Trades', '${response.totalTradesCount}', 'Excluded Open: $excludedOpen']));
    buf.writeln(_row(['Scope', 'Active Trading Days', '${d.activeTradingDaysCount}', 'Timezone: ${d.timezoneNote}']));

    buf.writeln(_row(['Performance', 'Total Realized P&L', _num(p.totalProfitLoss), '']));
    buf.writeln(_row(['Performance', 'Total Return %', _num(p.totalProfitLossPercentage), '']));
    buf.writeln(_row(['Performance', 'Win Rate %', p.winRate.toStringAsFixed(2), '${p.winningTradesCount ?? 0}W / ${p.losingTradesCount ?? 0}L']));
    buf.writeln(_row(['Performance', 'Profit Factor', p.profitFactor.toStringAsFixed(2), '']));
    buf.writeln(_row(['Performance', 'Expectancy / Trade', _num(p.expectancy), '']));
    buf.writeln(_row(['Performance', 'Return on Capital %', p.returnOnCapital.toStringAsFixed(2), '']));
    buf.writeln(_row(['Performance', 'Annualized Return %', p.annualizedReturn.toStringAsFixed(2), '']));
    buf.writeln(_row(['Performance', 'Avg Winning Trade', _num(p.averageWinningTrade), '']));
    buf.writeln(_row(['Performance', 'Avg Losing Trade', _num(p.averageLosingTrade), '']));
    buf.writeln(_row(['Performance', 'Largest Win', _num(p.largestWinningTrade), '']));
    buf.writeln(_row(['Performance', 'Largest Loss', _num(p.largestLosingTrade), '']));
    buf.writeln(_row(['Performance', 'Win/Loss Ratio', p.winLossRatio.toStringAsFixed(2), '']));
    buf.writeln(_row(['Performance', 'Max Drawdown', _num(p.maxDrawdown), '']));
    buf.writeln(_row(['Performance', 'Longest Win Streak', '${p.longestWinningStreak}', '']));
    buf.writeln(_row(['Performance', 'Longest Loss Streak', '${p.longestLosingStreak}', '']));
    if (p.currentStreak != null) {
      buf.writeln(_row(['Performance', 'Current Streak', '${p.currentStreak}', '']));
    }
    if (p.bestDayDate != null) {
      buf.writeln(_row(['Performance', 'Best Day', p.bestDayDate!, _num(p.bestDayProfit)]));
    }
    if (p.worstDayDate != null) {
      buf.writeln(_row(['Performance', 'Worst Day', p.worstDayDate!, _num(p.worstDayLoss)]));
    }

    buf.writeln(_row(['Risk', 'Max Drawdown (Currency)', _num(r.maxDrawdown), '']));
    if (r.maxDrawdownPercentage != null) {
      buf.writeln(_row(['Risk', 'Max Drawdown %', r.maxDrawdownPercentage!.toStringAsFixed(2), '']));
    }
    buf.writeln(_row(['Risk', 'Sharpe Ratio', r.sharpeRatio.toStringAsFixed(2), '']));
    buf.writeln(_row(['Risk', 'Sortino Ratio', r.sortinoRatio.toStringAsFixed(2), '']));
    if (r.calmarRatio != null) {
      buf.writeln(_row(['Risk', 'Calmar Ratio', r.calmarRatio!.toStringAsFixed(2), '']));
    }
    buf.writeln(_row([
      'Risk',
      'Value at Risk (95%)',
      r.valueAtRisk == null ? 'N/A' : _num(r.valueAtRisk),
      '',
    ]));
    buf.writeln(_row(['Risk', 'Probability of Ruin %', r.probabilityOfRuin.toStringAsFixed(2), '']));
    if (r.consecutiveLossesToRuin != null && r.consecutiveLossesToRuin! > 0) {
      buf.writeln(_row(['Risk', 'Losses to 50% Drawdown', '${r.consecutiveLossesToRuin}', '']));
    }
    if (r.averagePositionSize != null) {
      buf.writeln(_row(['Risk', 'Average Position Size', _num(r.averagePositionSize), '']));
    }
    if (r.largestPositionSize != null) {
      buf.writeln(_row(['Risk', 'Largest Position Size', _num(r.largestPositionSize), '']));
    }

    for (final entry in response.strategyMetrics.entries) {
      final s = entry.value;
      buf.writeln(_row([
        'Strategy',
        s.strategyName.isEmpty ? entry.key : s.strategyName,
        _num(s.totalProfitLoss),
        'WinRate: ${s.winRate.toStringAsFixed(1)}% | Sharpe: ${s.sharpeRatio.toStringAsFixed(2)}',
      ]));
    }

    for (final key in d.profitByAssetClass.keys) {
      final count = d.tradeCountByAssetClass[key] ?? 0;
      final pnl = d.profitByAssetClass[key] ?? 0;
      final wr = d.winRateByAssetClass[key];
      buf.writeln(_row([
        'Asset Class',
        key,
        _num(pnl),
        'Trades: $count${wr != null ? ' | WinRate: ${wr.toStringAsFixed(1)}%' : ''}',
      ]));
    }

    for (final key in d.profitBySession.keys) {
      final count = d.tradesBySession[key] ?? 0;
      final pnl = d.profitBySession[key] ?? 0;
      final wr = d.winRateBySession[key];
      buf.writeln(_row([
        'Timing Session',
        key,
        _num(pnl),
        'Trades: $count${wr != null ? ' | WinRate: ${wr.toStringAsFixed(1)}%' : ''}',
      ]));
    }

    for (final key in d.profitByDay.keys) {
      final count = d.tradesByDay[key] ?? 0;
      final pnl = d.profitByDay[key] ?? 0;
      final wr = d.winRateByDay[key];
      buf.writeln(_row([
        'Timing Day',
        key,
        _num(pnl),
        'Trades: $count${wr != null ? ' | WinRate: ${wr.toStringAsFixed(1)}%' : ''}',
      ]));
    }

    return buf.toString();
  }

  static int? _readIntMeta(Map<String, dynamic> metadata, String key) {
    final v = metadata[key];
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v);
    return null;
  }

  static String _num(double? v) {
    if (v == null || !v.isFinite) return '0.00';
    return NumberFormat('0.00').format(v);
  }

  static String _row(List<String> cells) {
    return cells.map((cell) {
      if (cell.contains(',') || cell.contains('"') || cell.contains('\n')) {
        return '"${cell.replaceAll('"', '""')}"';
      }
      return cell;
    }).join(',');
  }
}
