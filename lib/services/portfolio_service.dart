import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/asset_type.dart';
import '../models/position.dart';

/// Persists positions + a transaction log to shared_preferences.
///
/// Storage layout:
///   positions_json    -> Map<symbol, Position JSON>
///   transactions_json -> List<Transaction JSON> newest-first
class PortfolioService {
  static const _kPositions = 'positions_json_v1';
  static const _kTransactions = 'transactions_json_v1';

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
    final out =
        positions.map((k, v) => MapEntry(k, v.toJson()));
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

  // ---------- Public API ----------

  Future<List<Position>> getOpenPositions() async {
    final map = await _readPositions();
    return map.values.where((p) => p.isOpen).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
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

  Future<List<Transaction>> getTransactions({String? symbol}) async {
    final all = await _readTransactions();
    if (symbol == null) return all;
    final upper = symbol.toUpperCase();
    return all.where((t) => t.symbol == upper).toList();
  }

  /// Record a BUY. Updates the average cost and grows the position.
  Future<Position> recordBuy({
    required String symbol,
    required AssetType assetType,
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
        shares: shares,
        avgBuyPrice: price,
        openedAt: now,
        updatedAt: now,
        realizedPnl: existing?.realizedPnl ?? 0,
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
        note: note,
      ),
    );
    await _writePositions(positions);
    await _writeTransactions(txns);
    return next;
  }

  /// Record a SELL. Realizes P/L vs the running average cost.
  /// Returns the updated (possibly closed) position.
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
      // Keep avgBuyPrice for history; if closed it doesn't matter for new buys
      // because recordBuy() handles the !isOpen branch.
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
        note: note,
      ),
    );
    await _writePositions(positions);
    await _writeTransactions(txns);
    return next;
  }

  /// Delete every record of a symbol (positions + transactions). Useful for
  /// fixing mistakes while testing.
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
