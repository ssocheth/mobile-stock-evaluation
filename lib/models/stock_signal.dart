// Data models for a Claude-generated stock signal.
// Pure Dart, no Flutter imports, so it's reusable on iOS too.

import 'analytics.dart';
import 'asset_type.dart';
import 'signal_explanation.dart';

/// Plain-English risk label Claude assigns to each asset based on volatility,
/// market cap, news flow, and how speculative the storyline is.
enum RiskTier {
  safeLongTerm,
  moderate,
  hypeHighRisk,
  unknown;

  static RiskTier fromString(String? raw) {
    final v = (raw ?? '').toUpperCase().replaceAll('-', '_');
    switch (v) {
      case 'SAFE_LONG_TERM':
      case 'SAFELONGTERM':
      case 'SAFE':
        return RiskTier.safeLongTerm;
      case 'MODERATE':
      case 'MEDIUM':
        return RiskTier.moderate;
      case 'HYPE_HIGH_RISK':
      case 'HYPEHIGHRISK':
      case 'HIGH_RISK':
      case 'HYPE':
        return RiskTier.hypeHighRisk;
      default:
        return RiskTier.unknown;
    }
  }

  String get label {
    switch (this) {
      case RiskTier.safeLongTerm:
        return 'Safe · long-term';
      case RiskTier.moderate:
        return 'Moderate';
      case RiskTier.hypeHighRisk:
        return 'High-risk · hype';
      case RiskTier.unknown:
        return 'Unrated';
    }
  }

  /// Short tag for filter chips.
  String get shortLabel {
    switch (this) {
      case RiskTier.safeLongTerm:
        return 'Safe';
      case RiskTier.moderate:
        return 'Moderate';
      case RiskTier.hypeHighRisk:
        return 'Hype';
      case RiskTier.unknown:
        return 'Unrated';
    }
  }
}

enum SignalLevel {
  strongBuy,
  buy,
  hold,
  sell,
  strongSell,
  unknown;

  static SignalLevel fromString(String? raw) {
    switch ((raw ?? '').toUpperCase()) {
      case 'STRONG_BUY':
        return SignalLevel.strongBuy;
      case 'BUY':
        return SignalLevel.buy;
      case 'HOLD':
        return SignalLevel.hold;
      case 'SELL':
        return SignalLevel.sell;
      case 'STRONG_SELL':
        return SignalLevel.strongSell;
      default:
        return SignalLevel.unknown;
    }
  }

  String get label {
    switch (this) {
      case SignalLevel.strongBuy:
        return 'Strong Buy';
      case SignalLevel.buy:
        return 'Buy';
      case SignalLevel.hold:
        return 'Hold';
      case SignalLevel.sell:
        return 'Sell';
      case SignalLevel.strongSell:
        return 'Strong Sell';
      case SignalLevel.unknown:
        return 'Unknown';
    }
  }

  bool get isActionable =>
      this == SignalLevel.strongBuy ||
      this == SignalLevel.strongSell ||
      this == SignalLevel.buy ||
      this == SignalLevel.sell;
}

class Quote {
  final String symbol;
  final double price;
  final double change;
  final double changePercent;
  final double high;
  final double low;
  final double previousClose;
  final DateTime fetchedAt;

  const Quote({
    required this.symbol,
    required this.price,
    required this.change,
    required this.changePercent,
    required this.high,
    required this.low,
    required this.previousClose,
    required this.fetchedAt,
  });

  factory Quote.fromJson(Map<String, dynamic> j) => Quote(
        symbol: j['symbol']?.toString() ?? '',
        price: _d(j['price']),
        change: _d(j['change']),
        changePercent: _d(j['changePercent']),
        high: _d(j['high']),
        low: _d(j['low']),
        previousClose: _d(j['previousClose']),
        fetchedAt: DateTime.tryParse(j['fetchedAt']?.toString() ?? '') ?? DateTime.now(),
      );
}

enum PositionAction { buyMore, hold, trim, sellAll, wait, unknown;
  static PositionAction fromString(String? raw) {
    switch ((raw ?? '').toUpperCase()) {
      case 'BUY_MORE':
        return PositionAction.buyMore;
      case 'HOLD':
        return PositionAction.hold;
      case 'TRIM':
        return PositionAction.trim;
      case 'SELL_ALL':
        return PositionAction.sellAll;
      case 'WAIT':
        return PositionAction.wait;
      default:
        return PositionAction.unknown;
    }
  }

  String get label {
    switch (this) {
      case PositionAction.buyMore:
        return 'Buy more';
      case PositionAction.hold:
        return 'Hold';
      case PositionAction.trim:
        return 'Trim';
      case PositionAction.sellAll:
        return 'Sell all';
      case PositionAction.wait:
        return 'Wait';
      case PositionAction.unknown:
        return '-';
    }
  }

  bool get isSellSide =>
      this == PositionAction.trim || this == PositionAction.sellAll;
}

class PositionAdvice {
  final bool owned;
  final PositionAction action;
  final String reason;
  final double? suggestedExitPrice;
  final double? lockInGainAt;
  final double? cutLossAt;
  final double? unrealizedPnlPct;

  const PositionAdvice({
    required this.owned,
    required this.action,
    required this.reason,
    this.suggestedExitPrice,
    this.lockInGainAt,
    this.cutLossAt,
    this.unrealizedPnlPct,
  });

  factory PositionAdvice.fromJson(Map<String, dynamic> j) => PositionAdvice(
        owned: j['owned'] == true,
        action: PositionAction.fromString(j['action']?.toString()),
        reason: j['reason']?.toString() ?? '',
        suggestedExitPrice: _dOrNull(j['suggestedExitPrice']),
        lockInGainAt: _dOrNull(j['lockInGainAt']),
        cutLossAt: _dOrNull(j['cutLossAt']),
        unrealizedPnlPct: _dOrNull(j['unrealizedPnlPct']),
      );

  Map<String, dynamic> toJson() => {
        'owned': owned,
        'action': action.name,
        'reason': reason,
        'suggestedExitPrice': suggestedExitPrice,
        'lockInGainAt': lockInGainAt,
        'cutLossAt': cutLossAt,
        'unrealizedPnlPct': unrealizedPnlPct,
      };
}

class StockSignal {
  final String symbol;
  final String? companyName;
  final AssetType assetType;
  final Quote? quote;
  final SignalLevel signal;
  final RiskTier riskTier;
  final double confidence;
  final double? entryPrice;
  final double? exitPrice;
  final double? stopLoss;
  final String timeHorizon;
  final String thesis;
  final List<String> hypeFactors;
  final List<String> risks;
  final DateTime generatedAt;
  final PositionAdvice? positionAdvice;
  final Analytics? analytics;
  final Fundamentals? fundamentals;
  final SignalExplanation? explanation;
  final String? error;

  const StockSignal({
    required this.symbol,
    required this.signal,
    required this.confidence,
    required this.timeHorizon,
    required this.thesis,
    required this.hypeFactors,
    required this.risks,
    required this.generatedAt,
    this.assetType = AssetType.stock,
    this.riskTier = RiskTier.unknown,
    this.companyName,
    this.quote,
    this.entryPrice,
    this.exitPrice,
    this.stopLoss,
    this.positionAdvice,
    this.analytics,
    this.fundamentals,
    this.explanation,
    this.error,
  });

  factory StockSignal.error(String symbol, String message) => StockSignal(
        symbol: symbol,
        signal: SignalLevel.unknown,
        confidence: 0,
        timeHorizon: '-',
        thesis: '',
        hypeFactors: const [],
        risks: const [],
        generatedAt: DateTime.now(),
        error: message,
      );

  factory StockSignal.fromJson(Map<String, dynamic> j) {
    if (j['error'] != null) {
      return StockSignal.error(j['symbol']?.toString() ?? '?', j['error'].toString());
    }
    final analysis = (j['analysis'] as Map<String, dynamic>?) ?? const {};
    final overview = j['overview'] as Map<String, dynamic>?;
    final analyticsJson = j['analytics'] as Map<String, dynamic>?;
    final factorScoresJson =
        analysis['factorScores'] as Map<String, dynamic>?;
    final drivers = ((analysis['drivers'] as List?) ?? const [])
        .map((e) => e.toString())
        .toList();
    final quoteJson = j['quote'] as Map<String, dynamic>?;
    final advice = analysis['positionAdvice'] as Map<String, dynamic>?;

    Analytics? analytics;
    if (analyticsJson != null) {
      analytics = Analytics.fromBackendJson(analyticsJson).copyWithClaude(
        factorScores: factorScoresJson == null
            ? null
            : FactorScores.fromJson(factorScoresJson),
        drivers: drivers,
      );
    } else if (factorScoresJson != null || drivers.isNotEmpty) {
      analytics = Analytics(
        factorScores: factorScoresJson == null
            ? null
            : FactorScores.fromJson(factorScoresJson),
        drivers: drivers,
      );
    }

    return StockSignal(
      symbol: (j['symbol'] ?? analysis['symbol'])?.toString() ?? '?',
      companyName: overview?['name']?.toString(),
      assetType: AssetType.fromString(j['assetType']?.toString()),
      analytics: analytics,
      fundamentals:
          overview == null ? null : Fundamentals.fromJson(overview),
      explanation: analysis['explanation'] is Map<String, dynamic>
          ? SignalExplanation.fromJson(
              analysis['explanation'] as Map<String, dynamic>)
          : null,
      quote: quoteJson == null ? null : Quote.fromJson(quoteJson),
      signal: SignalLevel.fromString(analysis['signal']?.toString()),
      riskTier: RiskTier.fromString(analysis['riskTier']?.toString()),
      confidence: _d(analysis['confidence']),
      entryPrice: _dOrNull(analysis['entryPrice']),
      exitPrice: _dOrNull(analysis['exitPrice']),
      stopLoss: _dOrNull(analysis['stopLoss']),
      timeHorizon: analysis['timeHorizon']?.toString() ?? 'swing',
      thesis: analysis['thesis']?.toString() ?? '',
      hypeFactors: _stringList(analysis['hypeFactors']),
      risks: _stringList(analysis['risks']),
      generatedAt: DateTime.tryParse(j['generatedAt']?.toString() ?? '') ?? DateTime.now(),
      positionAdvice: advice == null ? null : PositionAdvice.fromJson(advice),
    );
  }

  Map<String, dynamic> toJson() => {
        'symbol': symbol,
        'companyName': companyName,
        'assetType': assetType.name,
        'riskTier': riskTier.name,
        'signal': signal.name,
        'confidence': confidence,
        'entryPrice': entryPrice,
        'exitPrice': exitPrice,
        'stopLoss': stopLoss,
        'timeHorizon': timeHorizon,
        'thesis': thesis,
        'hypeFactors': hypeFactors,
        'risks': risks,
        'generatedAt': generatedAt.toIso8601String(),
        'price': quote?.price,
        'changePercent': quote?.changePercent,
        'positionAdvice': positionAdvice?.toJson(),
        'analytics': analytics?.toJson(),
        'fundamentals': fundamentals?.toJson(),
        'explanation': explanation?.toJson(),
      };
}

double _d(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? 0;
}

double? _dOrNull(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString());
}

List<String> _stringList(dynamic v) {
  if (v is List) return v.map((e) => e.toString()).toList();
  return const [];
}
