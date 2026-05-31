// Portfolio data types: a Position is the current open holding for a symbol,
// and a Transaction is one BUY or SELL event that contributed to it.
// All math here is plain Dart so it works the same on Android and iOS.

import 'asset_type.dart';
import 'trade_mode.dart';
import 'transaction_source.dart';

enum TxnSide { buy, sell }

class Transaction {
  final String id;
  final String symbol;
  final TxnSide side;
  final double shares;
  final double price;
  final DateTime at;
  final TradeMode mode;
  final TransactionSource source;
  final String? note;

  const Transaction({
    required this.id,
    required this.symbol,
    required this.side,
    required this.shares,
    required this.price,
    required this.at,
    this.mode = TradeMode.paper,
    this.source = TransactionSource.manual,
    this.note,
  });

  double get totalValue => shares * price;

  Map<String, dynamic> toJson() => {
        'id': id,
        'symbol': symbol,
        'side': side.name,
        'shares': shares,
        'price': price,
        'at': at.toIso8601String(),
        'mode': mode.name,
        'source': source.name,
        'note': note,
      };

  factory Transaction.fromJson(Map<String, dynamic> j) => Transaction(
        id: j['id']?.toString() ?? '',
        symbol: (j['symbol']?.toString() ?? '').toUpperCase(),
        side: (j['side']?.toString() == 'sell') ? TxnSide.sell : TxnSide.buy,
        shares: (j['shares'] as num?)?.toDouble() ?? 0,
        price: (j['price'] as num?)?.toDouble() ?? 0,
        at: DateTime.tryParse(j['at']?.toString() ?? '') ?? DateTime.now(),
        mode: j['mode'] == null
            ? TradeMode.real // legacy data: assume it was tracked as real
            : TradeMode.fromString(j['mode']?.toString()),
        source: TransactionSource.fromString(j['source']?.toString()),
        note: j['note']?.toString(),
      );
}

/// An open position. `shares` may be 0 once fully sold — keep it around so
/// realized P/L history is recoverable from the transaction log.
class Position {
  final String symbol;
  final AssetType assetType;
  final TradeMode mode;
  final double shares;
  final double avgBuyPrice;
  final DateTime openedAt;
  final DateTime updatedAt;
  final double realizedPnl;
  final String? note;

  const Position({
    required this.symbol,
    required this.assetType,
    required this.shares,
    required this.avgBuyPrice,
    required this.openedAt,
    required this.updatedAt,
    this.mode = TradeMode.paper,
    this.realizedPnl = 0,
    this.note,
  });

  bool get isOpen => shares > 0;
  double get costBasis => shares * avgBuyPrice;

  double unrealizedPnl(double currentPrice) =>
      isOpen ? (currentPrice - avgBuyPrice) * shares : 0;

  double unrealizedPnlPct(double currentPrice) {
    if (!isOpen || avgBuyPrice == 0) return 0;
    return (currentPrice - avgBuyPrice) / avgBuyPrice * 100;
  }

  Position copyWith({
    AssetType? assetType,
    TradeMode? mode,
    double? shares,
    double? avgBuyPrice,
    DateTime? updatedAt,
    double? realizedPnl,
    String? note,
  }) =>
      Position(
        symbol: symbol,
        assetType: assetType ?? this.assetType,
        mode: mode ?? this.mode,
        shares: shares ?? this.shares,
        avgBuyPrice: avgBuyPrice ?? this.avgBuyPrice,
        openedAt: openedAt,
        updatedAt: updatedAt ?? this.updatedAt,
        realizedPnl: realizedPnl ?? this.realizedPnl,
        note: note ?? this.note,
      );

  Map<String, dynamic> toJson() => {
        'symbol': symbol,
        'assetType': assetType.name,
        'mode': mode.name,
        'shares': shares,
        'avgBuyPrice': avgBuyPrice,
        'openedAt': openedAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'realizedPnl': realizedPnl,
        'note': note,
      };

  factory Position.fromJson(Map<String, dynamic> j) {
    final symbol = (j['symbol']?.toString() ?? '').toUpperCase();
    final typeRaw = j['assetType']?.toString();
    return Position(
      symbol: symbol,
      assetType: typeRaw != null
          ? AssetType.fromString(typeRaw)
          : AssetType.guessFromTicker(symbol),
      mode: j['mode'] == null
          ? TradeMode.real // legacy data: assume already-real
          : TradeMode.fromString(j['mode']?.toString()),
      shares: (j['shares'] as num?)?.toDouble() ?? 0,
      avgBuyPrice: (j['avgBuyPrice'] as num?)?.toDouble() ?? 0,
      openedAt:
          DateTime.tryParse(j['openedAt']?.toString() ?? '') ?? DateTime.now(),
      updatedAt:
          DateTime.tryParse(j['updatedAt']?.toString() ?? '') ?? DateTime.now(),
      realizedPnl: (j['realizedPnl'] as num?)?.toDouble() ?? 0,
      note: j['note']?.toString(),
    );
  }

  /// Compact representation we send to the backend so Claude can see your
  /// real entry price and tailor its sell-now / hold advice.
  Map<String, dynamic> toApiPayload() => {
        'symbol': symbol,
        'assetType': assetType.name,
        'mode': mode.name,
        'shares': shares,
        'avgBuyPrice': avgBuyPrice,
        'openedAt': openedAt.toIso8601String(),
        'realizedPnl': realizedPnl,
      };
}
