import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/analytics.dart';
import '../../models/asset_type.dart';
import '../../models/stock_signal.dart';

/// Big "show your work" card for the Signal Detail screen.
/// Renders technical indicators, fundamentals, and Claude's factor scores.
class AnalyticsCard extends StatelessWidget {
  const AnalyticsCard({super.key, required this.signal});
  final StockSignal signal;

  @override
  Widget build(BuildContext context) {
    final a = signal.analytics;
    final f = signal.fundamentals;
    final hasAnything = a != null || f != null;
    if (!hasAnything) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.insights, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Text('How Claude scored this',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 12),
            if (a?.technicalScore != null) _TechnicalScoreBar(score: a!.technicalScore!),
            if (a?.factorScores != null) ...[
              const SizedBox(height: 12),
              _FactorScoresGrid(scores: a!.factorScores!),
            ],
            if (a?.drivers != null && a!.drivers.isNotEmpty) ...[
              const SizedBox(height: 12),
              _DriversBlock(drivers: a.drivers),
            ],
            if (a != null) ...[
              const SizedBox(height: 16),
              _Divider(label: 'Technicals'),
              _TechBlock(analytics: a, currentPrice: signal.quote?.price),
            ],
            if (f != null && signal.assetType == AssetType.stock) ...[
              const SizedBox(height: 16),
              _Divider(label: 'Fundamentals'),
              _FundamentalsBlock(fundamentals: f, currentPrice: signal.quote?.price),
            ],
            if (a?.technicalNotes != null && a!.technicalNotes.isNotEmpty) ...[
              const SizedBox(height: 16),
              _Divider(label: 'Computed signals'),
              for (final n in a.technicalNotes)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('• '),
                      Expanded(child: Text(n)),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TechnicalScoreBar extends StatelessWidget {
  const _TechnicalScoreBar({required this.score});
  final int score;

  @override
  Widget build(BuildContext context) {
    Color color;
    String label;
    if (score >= 70) {
      color = const Color(0xFF1B873F);
      label = 'Bullish posture';
    } else if (score >= 55) {
      color = const Color(0xFF3DB163);
      label = 'Lean bullish';
    } else if (score >= 45) {
      color = const Color(0xFF6B7280);
      label = 'Neutral';
    } else if (score >= 30) {
      color = const Color(0xFFE0763A);
      label = 'Lean bearish';
    } else {
      color = const Color(0xFFD23B3B);
      label = 'Bearish posture';
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('Composite technical score',
                style: Theme.of(context).textTheme.bodyMedium),
            const Spacer(),
            Text('$score / 100',
                style: TextStyle(color: color, fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: score / 100,
            minHeight: 10,
            color: color,
            backgroundColor: color.withOpacity(0.15),
          ),
        ),
        const SizedBox(height: 4),
        Text(label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color)),
      ],
    );
  }
}

class _FactorScoresGrid extends StatelessWidget {
  const _FactorScoresGrid({required this.scores});
  final FactorScores scores;

  @override
  Widget build(BuildContext context) {
    final entries = <MapEntry<String, int?>>[
      MapEntry('Trend', scores.trend),
      MapEntry('Momentum', scores.momentum),
      MapEntry('Valuation', scores.valuation),
      MapEntry('Quality', scores.quality),
      MapEntry('Volatility', scores.volatility),
      MapEntry('Sentiment', scores.sentiment),
    ].where((e) => e.value != null).toList();
    if (entries.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Factor breakdown', style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 6),
        for (final e in entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                SizedBox(width: 90, child: Text(e.key)),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: (e.value ?? 0) / 100,
                      color: _colorFor(e.value!),
                      backgroundColor: _colorFor(e.value!).withOpacity(0.15),
                      minHeight: 6,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 36,
                  child: Text('${e.value}',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                          color: _colorFor(e.value!),
                          fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Color _colorFor(int v) {
    if (v >= 70) return const Color(0xFF1B873F);
    if (v >= 55) return const Color(0xFF3DB163);
    if (v >= 45) return const Color(0xFF6B7280);
    if (v >= 30) return const Color(0xFFE0763A);
    return const Color(0xFFD23B3B);
  }
}

class _DriversBlock extends StatelessWidget {
  const _DriversBlock({required this.drivers});
  final List<String> drivers;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Top drivers', style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 4),
        for (final d in drivers)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 6, right: 8),
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary,
                    shape: BoxShape.circle,
                  ),
                ),
                Expanded(child: Text(d)),
              ],
            ),
          ),
      ],
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Row(
        children: [
          Text(label.toUpperCase(),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    letterSpacing: 1,
                    fontWeight: FontWeight.bold,
                  )),
          const SizedBox(width: 8),
          const Expanded(child: Divider()),
        ],
      ),
    );
  }
}

class _TechBlock extends StatelessWidget {
  const _TechBlock({required this.analytics, required this.currentPrice});
  final Analytics analytics;
  final double? currentPrice;

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.simpleCurrency();
    final pct = NumberFormat('+0.00;-0.00');
    final ma = analytics.movingAverages;
    final rsi = analytics.rsi;
    final macd = analytics.macd;
    final bb = analytics.bollinger;
    final stoch = analytics.stochastic;
    final rets = analytics.returns;

    Widget cell(String label, String value, {Color? color}) =>
        _MetricCell(label: label, value: value, color: color);

    String maRelLabel(double? ma) {
      if (ma == null || currentPrice == null) return '—';
      final diff = ((currentPrice! - ma) / ma) * 100;
      return '${fmt.format(ma)} (${pct.format(diff)}%)';
    }

    Color? maColor(double? ma) {
      if (ma == null || currentPrice == null) return null;
      return currentPrice! > ma ? Colors.green.shade700 : Colors.red.shade700;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            cell('20d MA', maRelLabel(ma?.sma20), color: maColor(ma?.sma20)),
            cell('50d MA', maRelLabel(ma?.sma50), color: maColor(ma?.sma50)),
            cell('200d MA', maRelLabel(ma?.sma200), color: maColor(ma?.sma200)),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            if (rsi != null)
              cell('RSI(14)', rsi.value.toStringAsFixed(1),
                  color: _rsiColor(rsi.value)),
            if (macd != null)
              cell(
                'MACD hist',
                macd.histogram.toStringAsFixed(3),
                color: macd.histogram >= 0
                    ? Colors.green.shade700
                    : Colors.red.shade700,
              ),
            if (macd?.bullishCross == true) const _Badge(text: 'Bull cross', color: Color(0xFF1B873F)),
            if (macd?.bearishCross == true) const _Badge(text: 'Bear cross', color: Color(0xFFD23B3B)),
            if (bb != null)
              cell('BB position', '${bb.positionPct.toStringAsFixed(0)}%',
                  color: _bbColor(bb.positionPct)),
            if (stoch?.k != null)
              cell('Stoch K', stoch!.k!.toStringAsFixed(1),
                  color: _rsiColor(stoch.k!)),
            if (analytics.atrPctOfPrice != null)
              cell('ATR', '${analytics.atrPctOfPrice!.toStringAsFixed(2)}%'),
            if (analytics.annualizedVolatilityPct != null)
              cell('Volatility',
                  '${analytics.annualizedVolatilityPct!.toStringAsFixed(1)}%'),
          ],
        ),
        const SizedBox(height: 10),
        if (rets != null)
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              if (rets.d5 != null)
                cell('5d', '${pct.format(rets.d5)}%',
                    color: _retColor(rets.d5!)),
              if (rets.d20 != null)
                cell('20d', '${pct.format(rets.d20)}%',
                    color: _retColor(rets.d20!)),
              if (rets.d60 != null)
                cell('60d', '${pct.format(rets.d60)}%',
                    color: _retColor(rets.d60!)),
              if (rets.d200 != null)
                cell('200d', '${pct.format(rets.d200)}%',
                    color: _retColor(rets.d200!)),
              if (analytics.maxDrawdown90dPct != null)
                cell('90d drawdown',
                    '${analytics.maxDrawdown90dPct!.toStringAsFixed(1)}%',
                    color: Colors.red.shade700),
              if (analytics.rangePositionPct != null)
                cell('60d range pos',
                    '${analytics.rangePositionPct}%'),
            ],
          ),
      ],
    );
  }

  Color? _rsiColor(double v) {
    if (v < 30) return Colors.green.shade700;
    if (v > 70) return Colors.red.shade700;
    return null;
  }

  Color? _bbColor(double v) {
    if (v < 10) return Colors.green.shade700;
    if (v > 90) return Colors.red.shade700;
    return null;
  }

  Color? _retColor(double v) {
    if (v == 0) return null;
    return v > 0 ? Colors.green.shade700 : Colors.red.shade700;
  }
}

class _FundamentalsBlock extends StatelessWidget {
  const _FundamentalsBlock(
      {required this.fundamentals, required this.currentPrice});
  final Fundamentals fundamentals;
  final double? currentPrice;

  @override
  Widget build(BuildContext context) {
    final f = fundamentals;
    final compact = NumberFormat.compact();
    final pct = NumberFormat('0.0');

    Widget cell(String label, String value, {Color? color}) =>
        _MetricCell(label: label, value: value, color: color);

    String? mkt() => f.marketCap == null
        ? null
        : '\$${compact.format(f.marketCap)}';

    String? margin(double? v) =>
        v == null ? null : '${pct.format(v * 100)}%';

    final children = <Widget>[];
    if (f.sector != null) children.add(cell('Sector', f.sector!));
    if (f.peRatio != null) {
      children.add(cell('P/E', f.peRatio!.toStringAsFixed(1)));
    }
    if (f.forwardPe != null) {
      children.add(cell('Fwd P/E', f.forwardPe!.toStringAsFixed(1)));
    }
    if (f.pegRatio != null) {
      children.add(cell('PEG', f.pegRatio!.toStringAsFixed(2),
          color: f.pegRatio! < 1
              ? Colors.green.shade700
              : (f.pegRatio! > 2 ? Colors.red.shade700 : null)));
    }
    if (f.priceToBook != null) {
      children.add(cell('P/B', f.priceToBook!.toStringAsFixed(2)));
    }
    if (f.priceToSales != null) {
      children.add(cell('P/S', f.priceToSales!.toStringAsFixed(2)));
    }
    if (f.profitMargin != null) {
      children.add(cell('Net margin', margin(f.profitMargin)!,
          color: f.profitMargin! > 0.10
              ? Colors.green.shade700
              : (f.profitMargin! < 0 ? Colors.red.shade700 : null)));
    }
    if (f.operatingMargin != null) {
      children.add(cell('Op margin', margin(f.operatingMargin)!));
    }
    if (f.returnOnEquity != null) {
      children.add(cell('ROE', margin(f.returnOnEquity)!,
          color: f.returnOnEquity! > 0.15 ? Colors.green.shade700 : null));
    }
    if (f.revenueGrowthYoY != null) {
      children.add(cell('Rev growth', margin(f.revenueGrowthYoY)!,
          color: f.revenueGrowthYoY! > 0
              ? Colors.green.shade700
              : Colors.red.shade700));
    }
    if (f.earningsGrowthYoY != null) {
      children.add(cell('EPS growth', margin(f.earningsGrowthYoY)!,
          color: f.earningsGrowthYoY! > 0
              ? Colors.green.shade700
              : Colors.red.shade700));
    }
    if (f.dividendYield != null) {
      children.add(cell('Div yield', margin(f.dividendYield)!));
    }
    if (f.beta != null) {
      children.add(cell('Beta', f.beta!.toStringAsFixed(2),
          color: f.beta! > 1.5 ? Colors.orange.shade800 : null));
    }
    if (f.marketCap != null) children.add(cell('Market cap', mkt()!));
    if (f.week52High != null && f.week52Low != null) {
      children.add(cell('52w range',
          '\$${f.week52Low!.toStringAsFixed(2)}–\$${f.week52High!.toStringAsFixed(2)}'));
    }
    if (f.analystTargetPrice != null && currentPrice != null) {
      final upside =
          ((f.analystTargetPrice! - currentPrice!) / currentPrice!) * 100;
      children.add(cell(
        'Analyst target',
        '\$${f.analystTargetPrice!.toStringAsFixed(2)} (${upside >= 0 ? '+' : ''}${upside.toStringAsFixed(1)}%)',
        color: upside >= 0 ? Colors.green.shade700 : Colors.red.shade700,
      ));
    }

    if (children.isEmpty) {
      return const Text('Fundamentals unavailable (check Alpha Vantage key).');
    }
    return Wrap(spacing: 12, runSpacing: 8, children: children);
  }
}

class _MetricCell extends StatelessWidget {
  const _MetricCell({required this.label, required this.value, this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.5),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color:
                        Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
                  )),
          Text(value,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: color,
              )),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(text,
          style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w600)),
    );
  }
}
