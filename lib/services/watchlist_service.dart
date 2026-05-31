import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/analytics.dart';
import '../models/asset_type.dart';
import '../models/signal_explanation.dart';
import '../models/stock_signal.dart';

/// Stores the user's watchlist (typed: stock or crypto) and the last cached
/// signals on disk.
///
/// Migrates the v0 plain-string list to the new typed format on first read.
class WatchlistService {
  static const _kSymbolsV0 = 'watchlist_symbols';
  static const _kItemsV1 = 'watchlist_items_v1';
  static const _kLastSignals = 'last_signals_json';

  Future<List<WatchlistItem>> getItems() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kItemsV1);
    if (raw != null && raw.isNotEmpty) {
      try {
        final list = jsonDecode(raw) as List;
        return list
            .whereType<Map<String, dynamic>>()
            .map(WatchlistItem.fromJson)
            .toList();
      } catch (_) {
        // fall through to defaults
      }
    }
    // v0 → v1 migration
    final legacy = p.getStringList(_kSymbolsV0);
    if (legacy != null && legacy.isNotEmpty) {
      final migrated = legacy
          .map((s) => WatchlistItem(
                symbol: s.toUpperCase(),
                type: AssetType.guessFromTicker(s),
              ))
          .toList();
      await setItems(migrated);
      return migrated;
    }
    // Sensible default: a couple stocks and a couple cryptos.
    return const [
      WatchlistItem(symbol: 'AAPL', type: AssetType.stock),
      WatchlistItem(symbol: 'NVDA', type: AssetType.stock),
      WatchlistItem(symbol: 'MSFT', type: AssetType.stock),
      WatchlistItem(symbol: 'BTC', type: AssetType.crypto),
      WatchlistItem(symbol: 'ETH', type: AssetType.crypto),
    ];
  }

  Future<List<String>> getSymbols() async {
    final items = await getItems();
    return items.map((i) => i.symbol).toList();
  }

  Future<void> setItems(List<WatchlistItem> items) async {
    final p = await SharedPreferences.getInstance();
    // De-dupe by (symbol, type)
    final seen = <String>{};
    final cleaned = <WatchlistItem>[];
    for (final it in items) {
      final key = '${it.type.name}:${it.symbol}';
      if (seen.add(key)) cleaned.add(it);
    }
    await p.setString(_kItemsV1,
        jsonEncode(cleaned.map((i) => i.toJson()).toList()));
  }

  Future<void> addItem(WatchlistItem item) async {
    final list = await getItems();
    if (list.any((i) => i.symbol == item.symbol && i.type == item.type)) return;
    list.add(item);
    await setItems(list);
  }

  Future<void> removeItem({required String symbol, AssetType? type}) async {
    final list = await getItems();
    list.removeWhere((i) =>
        i.symbol == symbol.toUpperCase() && (type == null || i.type == type));
    await setItems(list);
  }

  Future<void> saveSignals(List<StockSignal> signals) async {
    final p = await SharedPreferences.getInstance();
    final raw = jsonEncode(signals.map((s) => s.toJson()).toList());
    await p.setString(_kLastSignals, raw);
  }

  Future<List<StockSignal>> loadSignals() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kLastSignals);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .whereType<Map<String, dynamic>>()
          .map((m) => StockSignal(
                symbol: m['symbol']?.toString() ?? '?',
                companyName: m['companyName']?.toString(),
                assetType: AssetType.fromString(m['assetType']?.toString()),
                signal: SignalLevel.values.firstWhere(
                  (e) => e.name == m['signal']?.toString(),
                  orElse: () => SignalLevel.unknown,
                ),
                confidence: (m['confidence'] as num?)?.toDouble() ?? 0,
                entryPrice: (m['entryPrice'] as num?)?.toDouble(),
                exitPrice: (m['exitPrice'] as num?)?.toDouble(),
                stopLoss: (m['stopLoss'] as num?)?.toDouble(),
                timeHorizon: m['timeHorizon']?.toString() ?? '-',
                thesis: m['thesis']?.toString() ?? '',
                hypeFactors: ((m['hypeFactors'] as List?) ?? const [])
                    .map((e) => e.toString())
                    .toList(),
                risks: ((m['risks'] as List?) ?? const [])
                    .map((e) => e.toString())
                    .toList(),
                generatedAt:
                    DateTime.tryParse(m['generatedAt']?.toString() ?? '') ??
                        DateTime.now(),
                riskTier: RiskTier.fromString(m['riskTier']?.toString()),
                positionAdvice: m['positionAdvice'] is Map
                    ? PositionAdvice.fromJson(
                        Map<String, dynamic>.from(m['positionAdvice'] as Map))
                    : null,
                analytics: m['analytics'] is Map
                    ? Analytics.fromJson(
                        Map<String, dynamic>.from(m['analytics'] as Map))
                    : null,
                fundamentals: m['fundamentals'] is Map
                    ? Fundamentals.fromJson(
                        Map<String, dynamic>.from(m['fundamentals'] as Map))
                    : null,
                explanation: m['explanation'] is Map
                    ? SignalExplanation.fromJson(
                        Map<String, dynamic>.from(m['explanation'] as Map))
                    : null,
              ))
          .toList();
    } catch (_) {
      return const [];
    }
  }
}
