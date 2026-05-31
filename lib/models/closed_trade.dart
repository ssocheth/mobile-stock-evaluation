import 'asset_type.dart';
import 'trade_mode.dart';

/// A completed round-trip trade — the position was fully bought, fully sold,
/// and is now zero shares.
///
/// Built from the underlying Position + Transaction history when the user
/// sells down to zero. We snapshot the result so historical performance
/// stats don't break if the same ticker is later re-traded.
class ClosedTrade {
  final String id;
  final String symbol;
  final AssetType assetType;
  final TradeMode mode;
  final double sharesTotal;
  final double avgBuyPrice;
  final double avgSellPrice;
  final double realizedPnl;
  final double realizedPnlPct;
  final DateTime openedAt;
  final DateTime closedAt;
  final int buyCount;
  final int sellCount;

  const ClosedTrade({
    required this.id,
    required this.symbol,
    required this.assetType,
    required this.mode,
    required this.sharesTotal,
    required this.avgBuyPrice,
    required this.avgSellPrice,
    required this.realizedPnl,
    required this.realizedPnlPct,
    required this.openedAt,
    required this.closedAt,
    required this.buyCount,
    required this.sellCount,
  });

  bool get isWin => realizedPnl > 0;
  int get holdingDays => closedAt.difference(openedAt).inDays;

  Map<String, dynamic> toJson() => {
        'id': id,
        'symbol': symbol,
        'assetType': assetType.name,
        'mode': mode.name,
        'sharesTotal': sharesTotal,
        'avgBuyPrice': avgBuyPrice,
        'avgSellPrice': avgSellPrice,
        'realizedPnl': realizedPnl,
        'realizedPnlPct': realizedPnlPct,
        'openedAt': openedAt.toIso8601String(),
        'closedAt': closedAt.toIso8601String(),
        'buyCount': buyCount,
        'sellCount': sellCount,
      };

  factory ClosedTrade.fromJson(Map<String, dynamic> j) => ClosedTrade(
        id: j['id']?.toString() ?? '',
        symbol: (j['symbol']?.toString() ?? '').toUpperCase(),
        assetType: AssetType.fromString(j['assetType']?.toString()),
        mode: TradeMode.fromString(j['mode']?.toString()),
        sharesTotal: (j['sharesTotal'] as num?)?.toDouble() ?? 0,
        avgBuyPrice: (j['avgBuyPrice'] as num?)?.toDouble() ?? 0,
        avgSellPrice: (j['avgSellPrice'] as num?)?.toDouble() ?? 0,
        realizedPnl: (j['realizedPnl'] as num?)?.toDouble() ?? 0,
        realizedPnlPct: (j['realizedPnlPct'] as num?)?.toDouble() ?? 0,
        openedAt:
            DateTime.tryParse(j['openedAt']?.toString() ?? '') ?? DateTime.now(),
        closedAt:
            DateTime.tryParse(j['closedAt']?.toString() ?? '') ?? DateTime.now(),
        buyCount: (j['buyCount'] as num?)?.toInt() ?? 0,
        sellCount: (j['sellCount'] as num?)?.toInt() ?? 0,
      );

  /// Compact payload for the Claude prompt — drops the IDs/counts that
  /// aren't useful for analysis.
  Map<String, dynamic> toApiPayload() => {
        'symbol': symbol,
        'mode': mode.name,
        'shares': sharesTotal,
        'avgBuyPrice': avgBuyPrice,
        'avgSellPrice': avgSellPrice,
        'realizedPnl': realizedPnl,
        'realizedPnlPct': realizedPnlPct,
        'openedAt': openedAt.toIso8601String(),
        'closedAt': closedAt.toIso8601String(),
        'holdingDays': holdingDays,
      };
}
