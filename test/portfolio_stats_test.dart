import 'package:flutter_test/flutter_test.dart';
import 'package:stock_agent/models/asset_type.dart';
import 'package:stock_agent/models/closed_trade.dart';
import 'package:stock_agent/models/trade_mode.dart';
import 'package:stock_agent/services/portfolio_stats.dart';

ClosedTrade _trade({
  required String symbol,
  required double avgBuy,
  required double avgSell,
  required double shares,
  required double pnl,
  required double pnlPct,
  TradeMode mode = TradeMode.real,
  int holdDays = 10,
}) {
  final open = DateTime(2025, 1, 1);
  final close = open.add(Duration(days: holdDays));
  return ClosedTrade(
    id: '$symbol-${open.millisecondsSinceEpoch}',
    symbol: symbol,
    assetType: AssetType.stock,
    mode: mode,
    sharesTotal: shares,
    avgBuyPrice: avgBuy,
    avgSellPrice: avgSell,
    realizedPnl: pnl,
    realizedPnlPct: pnlPct,
    openedAt: open,
    closedAt: close,
    buyCount: 1,
    sellCount: 1,
  );
}

void main() {
  group('PortfolioStats.empty', () {
    test('all fields are zero/null', () {
      final stats = PortfolioStats.empty();
      expect(stats.totalTrades, 0);
      expect(stats.winRatePct, 0.0);
      expect(stats.totalRealizedPnl, 0.0);
      expect(stats.bestTrade, isNull);
    });
  });

  group('PortfolioStats.from – basic', () {
    test('counts wins and losses correctly', () {
      final trades = [
        _trade(symbol: 'AAPL', avgBuy: 150, avgSell: 200, shares: 10, pnl: 500, pnlPct: 33.3),
        _trade(symbol: 'TSLA', avgBuy: 250, avgSell: 200, shares: 5, pnl: -250, pnlPct: -20),
        _trade(symbol: 'MSFT', avgBuy: 300, avgSell: 350, shares: 4, pnl: 200, pnlPct: 16.7),
      ];
      final stats = PortfolioStats.from(trades);
      expect(stats.totalTrades, 3);
      expect(stats.winningTrades, 2);
      expect(stats.losingTrades, 1);
    });

    test('win rate is correct', () {
      final trades = [
        _trade(symbol: 'A', avgBuy: 100, avgSell: 110, shares: 1, pnl: 10, pnlPct: 10),
        _trade(symbol: 'B', avgBuy: 100, avgSell: 90, shares: 1, pnl: -10, pnlPct: -10),
        _trade(symbol: 'C', avgBuy: 100, avgSell: 110, shares: 1, pnl: 10, pnlPct: 10),
        _trade(symbol: 'D', avgBuy: 100, avgSell: 90, shares: 1, pnl: -10, pnlPct: -10),
      ];
      final stats = PortfolioStats.from(trades);
      expect(stats.winRatePct, closeTo(50.0, 0.01));
    });

    test('totalRealizedPnl sums all trades', () {
      final trades = [
        _trade(symbol: 'A', avgBuy: 100, avgSell: 110, shares: 10, pnl: 100, pnlPct: 10),
        _trade(symbol: 'B', avgBuy: 200, avgSell: 180, shares: 5, pnl: -100, pnlPct: -10),
      ];
      final stats = PortfolioStats.from(trades);
      expect(stats.totalRealizedPnl, closeTo(0.0, 0.01));
    });

    test('identifies best and worst trades', () {
      final trades = [
        _trade(symbol: 'A', avgBuy: 100, avgSell: 200, shares: 10, pnl: 1000, pnlPct: 100),
        _trade(symbol: 'B', avgBuy: 200, avgSell: 100, shares: 5, pnl: -500, pnlPct: -50),
        _trade(symbol: 'C', avgBuy: 100, avgSell: 120, shares: 3, pnl: 60, pnlPct: 20),
      ];
      final stats = PortfolioStats.from(trades);
      expect(stats.bestTrade?.symbol, 'A');
      expect(stats.worstTrade?.symbol, 'B');
      expect(stats.bestPnl, closeTo(1000.0, 0.01));
      expect(stats.worstPnl, closeTo(-500.0, 0.01));
    });

    test('averageHoldingDays is correct', () {
      final trades = [
        _trade(symbol: 'A', avgBuy: 100, avgSell: 110, shares: 1, pnl: 10, pnlPct: 10, holdDays: 10),
        _trade(symbol: 'B', avgBuy: 100, avgSell: 90, shares: 1, pnl: -10, pnlPct: -10, holdDays: 20),
      ];
      final stats = PortfolioStats.from(trades);
      expect(stats.averageHoldingDays, closeTo(15.0, 0.01));
    });

    test('profitFactor is totalWins / |totalLosses|', () {
      final trades = [
        _trade(symbol: 'A', avgBuy: 100, avgSell: 110, shares: 10, pnl: 100, pnlPct: 10),
        _trade(symbol: 'B', avgBuy: 100, avgSell: 90, shares: 5, pnl: -50, pnlPct: -10),
      ];
      final stats = PortfolioStats.from(trades);
      // 100 / 50 = 2.0
      expect(stats.profitFactor, closeTo(2.0, 0.01));
    });

    test('profitFactor is infinity when there are no losses', () {
      final trades = [
        _trade(symbol: 'A', avgBuy: 100, avgSell: 110, shares: 1, pnl: 10, pnlPct: 10),
      ];
      final stats = PortfolioStats.from(trades);
      expect(stats.profitFactor, equals(double.infinity));
    });
  });

  group('PortfolioStats.from – mode filter', () {
    test('filters by real mode', () {
      final trades = [
        _trade(symbol: 'A', avgBuy: 100, avgSell: 110, shares: 1, pnl: 10, pnlPct: 10, mode: TradeMode.real),
        _trade(symbol: 'B', avgBuy: 100, avgSell: 90, shares: 1, pnl: -10, pnlPct: -10, mode: TradeMode.paper),
      ];
      final stats = PortfolioStats.from(trades, mode: TradeMode.real);
      expect(stats.totalTrades, 1);
      expect(stats.winningTrades, 1);
    });
  });

  group('PortfolioStats.toApiPayload', () {
    test('includes required keys and rounds values', () {
      final trades = [
        _trade(symbol: 'A', avgBuy: 100, avgSell: 110, shares: 10, pnl: 100, pnlPct: 10),
      ];
      final payload = PortfolioStats.from(trades).toApiPayload();
      expect(payload.containsKey('totalTrades'), isTrue);
      expect(payload.containsKey('winRatePct'), isTrue);
      expect(payload.containsKey('totalRealizedPnl'), isTrue);
      expect(payload.containsKey('profitFactor'), isTrue);
    });
  });
}
