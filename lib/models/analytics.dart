// Technical + fundamental analytics returned from the backend for each asset.
// Kept loose (lots of nullables) because different data sources/tickers give
// us different fields. UI code should always check for null before rendering.

class MovingAverages {
  final double? sma20;
  final double? sma50;
  final double? sma200;
  final double? ema12;
  final double? ema26;

  const MovingAverages({this.sma20, this.sma50, this.sma200, this.ema12, this.ema26});

  factory MovingAverages.fromJson(Map<String, dynamic> j) => MovingAverages(
        sma20: _d(j['sma20']),
        sma50: _d(j['sma50']),
        sma200: _d(j['sma200']),
        ema12: _d(j['ema12']),
        ema26: _d(j['ema26']),
      );

  Map<String, dynamic> toJson() => {
        'sma20': sma20,
        'sma50': sma50,
        'sma200': sma200,
        'ema12': ema12,
        'ema26': ema26,
      };
}

class RsiReading {
  final double value;
  final List<double> last5;
  const RsiReading({required this.value, required this.last5});
  factory RsiReading.fromJson(Map<String, dynamic> j) => RsiReading(
        value: _d(j['value']) ?? 50,
        last5: ((j['last5'] as List?) ?? const [])
            .map((v) => _d(v) ?? 50)
            .toList()
            .cast<double>(),
      );
  Map<String, dynamic> toJson() => {'value': value, 'last5': last5};
}

class MacdReading {
  final double macd;
  final double signal;
  final double histogram;
  final bool bullishCross;
  final bool bearishCross;

  const MacdReading({
    required this.macd,
    required this.signal,
    required this.histogram,
    required this.bullishCross,
    required this.bearishCross,
  });

  factory MacdReading.fromJson(Map<String, dynamic> j) => MacdReading(
        macd: _d(j['macd']) ?? 0,
        signal: _d(j['signal']) ?? 0,
        histogram: _d(j['histogram']) ?? 0,
        bullishCross: j['bullishCross'] == true,
        bearishCross: j['bearishCross'] == true,
      );

  Map<String, dynamic> toJson() => {
        'macd': macd,
        'signal': signal,
        'histogram': histogram,
        'bullishCross': bullishCross,
        'bearishCross': bearishCross,
      };
}

class BollingerReading {
  final double upper;
  final double middle;
  final double lower;
  final double bandwidth;
  final double positionPct;

  const BollingerReading({
    required this.upper,
    required this.middle,
    required this.lower,
    required this.bandwidth,
    required this.positionPct,
  });

  factory BollingerReading.fromJson(Map<String, dynamic> j) => BollingerReading(
        upper: _d(j['upper']) ?? 0,
        middle: _d(j['middle']) ?? 0,
        lower: _d(j['lower']) ?? 0,
        bandwidth: _d(j['bandwidth']) ?? 0,
        positionPct: _d(j['positionPct']) ?? 50,
      );

  Map<String, dynamic> toJson() => {
        'upper': upper,
        'middle': middle,
        'lower': lower,
        'bandwidth': bandwidth,
        'positionPct': positionPct,
      };
}

class StochasticReading {
  final double? k;
  final double? d;
  const StochasticReading({this.k, this.d});
  factory StochasticReading.fromJson(Map<String, dynamic> j) =>
      StochasticReading(k: _d(j['k']), d: _d(j['d']));
  Map<String, dynamic> toJson() => {'k': k, 'd': d};
}

class Returns {
  final double? d1;
  final double? d5;
  final double? d20;
  final double? d60;
  final double? d200;
  const Returns({this.d1, this.d5, this.d20, this.d60, this.d200});
  factory Returns.fromJson(Map<String, dynamic> j) => Returns(
        d1: _d(j['d1']),
        d5: _d(j['d5']),
        d20: _d(j['d20']),
        d60: _d(j['d60']),
        d200: _d(j['d200']),
      );
  Map<String, dynamic> toJson() => {
        'd1': d1,
        'd5': d5,
        'd20': d20,
        'd60': d60,
        'd200': d200,
      };
}

class Analytics {
  final MovingAverages? movingAverages;
  final RsiReading? rsi;
  final MacdReading? macd;
  final BollingerReading? bollinger;
  final StochasticReading? stochastic;
  final double? atrPctOfPrice;
  final double? annualizedVolatilityPct;
  final Returns? returns;
  final double? maxDrawdown90dPct;
  final int? rangePositionPct;
  final double? rangeHigh;
  final double? rangeLow;
  final int? technicalScore;
  final List<String> technicalNotes;

  // Server-side factor scores from Claude's response.
  final FactorScores? factorScores;
  final List<String> drivers;

  const Analytics({
    this.movingAverages,
    this.rsi,
    this.macd,
    this.bollinger,
    this.stochastic,
    this.atrPctOfPrice,
    this.annualizedVolatilityPct,
    this.returns,
    this.maxDrawdown90dPct,
    this.rangePositionPct,
    this.rangeHigh,
    this.rangeLow,
    this.technicalScore,
    this.technicalNotes = const [],
    this.factorScores,
    this.drivers = const [],
  });

  /// Builds Analytics from the backend's full `analytics` block (raw indicators
  /// + technicalScore). Claude's factorScores + drivers are layered in
  /// separately via [copyWithFromClaude] because they come from analysis.
  factory Analytics.fromBackendJson(Map<String, dynamic> j) {
    final mom = j['momentum'] as Map<String, dynamic>?;
    final vol = j['volatility'] as Map<String, dynamic>?;
    final range = j['range60d'] as Map<String, dynamic>?;
    return Analytics(
      movingAverages: j['movingAverages'] is Map
          ? MovingAverages.fromJson(
              Map<String, dynamic>.from(j['movingAverages']))
          : null,
      rsi: mom?['rsi'] is Map
          ? RsiReading.fromJson(Map<String, dynamic>.from(mom!['rsi']))
          : null,
      macd: mom?['macd'] is Map
          ? MacdReading.fromJson(Map<String, dynamic>.from(mom!['macd']))
          : null,
      bollinger: vol?['bollinger'] is Map
          ? BollingerReading.fromJson(
              Map<String, dynamic>.from(vol!['bollinger']))
          : null,
      stochastic: mom?['stochastic'] is Map
          ? StochasticReading.fromJson(
              Map<String, dynamic>.from(mom!['stochastic']))
          : null,
      atrPctOfPrice: vol?['atr'] is Map
          ? _d((vol!['atr'] as Map)['pctOfPrice'])
          : null,
      annualizedVolatilityPct: vol?['historical'] is Map
          ? _d((vol!['historical'] as Map)['annualized'])
          : null,
      returns: j['returns'] is Map
          ? Returns.fromJson(Map<String, dynamic>.from(j['returns']))
          : null,
      maxDrawdown90dPct: _d(j['drawdown90d']),
      rangePositionPct: (range?['rangePositionPct'] as num?)?.toInt(),
      rangeHigh: _d(range?['rangeHigh']),
      rangeLow: _d(range?['rangeLow']),
      technicalScore: (j['technicalScore'] as num?)?.toInt(),
      technicalNotes: ((j['technicalNotes'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }

  Analytics copyWithClaude({FactorScores? factorScores, List<String>? drivers}) =>
      Analytics(
        movingAverages: movingAverages,
        rsi: rsi,
        macd: macd,
        bollinger: bollinger,
        stochastic: stochastic,
        atrPctOfPrice: atrPctOfPrice,
        annualizedVolatilityPct: annualizedVolatilityPct,
        returns: returns,
        maxDrawdown90dPct: maxDrawdown90dPct,
        rangePositionPct: rangePositionPct,
        rangeHigh: rangeHigh,
        rangeLow: rangeLow,
        technicalScore: technicalScore,
        technicalNotes: technicalNotes,
        factorScores: factorScores ?? this.factorScores,
        drivers: drivers ?? this.drivers,
      );

  Map<String, dynamic> toJson() => {
        'movingAverages': movingAverages?.toJson(),
        'rsi': rsi?.toJson(),
        'macd': macd?.toJson(),
        'bollinger': bollinger?.toJson(),
        'stochastic': stochastic?.toJson(),
        'atrPctOfPrice': atrPctOfPrice,
        'annualizedVolatilityPct': annualizedVolatilityPct,
        'returns': returns?.toJson(),
        'maxDrawdown90dPct': maxDrawdown90dPct,
        'rangePositionPct': rangePositionPct,
        'rangeHigh': rangeHigh,
        'rangeLow': rangeLow,
        'technicalScore': technicalScore,
        'technicalNotes': technicalNotes,
        'factorScores': factorScores?.toJson(),
        'drivers': drivers,
      };

  factory Analytics.fromJson(Map<String, dynamic> j) => Analytics(
        movingAverages: j['movingAverages'] is Map
            ? MovingAverages.fromJson(
                Map<String, dynamic>.from(j['movingAverages']))
            : null,
        rsi: j['rsi'] is Map
            ? RsiReading.fromJson(Map<String, dynamic>.from(j['rsi']))
            : null,
        macd: j['macd'] is Map
            ? MacdReading.fromJson(Map<String, dynamic>.from(j['macd']))
            : null,
        bollinger: j['bollinger'] is Map
            ? BollingerReading.fromJson(
                Map<String, dynamic>.from(j['bollinger']))
            : null,
        stochastic: j['stochastic'] is Map
            ? StochasticReading.fromJson(
                Map<String, dynamic>.from(j['stochastic']))
            : null,
        atrPctOfPrice: _d(j['atrPctOfPrice']),
        annualizedVolatilityPct: _d(j['annualizedVolatilityPct']),
        returns: j['returns'] is Map
            ? Returns.fromJson(Map<String, dynamic>.from(j['returns']))
            : null,
        maxDrawdown90dPct: _d(j['maxDrawdown90dPct']),
        rangePositionPct: (j['rangePositionPct'] as num?)?.toInt(),
        rangeHigh: _d(j['rangeHigh']),
        rangeLow: _d(j['rangeLow']),
        technicalScore: (j['technicalScore'] as num?)?.toInt(),
        technicalNotes: ((j['technicalNotes'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList(),
        factorScores: j['factorScores'] is Map
            ? FactorScores.fromJson(
                Map<String, dynamic>.from(j['factorScores']))
            : null,
        drivers: ((j['drivers'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList(),
      );
}

class FactorScores {
  final int? trend;
  final int? momentum;
  final int? valuation;
  final int? quality;
  final int? volatility;
  final int? sentiment;

  const FactorScores({
    this.trend,
    this.momentum,
    this.valuation,
    this.quality,
    this.volatility,
    this.sentiment,
  });

  factory FactorScores.fromJson(Map<String, dynamic> j) => FactorScores(
        trend: (j['trend'] as num?)?.toInt(),
        momentum: (j['momentum'] as num?)?.toInt(),
        valuation: (j['valuation'] as num?)?.toInt(),
        quality: (j['quality'] as num?)?.toInt(),
        volatility: (j['volatility'] as num?)?.toInt(),
        sentiment: (j['sentiment'] as num?)?.toInt(),
      );

  Map<String, dynamic> toJson() => {
        'trend': trend,
        'momentum': momentum,
        'valuation': valuation,
        'quality': quality,
        'volatility': volatility,
        'sentiment': sentiment,
      };
}

class Fundamentals {
  final String? name;
  final String? sector;
  final String? industry;
  final double? marketCap;
  final double? peRatio;
  final double? forwardPe;
  final double? pegRatio;
  final double? priceToBook;
  final double? priceToSales;
  final double? eps;
  final double? profitMargin;
  final double? operatingMargin;
  final double? returnOnEquity;
  final double? revenueGrowthYoY;
  final double? earningsGrowthYoY;
  final double? dividendYield;
  final double? beta;
  final double? week52High;
  final double? week52Low;
  final double? analystTargetPrice;

  const Fundamentals({
    this.name,
    this.sector,
    this.industry,
    this.marketCap,
    this.peRatio,
    this.forwardPe,
    this.pegRatio,
    this.priceToBook,
    this.priceToSales,
    this.eps,
    this.profitMargin,
    this.operatingMargin,
    this.returnOnEquity,
    this.revenueGrowthYoY,
    this.earningsGrowthYoY,
    this.dividendYield,
    this.beta,
    this.week52High,
    this.week52Low,
    this.analystTargetPrice,
  });

  factory Fundamentals.fromJson(Map<String, dynamic> j) => Fundamentals(
        name: j['name']?.toString(),
        sector: j['sector']?.toString(),
        industry: j['industry']?.toString(),
        marketCap: _d(j['marketCap']),
        peRatio: _d(j['peRatio']),
        forwardPe: _d(j['forwardPe']),
        pegRatio: _d(j['pegRatio']),
        priceToBook: _d(j['priceToBook']),
        priceToSales: _d(j['priceToSales']),
        eps: _d(j['eps']),
        profitMargin: _d(j['profitMargin']),
        operatingMargin: _d(j['operatingMargin']),
        returnOnEquity: _d(j['returnOnEquity']),
        revenueGrowthYoY: _d(j['revenueGrowthYoY']),
        earningsGrowthYoY: _d(j['earningsGrowthYoY']),
        dividendYield: _d(j['dividendYield']),
        beta: _d(j['beta']),
        week52High: _d(j['week52High']),
        week52Low: _d(j['week52Low']),
        analystTargetPrice: _d(j['analystTargetPrice']),
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'sector': sector,
        'industry': industry,
        'marketCap': marketCap,
        'peRatio': peRatio,
        'forwardPe': forwardPe,
        'pegRatio': pegRatio,
        'priceToBook': priceToBook,
        'priceToSales': priceToSales,
        'eps': eps,
        'profitMargin': profitMargin,
        'operatingMargin': operatingMargin,
        'returnOnEquity': returnOnEquity,
        'revenueGrowthYoY': revenueGrowthYoY,
        'earningsGrowthYoY': earningsGrowthYoY,
        'dividendYield': dividendYield,
        'beta': beta,
        'week52High': week52High,
        'week52Low': week52Low,
        'analystTargetPrice': analystTargetPrice,
      };
}

double? _d(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString());
}
