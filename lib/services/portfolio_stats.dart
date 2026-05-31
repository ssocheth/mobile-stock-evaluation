import '../models/closed_trade.dart';
import '../models/trade_mode.dart';

/// Performance summary across a set of closed trades. Pure data class —
/// computed once via [PortfolioStats.from] and read from the Performance UI.
class PortfolioStats {
  final int totalTrades;
  final int winningTrades;
  final int losingTrades;
  final double totalRealizedPnl;
  final double winRatePct;
  final double averagePnl;
  final double averageWin;
  final double averageLoss;
  final double bestPnl;
  final double worstPnl;
  final double averageHoldingDays;
  final double profitFactor; // total wins / |total losses|
  final ClosedTrade? bestTrade;
  final ClosedTrade? worstTrade;
  final Map<String, _SymbolStats> bySymbol;

  const PortfolioStats({
    required this.totalTrades,
    required this.winningTrades,
    required this.losingTrades,
    required this.totalRealizedPnl,
    required this.winRatePct,
    required this.averagePnl,
    required this.averageWin,
    required this.averageLoss,
    required this.bestPnl,
    required this.worstPnl,
    required this.averageHoldingDays,
    required this.profitFactor,
    required this.bestTrade,
    required this.worstTrade,
    required this.bySymbol,
  });

  static PortfolioStats empty() => const PortfolioStats(
        totalTrades: 0,
        winningTrades: 0,
        losingTrades: 0,
        totalRealizedPnl: 0,
        winRatePct: 0,
        averagePnl: 0,
        averageWin: 0,
        averageLoss: 0,
        bestPnl: 0,
        worstPnl: 0,
        averageHoldingDays: 0,
        profitFactor: 0,
        bestTrade: null,
        worstTrade: null,
        bySymbol: {},
      );

  static PortfolioStats from(List<ClosedTrade> trades, {TradeMode? mode}) {
    final filtered = mode == null
        ? trades
        : trades.where((t) => t.mode == mode).toList();
    if (filtered.isEmpty) return empty();

    final wins = filtered.where((t) => t.isWin).toList();
    final losses = filtered.where((t) => !t.isWin && t.realizedPnl != 0).toList();
    final totalPnl =
        filtered.fold<double>(0, (a, t) => a + t.realizedPnl);
    final totalWinPnl = wins.fold<double>(0, (a, t) => a + t.realizedPnl);
    final totalLossPnl = losses.fold<double>(0, (a, t) => a + t.realizedPnl);
    final avgPnl = totalPnl / filtered.length;
    final avgWin =
        wins.isEmpty ? 0.0 : totalWinPnl / wins.length;
    final avgLoss =
        losses.isEmpty ? 0.0 : totalLossPnl / losses.length;
    final avgHold =
        filtered.fold<double>(0, (a, t) => a + t.holdingDays) /
            filtered.length;
    final best = filtered.reduce((a, b) => a.realizedPnl >= b.realizedPnl ? a : b);
    final worst = filtered.reduce((a, b) => a.realizedPnl <= b.realizedPnl ? a : b);
    final profitFactor = totalLossPnl == 0
        ? (totalWinPnl > 0 ? double.infinity : 0.0)
        : totalWinPnl / totalLossPnl.abs();

    // Per-symbol breakdown.
    final bySymbol = <String, _SymbolStats>{};
    for (final t in filtered) {
      final s = bySymbol[t.symbol] ?? _SymbolStats.empty(t.symbol);
      bySymbol[t.symbol] = _SymbolStats(
        symbol: t.symbol,
        trades: s.trades + 1,
        wins: s.wins + (t.isWin ? 1 : 0),
        realizedPnl: s.realizedPnl + t.realizedPnl,
      );
    }

    return PortfolioStats(
      totalTrades: filtered.length,
      winningTrades: wins.length,
      losingTrades: losses.length,
      totalRealizedPnl: totalPnl,
      winRatePct:
          filtered.isEmpty ? 0 : (wins.length / filtered.length) * 100,
      averagePnl: avgPnl,
      averageWin: avgWin,
      averageLoss: avgLoss,
      bestPnl: best.realizedPnl,
      worstPnl: worst.realizedPnl,
      averageHoldingDays: avgHold,
      profitFactor: profitFactor,
      bestTrade: best,
      worstTrade: worst,
      bySymbol: bySymbol,
    );
  }

  /// Compact form for sending to Claude.
  Map<String, dynamic> toApiPayload() => {
        'totalTrades': totalTrades,
        'winRatePct': double.parse(winRatePct.toStringAsFixed(1)),
        'totalRealizedPnl': double.parse(totalRealizedPnl.toStringAsFixed(2)),
        'averageWin': double.parse(averageWin.toStringAsFixed(2)),
        'averageLoss': double.parse(averageLoss.toStringAsFixed(2)),
        'averageHoldingDays':
            double.parse(averageHoldingDays.toStringAsFixed(1)),
        'profitFactor': profitFactor.isFinite
            ? double.parse(profitFactor.toStringAsFixed(2))
            : null,
      };
}

class _SymbolStats {
  final String symbol;
  final int trades;
  final int wins;
  final double realizedPnl;

  const _SymbolStats({
    required this.symbol,
    required this.trades,
    required this.wins,
    required this.realizedPnl,
  });

  static _SymbolStats empty(String s) =>
      _SymbolStats(symbol: s, trades: 0, wins: 0, realizedPnl: 0);

  double get winRatePct => trades == 0 ? 0 : (wins / trades) * 100;
}
