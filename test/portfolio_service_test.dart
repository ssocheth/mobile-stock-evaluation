import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stock_agent/models/asset_type.dart';
import 'package:stock_agent/models/position.dart';
import 'package:stock_agent/models/trade_mode.dart';
import 'package:stock_agent/models/transaction_source.dart';
import 'package:stock_agent/services/csv_importer.dart';
import 'package:stock_agent/services/portfolio_service.dart';

void main() {
  setUp(() {
    // Reset SharedPreferences to a clean slate before each test.
    SharedPreferences.setMockInitialValues({});
  });

  group('PortfolioService – recordBuy', () {
    test('creates a new open position on first buy', () async {
      final svc = PortfolioService();
      final pos = await svc.recordBuy(
        symbol: 'AAPL',
        assetType: AssetType.stock,
        mode: TradeMode.real,
        shares: 10,
        price: 150.0,
      );
      expect(pos.symbol, 'AAPL');
      expect(pos.shares, 10.0);
      expect(pos.avgBuyPrice, 150.0);
      expect(pos.isOpen, isTrue);
    });

    test('averages cost correctly on a second buy', () async {
      final svc = PortfolioService();
      await svc.recordBuy(
        symbol: 'AAPL',
        assetType: AssetType.stock,
        mode: TradeMode.real,
        shares: 10,
        price: 100.0,
      );
      final pos = await svc.recordBuy(
        symbol: 'AAPL',
        assetType: AssetType.stock,
        mode: TradeMode.real,
        shares: 10,
        price: 200.0,
      );
      // avg = (10*100 + 10*200) / 20 = 150
      expect(pos.shares, 20.0);
      expect(pos.avgBuyPrice, closeTo(150.0, 0.001));
    });

    test('normalizes symbol to uppercase', () async {
      final svc = PortfolioService();
      await svc.recordBuy(
        symbol: 'aapl',
        assetType: AssetType.stock,
        mode: TradeMode.real,
        shares: 5,
        price: 100.0,
      );
      final pos = await svc.getPosition('AAPL');
      expect(pos, isNotNull);
      expect(pos!.symbol, 'AAPL');
    });

    test('records a transaction for each buy', () async {
      final svc = PortfolioService();
      await svc.recordBuy(
        symbol: 'TSLA',
        assetType: AssetType.stock,
        mode: TradeMode.real,
        shares: 5,
        price: 220.0,
      );
      final txns = await svc.getTransactions(symbol: 'TSLA');
      expect(txns.length, 1);
      expect(txns.first.side, TxnSide.buy);
      expect(txns.first.shares, 5.0);
    });

    test('costBasis is correct', () async {
      final svc = PortfolioService();
      final pos = await svc.recordBuy(
        symbol: 'AAPL',
        assetType: AssetType.stock,
        mode: TradeMode.real,
        shares: 10,
        price: 150.0,
      );
      expect(pos.costBasis, closeTo(1500.0, 0.01));
    });
  });

  group('PortfolioService – recordSell', () {
    test('reduces shares and calculates realized P&L on partial sell', () async {
      final svc = PortfolioService();
      await svc.recordBuy(
        symbol: 'AAPL',
        assetType: AssetType.stock,
        mode: TradeMode.real,
        shares: 10,
        price: 150.0,
      );
      final pos = await svc.recordSell(
        symbol: 'AAPL',
        shares: 5,
        price: 200.0,
      );
      expect(pos.shares, 5.0);
      // realized = (200 - 150) * 5 = 250
      expect(pos.realizedPnl, closeTo(250.0, 0.01));
      expect(pos.isOpen, isTrue);
    });

    test('throws when selling with no open position', () async {
      final svc = PortfolioService();
      expect(
        () => svc.recordSell(symbol: 'AAPL', shares: 5, price: 200.0),
        throwsStateError,
      );
    });

    test('caps sell shares at current holding (no short selling)', () async {
      final svc = PortfolioService();
      await svc.recordBuy(
        symbol: 'AAPL',
        assetType: AssetType.stock,
        mode: TradeMode.real,
        shares: 3,
        price: 100.0,
      );
      // Attempt to sell 10 but only have 3.
      final pos = await svc.recordSell(
        symbol: 'AAPL',
        shares: 10,
        price: 150.0,
      );
      expect(pos.shares, 0.0);
    });

    test('archives position to closed trades when shares hit zero', () async {
      final svc = PortfolioService();
      await svc.recordBuy(
        symbol: 'AAPL',
        assetType: AssetType.stock,
        mode: TradeMode.real,
        shares: 10,
        price: 150.0,
      );
      await svc.recordSell(symbol: 'AAPL', shares: 10, price: 200.0);

      final closed = await svc.getClosedTrades(symbol: 'AAPL');
      expect(closed.length, 1);
      expect(closed.first.symbol, 'AAPL');
      // P&L = (200 - 150) * 10 = 500
      expect(closed.first.realizedPnl, closeTo(500.0, 0.01));
      expect(closed.first.avgBuyPrice, closeTo(150.0, 0.01));
      expect(closed.first.avgSellPrice, closeTo(200.0, 0.01));

      // Position should be gone from open positions.
      final open = await svc.getOpenPositions();
      expect(open.where((p) => p.symbol == 'AAPL'), isEmpty);
    });

    test('closed trade records correct buy/sell counts', () async {
      final svc = PortfolioService();
      await svc.recordBuy(
        symbol: 'TSLA',
        assetType: AssetType.stock,
        mode: TradeMode.real,
        shares: 5,
        price: 200.0,
      );
      await svc.recordBuy(
        symbol: 'TSLA',
        assetType: AssetType.stock,
        mode: TradeMode.real,
        shares: 5,
        price: 210.0,
      );
      await svc.recordSell(symbol: 'TSLA', shares: 10, price: 250.0);

      final closed = await svc.getClosedTrades(symbol: 'TSLA');
      expect(closed.first.buyCount, 2);
      expect(closed.first.sellCount, 1);
    });

    test('realized P&L is negative on a losing trade', () async {
      final svc = PortfolioService();
      await svc.recordBuy(
        symbol: 'TSLA',
        assetType: AssetType.stock,
        mode: TradeMode.real,
        shares: 10,
        price: 250.0,
      );
      await svc.recordSell(symbol: 'TSLA', shares: 10, price: 200.0);
      final closed = await svc.getClosedTrades(symbol: 'TSLA');
      // P&L = (200 - 250) * 10 = -500
      expect(closed.first.realizedPnl, closeTo(-500.0, 0.01));
      expect(closed.first.isWin, isFalse);
    });
  });

  group('PortfolioService – mode filtering', () {
    test('getOpenPositions filters by mode', () async {
      final svc = PortfolioService();
      await svc.recordBuy(
        symbol: 'AAPL',
        assetType: AssetType.stock,
        mode: TradeMode.real,
        shares: 10,
        price: 150.0,
      );
      await svc.recordBuy(
        symbol: 'TSLA',
        assetType: AssetType.stock,
        mode: TradeMode.paper,
        shares: 5,
        price: 220.0,
      );
      final realPositions = await svc.getOpenPositions(mode: TradeMode.real);
      expect(realPositions.length, 1);
      expect(realPositions.first.symbol, 'AAPL');

      final paperPositions = await svc.getOpenPositions(mode: TradeMode.paper);
      expect(paperPositions.length, 1);
      expect(paperPositions.first.symbol, 'TSLA');
    });
  });

  group('PortfolioService – bulkImport', () {
    test('imports buy and sell trades in order, closes round trips', () async {
      final svc = PortfolioService();
      final trades = [
        ParsedTrade(
          symbol: 'AAPL',
          assetType: AssetType.stock,
          side: TxnSide.buy,
          shares: 15,
          price: 171.0,
          at: DateTime(2025, 1, 10),
        ),
        ParsedTrade(
          symbol: 'TSLA',
          assetType: AssetType.stock,
          side: TxnSide.buy,
          shares: 3,
          price: 245.0,
          at: DateTime(2025, 1, 11),
        ),
        ParsedTrade(
          symbol: 'AAPL',
          assetType: AssetType.stock,
          side: TxnSide.sell,
          shares: 15,
          price: 185.0,
          at: DateTime(2025, 1, 20),
        ),
        ParsedTrade(
          symbol: 'TSLA',
          assetType: AssetType.stock,
          side: TxnSide.sell,
          shares: 3,
          price: 220.0,
          at: DateTime(2025, 1, 21),
        ),
      ];

      final summary = await svc.bulkImport(
        trades: trades,
        mode: TradeMode.real,
        source: TransactionSource.csvRobinhood,
      );

      expect(summary.buyCount, 2);
      expect(summary.sellCount, 2);
      expect(summary.tradesClosed, 2);

      // Both positions fully closed.
      final open = await svc.getOpenPositions();
      expect(open, isEmpty);

      // Check P&L on each.
      final aaplClosed = await svc.getClosedTrades(symbol: 'AAPL');
      // (185 - 171) * 15 = 210
      expect(aaplClosed.first.realizedPnl, closeTo(210.0, 0.01));

      final tslaClosed = await svc.getClosedTrades(symbol: 'TSLA');
      // (220 - 245) * 3 = -75
      expect(tslaClosed.first.realizedPnl, closeTo(-75.0, 0.01));
    });

    test('skips sells with no matching open position', () async {
      final svc = PortfolioService();
      final trades = [
        ParsedTrade(
          symbol: 'AAPL',
          assetType: AssetType.stock,
          side: TxnSide.sell,
          shares: 10,
          price: 200.0,
          at: DateTime(2025, 1, 20),
        ),
      ];
      final summary = await svc.bulkImport(
        trades: trades,
        mode: TradeMode.real,
        source: TransactionSource.csvGeneric,
      );
      expect(summary.sellCount, 0);
      expect(summary.tradesClosed, 0);
    });
  });

  group('PortfolioService – forget', () {
    test('removes position and its transactions', () async {
      final svc = PortfolioService();
      await svc.recordBuy(
        symbol: 'AAPL',
        assetType: AssetType.stock,
        mode: TradeMode.real,
        shares: 10,
        price: 150.0,
      );
      await svc.forget('AAPL');

      expect(await svc.getOpenPositions(), isEmpty);
      expect(await svc.getTransactions(symbol: 'AAPL'), isEmpty);
    });
  });

  group('PortfolioService – persistence', () {
    test('positions survive a service restart (re-read from prefs)', () async {
      final svc1 = PortfolioService();
      await svc1.recordBuy(
        symbol: 'NVDA',
        assetType: AssetType.stock,
        mode: TradeMode.real,
        shares: 2,
        price: 800.0,
      );

      // New instance reads from the same SharedPreferences mock.
      final svc2 = PortfolioService();
      final positions = await svc2.getOpenPositions();
      expect(positions.length, 1);
      expect(positions.first.symbol, 'NVDA');
      expect(positions.first.shares, 2.0);
    });
  });
}
