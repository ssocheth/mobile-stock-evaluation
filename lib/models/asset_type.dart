/// Whether an entry on the watchlist or in the portfolio is a stock or a crypto.
enum AssetType {
  stock,
  crypto;

  static AssetType fromString(String? raw) {
    final v = (raw ?? '').toLowerCase();
    if (v == 'crypto' || v == 'coin') return AssetType.crypto;
    return AssetType.stock;
  }

  String get label => this == AssetType.crypto ? 'Crypto' : 'Stock';
  String get apiName => this == AssetType.crypto ? 'crypto' : 'stock';

  /// Heuristic fallback for legacy data: anything in this set is treated as crypto.
  static const _knownCryptoTickers = <String>{
    'BTC', 'ETH', 'SOL', 'BNB', 'XRP', 'ADA', 'DOGE', 'AVAX', 'DOT', 'TRX',
    'LINK', 'MATIC', 'SHIB', 'LTC', 'BCH', 'ATOM', 'XLM', 'NEAR', 'APT',
    'ARB', 'OP', 'PEPE', 'UNI', 'FIL', 'INJ', 'TIA', 'SUI', 'TON', 'WIF',
  };

  static AssetType guessFromTicker(String ticker) {
    return _knownCryptoTickers.contains(ticker.toUpperCase())
        ? AssetType.crypto
        : AssetType.stock;
  }
}

/// A typed entry on the watchlist. Stored as JSON so we can persist mixed
/// asset types alongside each other.
class WatchlistItem {
  final String symbol;
  final AssetType type;

  const WatchlistItem({required this.symbol, required this.type});

  factory WatchlistItem.fromJson(Map<String, dynamic> j) => WatchlistItem(
        symbol: (j['symbol']?.toString() ?? '').toUpperCase(),
        type: AssetType.fromString(j['type']?.toString()),
      );

  Map<String, dynamic> toJson() => {
        'symbol': symbol,
        'type': type.name,
      };

  String get displaySymbol =>
      type == AssetType.crypto ? '$symbol-USD' : symbol;
}
