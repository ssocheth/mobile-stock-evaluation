import 'package:flutter_test/flutter_test.dart';
import 'package:stock_agent/models/asset_type.dart';
import 'package:stock_agent/models/closed_trade.dart';
import 'package:stock_agent/models/position.dart';
import 'package:stock_agent/models/trade_mode.dart';
import 'package:stock_agent/models/transaction_source.dart';

void main() {
  // ─── Position ────────────────────────────────────────────────────────────

  group('Position', () {
    final open = DateTime(2025, 1, 10);
    final updated = DateTime(2025, 1, 20);
    final pos = Position(
      symbol: 'AAPL',
      assetType: AssetType.stock,
      mode: TradeMode.real,
      shares: 10,
      avgBuyPrice: 150.0,
      openedAt: open,
      updatedAt: updated,
      realizedPnl: 0,
    );

    test('isOpen is true when shares > 0', () {
      expect(pos.isOpen, isTrue);
    });

    test('isOpen is false when shares == 0', () {
      final closed = pos.copyWith(shares: 0);
      expect(closed.isOpen, isFalse);
    });

    test('costBasis = shares * avgBuyPrice', () {
      expect(pos.costBasis, closeTo(1500.0, 0.01));
    });

    test('unrealizedPnl calculates correctly', () {
      // (175 - 150) * 10 = 250
      expect(pos.unrealizedPnl(175.0), closeTo(250.0, 0.01));
    });

    test('unrealizedPnl is 0 for a closed position', () {
      final closed = pos.copyWith(shares: 0);
      expect(closed.unrealizedPnl(175.0), 0.0);
    });

    test('unrealizedPnlPct is correct', () {
      // (175 - 150) / 150 * 100 = 16.67%
      expect(pos.unrealizedPnlPct(175.0), closeTo(16.67, 0.01));
    });

    test('JSON round-trip preserves all fields', () {
      final json = pos.toJson();
      final restored = Position.fromJson(json);
      expect(restored.symbol, pos.symbol);
      expect(restored.shares, pos.shares);
      expect(restored.avgBuyPrice, pos.avgBuyPrice);
      expect(restored.mode, pos.mode);
      expect(restored.assetType, pos.assetType);
      expect(restored.openedAt.toIso8601String(), pos.openedAt.toIso8601String());
    });

    test('copyWith updates only specified fields', () {
      final updated = pos.copyWith(shares: 5);
      expect(updated.shares, 5.0);
      expect(updated.symbol, pos.symbol);
      expect(updated.avgBuyPrice, pos.avgBuyPrice);
    });
  });

  // ─── ClosedTrade ─────────────────────────────────────────────────────────

  group('ClosedTrade', () {
    final opened = DateTime(2025, 1, 1);
    final closed = DateTime(2025, 1, 11); // 10 days later
    final trade = ClosedTrade(
      id: 'test-id',
      symbol: 'TSLA',
      assetType: AssetType.stock,
      mode: TradeMode.real,
      sharesTotal: 5,
      avgBuyPrice: 200.0,
      avgSellPrice: 250.0,
      realizedPnl: 250.0,
      realizedPnlPct: 25.0,
      openedAt: opened,
      closedAt: closed,
      buyCount: 1,
      sellCount: 1,
    );

    test('isWin is true for positive P&L', () {
      expect(trade.isWin, isTrue);
    });

    test('isWin is false for negative P&L', () {
      final losing = ClosedTrade(
        id: 'x',
        symbol: 'X',
        assetType: AssetType.stock,
        mode: TradeMode.real,
        sharesTotal: 1,
        avgBuyPrice: 100,
        avgSellPrice: 80,
        realizedPnl: -20,
        realizedPnlPct: -20,
        openedAt: opened,
        closedAt: closed,
        buyCount: 1,
        sellCount: 1,
      );
      expect(losing.isWin, isFalse);
    });

    test('holdingDays computes correctly', () {
      expect(trade.holdingDays, 10);
    });

    test('JSON round-trip preserves all fields', () {
      final json = trade.toJson();
      final restored = ClosedTrade.fromJson(json);
      expect(restored.symbol, trade.symbol);
      expect(restored.realizedPnl, trade.realizedPnl);
      expect(restored.avgBuyPrice, trade.avgBuyPrice);
      expect(restored.avgSellPrice, trade.avgSellPrice);
      expect(restored.sharesTotal, trade.sharesTotal);
      expect(restored.buyCount, trade.buyCount);
      expect(restored.sellCount, trade.sellCount);
    });

    test('toApiPayload includes holdingDays', () {
      final payload = trade.toApiPayload();
      expect(payload['holdingDays'], 10);
    });
  });

  // ─── Transaction ─────────────────────────────────────────────────────────

  group('Transaction', () {
    test('totalValue = shares * price', () {
      final txn = Transaction(
        id: 'abc',
        symbol: 'AAPL',
        side: TxnSide.buy,
        shares: 10,
        price: 150.0,
        at: DateTime(2025, 1, 1),
        mode: TradeMode.real,
      );
      expect(txn.totalValue, closeTo(1500.0, 0.01));
    });

    test('JSON round-trip preserves side', () {
      final txn = Transaction(
        id: 'abc',
        symbol: 'AAPL',
        side: TxnSide.sell,
        shares: 5,
        price: 200.0,
        at: DateTime(2025, 1, 1),
        mode: TradeMode.real,
      );
      final restored = Transaction.fromJson(txn.toJson());
      expect(restored.side, TxnSide.sell);
    });

    test('fromJson defaults to manual source', () {
      final json = {
        'id': 'x',
        'symbol': 'AAPL',
        'side': 'buy',
        'shares': 10,
        'price': 150.0,
        'at': '2025-01-01T00:00:00.000',
      };
      final txn = Transaction.fromJson(json);
      expect(txn.source, TransactionSource.manual);
    });
  });

  // ─── AssetType ────────────────────────────────────────────────────────────

  group('AssetType', () {
    test('guessFromTicker identifies BTC as crypto', () {
      expect(AssetType.guessFromTicker('BTC'), AssetType.crypto);
    });

    test('guessFromTicker identifies AAPL as stock', () {
      expect(AssetType.guessFromTicker('AAPL'), AssetType.stock);
    });

    test('fromString handles lowercase', () {
      expect(AssetType.fromString('crypto'), AssetType.crypto);
      expect(AssetType.fromString('stock'), AssetType.stock);
    });

    test('fromString defaults to stock for unknown', () {
      expect(AssetType.fromString(null), AssetType.stock);
      expect(AssetType.fromString(''), AssetType.stock);
    });
  });

  // ─── TradeMode ────────────────────────────────────────────────────────────

  group('TradeMode', () {
    test('fromString parses real', () {
      expect(TradeMode.fromString('real'), TradeMode.real);
      expect(TradeMode.fromString('REAL'), TradeMode.real);
    });

    test('fromString defaults to paper', () {
      expect(TradeMode.fromString(null), TradeMode.paper);
      expect(TradeMode.fromString(''), TradeMode.paper);
      expect(TradeMode.fromString('unknown'), TradeMode.paper);
    });
  });

  // ─── TransactionSource ───────────────────────────────────────────────────

  group('TransactionSource', () {
    test('fromString parses all known aliases', () {
      expect(TransactionSource.fromString('csvRobinhood'), TransactionSource.csvRobinhood);
      expect(TransactionSource.fromString('robinhood'), TransactionSource.csvRobinhood);
      expect(TransactionSource.fromString('csv_robinhood'), TransactionSource.csvRobinhood);
      expect(TransactionSource.fromString('csvGeneric'), TransactionSource.csvGeneric);
      expect(TransactionSource.fromString('csv'), TransactionSource.csvGeneric);
      expect(TransactionSource.fromString('manual'), TransactionSource.manual);
      expect(TransactionSource.fromString(null), TransactionSource.manual);
    });
  });

  // ─── WatchlistItem ───────────────────────────────────────────────────────

  group('WatchlistItem', () {
    test('displaySymbol appends -USD for crypto', () {
      final item = WatchlistItem(symbol: 'BTC', type: AssetType.crypto);
      expect(item.displaySymbol, 'BTC-USD');
    });

    test('displaySymbol is plain symbol for stocks', () {
      final item = WatchlistItem(symbol: 'AAPL', type: AssetType.stock);
      expect(item.displaySymbol, 'AAPL');
    });

    test('JSON round-trip works', () {
      final item = WatchlistItem(symbol: 'ETH', type: AssetType.crypto);
      final restored = WatchlistItem.fromJson(item.toJson());
      expect(restored.symbol, 'ETH');
      expect(restored.type, AssetType.crypto);
    });
  });
}
