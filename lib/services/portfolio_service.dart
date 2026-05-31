import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/asset_type.dart';
import '../models/closed_trade.dart';
import '../models/position.dart';
import '../models/trade_mode.dart';
import '../models/transaction_source.dart';
import 'csv_importer.dart';

/// Persists positions, transaction log, and the archive of closed trades
/// (round trips that opened, ran, and finished with shares = 0).
class PortfolioService {
  static const _kPositions = 'positions_json_v1';
  static const _kTransactions = 'transactions_json_v1';
  static const _kClosedTrades = 'closed_trades_v1';

  // ---------- Internal IO ----------

  Future<Map<String, Position>> _readPositions() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kPositions);
    if (raw == null || raw.isEmpty) return {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return map.map(
        (k, v) =>
            MapEntry(k, Position.fromJson(v as Map<String, dynamic>)),
      );
    } catch (_) {
      return {};
    }
  }

  Future<void> _writePositions(Map<String, Position> positions) async {
    final p = await SharedPreferences.getInstance();
    final out = positions.map((k, v) => MapEntry(k, v.toJson()));
    await p.setString(_kPositions, jsonEncode(out));
  }

  Future<List<Transaction>> _readTransactions() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kTransactions);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .whereType<Map<String, dynamic>>()
          .map(Transaction.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _writeTransactions(List<Transaction> txns) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(
      _kTransactions,
      jsonEncode(txns.map((t) => t.toJson()).toList()),
    );
  }

  Future<List<ClosedTrade>> _readClosedTrades() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kClosedTrades);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .whereType<Map<String, dynamic>>()
          .map(ClosedTrade.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _writeClosedTrades(List<ClosedTrade> trades) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(
      _kClosedTrades,
      jsonEncode(trades.map((t) => t.toJson()).toList()),
    );
  }

  // ---------- Public API ----------

  Future<List<Position>> getOpenPositions({TradeMode? mode}) async {
    final map = await _readPositions();
    final list = map.values.where((p) => p.isOpen).toList();
    if (mode != null) list.retainWhere((p) => p.mode == mode);
    return list..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  Future<List<Position>> getAllPositions() async {
    final map = await _readPositions();
    return map.values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  Future<Position?> getPosition(String symbol) async {
    final map = await _readPositions();
    return map[symbol.toUpperCase()];
  }

  Future<List<Transaction>> getTransactions(
      {String? symbol, TradeMode? mode}) async {
    final all = await _readTransactions();
    Iterable<Transaction> it = all;
    if (symbol != null) {
      final upper = symbol.toUpperCase();
      it = it.where((t) => t.symbol == upper);
    }
    if (mode != null) it = it.where((t) => t.mode == mode);
    return it.toList();
  }

  Future<List<ClosedTrade>> getClosedTrades(
      {String? symbol, TradeMode? mode, int? limit}) async {
    final all = await _readClosedTrades();
    Iterable<ClosedTrade> it = all;
    if (symbol != null) {
      final upper = symbol.toUpperCase();
      it = it.where((t) => t.symbol == upper);
    }
    if (mode != null) it = it.where((t) => t.mode == mode);
    final list = it.toList()..sort((a, b) => b.closedAt.compareTo(a.closedAt));
    if (limit != null && list.length > limit) {
      return list.sublist(0, limit);
    }
    return list;
  }

  Future<Position> recordBuy({
    required String symbol,
    required AssetType assetType,
    required TradeMode mode,
    required double shares,
    required double price,
    DateTime? at,
    String? note,
  }) async {
    final upper = symbol.toUpperCase();
    final positions = await _readPositions();
    final txns = await _readTransactions();
    final existing = positions[upper];
    final now = at ?? DateTime.now();

    final Position next;
    if (existing == null || !existing.isOpen) {
      next = Position(
        symbol: upper,
        assetType: assetType,
        mode: mode,
        shares: shares,
        avgBuyPrice: price,
        openedAt: now,
        updatedAt: now,
        realizedPnl: 0, // fresh trade starts a new realized history
        note: note ?? existing?.note,
      );
    } else {
      final newShares = existing.shares + shares;
      final newAvg = newShares == 0
          ? 0.0
          : ((existing.shares * existing.avgBuyPrice) + (shares * price)) /
              newShares;
      next = existing.copyWith(
        shares: newShares,
        avgBuyPrice: newAvg,
        updatedAt: now,
        note: note ?? existing.note,
      );
    }
    positions[upper] = next;
    txns.insert(
      0,
      Transaction(
        id: _genId(),
        symbol: upper,
        side: TxnSide.buy,
        shares: shares,
        price: price,
        at: now,
        mode: next.mode,
        note: note,
      ),
    );
    await _writePositions(positions);
    await _writeTransactions(txns);
    return next;
  }

  /// Record a SELL. If shares drop to 0, archive the round trip into the
  /// closed-trades log and remove the position record.
  Future<Position> recordSell({
    required String symbol,
    required double shares,
    required double price,
    DateTime? at,
    String? note,
  }) async {
    final upper = symbol.toUpperCase();
    final positions = await _readPositions();
    final txns = await _readTransactions();
    final existing = positions[upper];
    final now = at ?? DateTime.now();
    if (existing == null || !existing.isOpen) {
      throw StateError('No open position for $upper');
    }
    final sellShares = shares > existing.shares ? existing.shares : shares;
    final realized = (price - existing.avgBuyPrice) * sellShares;
    final remaining = existing.shares - sellShares;
    final next = existing.copyWith(
      shares: remaining,
      avgBuyPrice: existing.avgBuyPrice,
      updatedAt: now,
      realizedPnl: existing.realizedPnl + realized,
      note: note ?? existing.note,
    );
    positions[upper] = next;
    txns.insert(
      0,
      Transaction(
        id: _genId(),
        symbol: upper,
        side: TxnSide.sell,
        shares: sellShares,
        price: price,
        at: now,
        mode: next.mode,
        note: note,
      ),
    );

    // If we closed it, archive and remove from positions.
    if (remaining <= 0) {
      final tradeTxns = txns
          .where((t) =>
              t.symbol == upper &&
              !t.at.isBefore(existing.openedAt) &&
              !t.at.isAfter(now))
          .toList();
      final buys = tradeTxns.where((t) => t.side == TxnSide.buy).toList();
      final sells = tradeTxns.where((t) => t.side == TxnSide.sell).toList();
      final totalShares = buys.fold<double>(0, (a, t) => a + t.shares);
      final avgBuy = totalShares == 0
          ? 0.0
          : buys.fold<double>(0, (a, t) => a + t.shares * t.price) /
              totalShares;
      final totalSellShares = sells.fold<double>(0, (a, t) => a + t.shares);
      final avgSell = totalSellShares == 0
          ? 0.0
          : sells.fold<double>(0, (a, t) => a + t.shares * t.price) /
              totalSellShares;
      final pctReturn = avgBuy == 0 ? 0.0 : ((avgSell - avgBuy) / avgBuy) * 100;

      final closed = await _readClosedTrades();
      closed.insert(
        0,
        ClosedTrade(
          id: _genId(),
          symbol: upper,
          assetType: existing.assetType,
          mode: existing.mode,
          sharesTotal: totalShares,
          avgBuyPrice: avgBuy,
          avgSellPrice: avgSell,
          realizedPnl: next.realizedPnl,
          realizedPnlPct: pctReturn,
          openedAt: existing.openedAt,
          closedAt: now,
          buyCount: buys.length,
          sellCount: sells.length,
        ),
      );
      await _writeClosedTrades(closed);
      positions.remove(upper);
    }

    await _writePositions(positions);
    await _writeTransactions(txns);
    return next;
  }

  /// Bulk-import parsed trades from a broker CSV.
  ///
  /// All trades are recorded in chronological order so the running average
  /// cost and closed-trade archive stay accurate. Returns the count of buys,
  /// sells, and how many round trips closed during the import.
  Future<BulkImportSummary> bulkImport({
    required List<ParsedTrade> trades,
    required TradeMode mode,
    required TransactionSource source,
  }) async {
    int buys = 0, sells = 0;
    final tradesPreCount = (await _readClosedTrades()).length;

    for (final t in trades) {
      try {
        if (t.side == TxnSide.buy) {
          await _recordBuyWithSource(
            symbol: t.symbol,
            assetType: t.assetType,
            mode: mode,
            shares: t.shares,
            price: t.price,
            at: t.at,
            note: t.note,
            source: source,
          );
          buys++;
        } else {
          // Skip sells when there's nothing to sell (CSV had no matching buy);
          // happens when the user imports a partial date range.
          final pos = await getPosition(t.symbol);
          if (pos == null || !pos.isOpen || pos.shares <= 0) continue;
          await _recordSellWithSource(
            symbol: t.symbol,
            shares: t.shares,
            price: t.price,
            at: t.at,
            note: t.note,
            source: source,
          );
          sells++;
        }
      } catch (_) {
        // Skip rows we can't apply (e.g. sells without matching buys) without
        // failing the whole import.
      }
    }
    final closedPost = (await _readClosedTrades()).length;
    return BulkImportSummary(
      buyCount: buys,
      sellCount: sells,
      tradesClosed: closedPost - tradesPreCount,
    );
  }

  // Internal overloads that thread `source` through onto the Transaction.
  Future<Position> _recordBuyWithSource({
    required String symbol,
    required AssetType assetType,
    required TradeMode mode,
    required double shares,
    required double price,
    required DateTime at,
    required TransactionSource source,
    String? note,
  }) async {
    final upper = symbol.toUpperCase();
    final positions = await _readPositions();
    final txns = await _readTransactions();
    final existing = positions[upper];
    final Position next;
    if (existing == null || !existing.isOpen) {
      next = Position(
        symbol: upper,
        assetType: assetType,
        mode: mode,
        shares: shares,
        avgBuyPrice: price,
        openedAt: at,
        updatedAt: at,
        realizedPnl: 0,
        note: note ?? existing?.note,
      );
    } else {
      final newShares = existing.shares + shares;
      final newAvg = newShares == 0
          ? 0.0
          : ((existing.shares * existing.avgBuyPrice) + (shares * price)) /
              newShares;
      next = existing.copyWith(
        shares: newShares,
        avgBuyPrice: newAvg,
        updatedAt: at,
        note: note ?? existing.note,
      );
    }
    positions[upper] = next;
    txns.insert(
      0,
      Transaction(
        id: _genId(),
        symbol: upper,
        side: TxnSide.buy,
        shares: shares,
        price: price,
        at: at,
        mode: next.mode,
        source: source,
        note: note,
      ),
    );
    await _writePositions(positions);
    await _writeTransactions(txns);
    return next;
  }

  Future<Position> _recordSellWithSource({
    required String symbol,
    required double shares,
    required double price,
    required DateTime at,
    required TransactionSource source,
    String? note,
  }) async {
    final upper = symbol.toUpperCase();
    final positions = await _readPositions();
    final txns = await _readTransactions();
    final existing = positions[upper];
    if (existing == null || !existing.isOpen) {
      throw StateError('No open position for $upper');
    }
    final sellShares = shares > existing.shares ? existing.shares : shares;
    final realized = (price - existing.avgBuyPrice) * sellShares;
    final remaining = existing.shares - sellShares;
    final next = existing.copyWith(
      shares: remaining,
      avgBuyPrice: existing.avgBuyPrice,
      updatedAt: at,
      realizedPnl: existing.realizedPnl + realized,
      note: note ?? existing.note,
    );
    positions[upper] = next;
    txns.insert(
      0,
      Transaction(
        id: _genId(),
        symbol: upper,
        side: TxnSide.sell,
        shares: sellShares,
        price: price,
        at: at,
        mode: next.mode,
        source: source,
        note: note,
      ),
    );
    if (remaining <= 0) {
      final tradeTxns = txns
          .where((t) =>
              t.symbol == upper &&
              !t.at.isBefore(existing.openedAt) &&
              !t.at.isAfter(at))
          .toList();
      final buys = tradeTxns.where((t) => t.side == TxnSide.buy).toList();
      final sells = tradeTxns.where((t) => t.side == TxnSide.sell).toList();
      final totalShares = buys.fold<double>(0, (a, t) => a + t.shares);
      final avgBuy = totalShares == 0
          ? 0.0
          : buys.fold<double>(0, (a, t) => a + t.shares * t.price) /
              totalShares;
      final totalSellShares = sells.fold<double>(0, (a, t) => a + t.shares);
      final avgSell = totalSellShares == 0
          ? 0.0
          : sells.fold<double>(0, (a, t) => a + t.shares * t.price) /
              totalSellShares;
      final pctReturn =
          avgBuy == 0 ? 0.0 : ((avgSell - avgBuy) / avgBuy) * 100;
      final closed = await _readClosedTrades();
      closed.insert(
        0,
        ClosedTrade(
          id: _genId(),
          symbol: upper,
          assetType: existing.assetType,
          mode: existing.mode,
          sharesTotal: totalShares,
          avgBuyPrice: avgBuy,
          avgSellPrice: avgSell,
          realizedPnl: next.realizedPnl,
          realizedPnlPct: pctReturn,
          openedAt: existing.openedAt,
          closedAt: at,
          buyCount: buys.length,
          sellCount: sells.length,
        ),
      );
      await _writeClosedTrades(closed);
      positions.remove(upper);
    }
    await _writePositions(positions);
    await _writeTransactions(txns);
    return next;
  }

  Future<void> forget(String symbol) async {
    final upper = symbol.toUpperCase();
    final positions = await _readPositions();
    positions.remove(upper);
    await _writePositions(positions);
    final txns = await _readTransactions();
    txns.removeWhere((t) => t.symbol == upper);
    await _writeTransactions(txns);
  }

  String _genId() =>
      DateTime.now().microsecondsSinceEpoch.toRadixString(36);
}

class BulkImportSummary {
  final int buyCount;
  final int sellCount;
  final int tradesClosed;
  const BulkImportSummary({
    required this.buyCount,
    required this.sellCount,
    required this.tradesClosed,
  });
}
