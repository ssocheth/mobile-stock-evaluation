import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/closed_trade.dart';
import '../models/trade_mode.dart';
import '../services/portfolio_stats.dart';
import '../state/app_state.dart';

/// Closed-trades archive + performance stats. Filtered by paper/real mode.
class PerformanceScreen extends StatefulWidget {
  const PerformanceScreen({super.key});

  @override
  State<PerformanceScreen> createState() => _PerformanceScreenState();
}

class _PerformanceScreenState extends State<PerformanceScreen> {
  TradeMode? _filter; // null = both

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final allTrades = app.closedTrades;
    final visible = _filter == null
        ? allTrades
        : allTrades.where((t) => t.mode == _filter).toList();
    final stats = PortfolioStats.from(visible);
    final fmt = NumberFormat.simpleCurrency();

    return Scaffold(
      appBar: AppBar(title: const Text('Performance')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Wrap(
              spacing: 6,
              children: [
                _filterChip(label: 'All', value: null),
                _filterChip(label: 'Paper', value: TradeMode.paper),
                _filterChip(label: 'Real', value: TradeMode.real),
              ],
            ),
          ),
          if (visible.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: _EmptyState(),
            )
          else ...[
            _SummaryCard(stats: stats, fmt: fmt),
            if (stats.bySymbol.isNotEmpty)
              _BySymbolCard(stats: stats, fmt: fmt),
            _SectionHeader(title: 'All closed trades'),
            for (final t in visible)
              _TradeRow(trade: t, fmt: fmt),
          ],
        ],
      ),
    );
  }

  Widget _filterChip({required String label, required TradeMode? value}) {
    return FilterChip(
      label: Text(label),
      selected: _filter == value,
      onSelected: (_) => setState(() => _filter = value),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.stats, required this.fmt});
  final PortfolioStats stats;
  final NumberFormat fmt;

  @override
  Widget build(BuildContext context) {
    final pnlColor = stats.totalRealizedPnl >= 0
        ? Colors.green.shade700
        : Colors.red.shade700;
    final winRateColor = stats.winRatePct >= 50
        ? Colors.green.shade700
        : Colors.red.shade700;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Realized P/L',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            Text(
              '${stats.totalRealizedPnl >= 0 ? '+' : ''}${fmt.format(stats.totalRealizedPnl)}',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: pnlColor,
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 12,
              children: [
                _Stat(
                    label: 'Trades',
                    value: '${stats.totalTrades}'),
                _Stat(
                    label: 'Win rate',
                    value: '${stats.winRatePct.toStringAsFixed(0)}%',
                    color: winRateColor),
                _Stat(
                    label: 'Wins / Losses',
                    value: '${stats.winningTrades} / ${stats.losingTrades}'),
                _Stat(
                    label: 'Avg win',
                    value: '+${fmt.format(stats.averageWin)}',
                    color: Colors.green.shade700),
                _Stat(
                    label: 'Avg loss',
                    value: fmt.format(stats.averageLoss),
                    color: Colors.red.shade700),
                _Stat(
                    label: 'Profit factor',
                    value: stats.profitFactor.isFinite
                        ? stats.profitFactor.toStringAsFixed(2)
                        : '∞',
                    color: stats.profitFactor >= 1.5
                        ? Colors.green.shade700
                        : Colors.amber.shade800),
                _Stat(
                    label: 'Avg hold',
                    value: '${stats.averageHoldingDays.toStringAsFixed(0)}d'),
                if (stats.bestTrade != null)
                  _Stat(
                      label: 'Best',
                      value: '${stats.bestTrade!.symbol}: '
                          '+${fmt.format(stats.bestPnl)}',
                      color: Colors.green.shade700),
                if (stats.worstTrade != null)
                  _Stat(
                      label: 'Worst',
                      value: '${stats.worstTrade!.symbol}: '
                          '${fmt.format(stats.worstPnl)}',
                      color: Colors.red.shade700),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BySymbolCard extends StatelessWidget {
  const _BySymbolCard({required this.stats, required this.fmt});
  final PortfolioStats stats;
  final NumberFormat fmt;

  @override
  Widget build(BuildContext context) {
    final rows = stats.bySymbol.values.toList()
      ..sort((a, b) => b.realizedPnl.compareTo(a.realizedPnl));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('By symbol',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    )),
            const SizedBox(height: 8),
            for (final s in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    SizedBox(
                      width: 72,
                      child: Text(s.symbol,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    SizedBox(
                      width: 76,
                      child: Text('${s.trades} trade${s.trades == 1 ? '' : 's'}',
                          style: Theme.of(context).textTheme.bodySmall),
                    ),
                    SizedBox(
                      width: 80,
                      child: Text(
                          '${s.winRatePct.toStringAsFixed(0)}% win',
                          style: Theme.of(context).textTheme.bodySmall),
                    ),
                    Expanded(
                      child: Text(
                        '${s.realizedPnl >= 0 ? '+' : ''}${fmt.format(s.realizedPnl)}',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          color: s.realizedPnl >= 0
                              ? Colors.green.shade700
                              : Colors.red.shade700,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Text(title.toUpperCase(),
          style: TextStyle(
            fontSize: 12,
            letterSpacing: 1,
            fontWeight: FontWeight.bold,
            color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
          )),
    );
  }
}

class _TradeRow extends StatelessWidget {
  const _TradeRow({required this.trade, required this.fmt});
  final ClosedTrade trade;
  final NumberFormat fmt;

  @override
  Widget build(BuildContext context) {
    final positive = trade.realizedPnl >= 0;
    final color = positive ? Colors.green.shade700 : Colors.red.shade700;
    final df = DateFormat('MMM d');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: trade.mode == TradeMode.paper
                    ? Colors.blueGrey.withOpacity(0.15)
                    : Colors.green.withOpacity(0.15),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                trade.mode.shortLabel,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: trade.mode == TradeMode.paper
                      ? Colors.blueGrey.shade700
                      : Colors.green.shade700,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(trade.symbol,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 16)),
                  Text(
                    '${trade.sharesTotal.toStringAsFixed(_decimals(trade.sharesTotal))} '
                    '${trade.assetType.name == 'crypto' ? 'coins' : 'sh'} · '
                    '${fmt.format(trade.avgBuyPrice)} → ${fmt.format(trade.avgSellPrice)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Text(
                    '${df.format(trade.openedAt)} → ${df.format(trade.closedAt)} · ${trade.holdingDays}d held',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${positive ? '+' : ''}${fmt.format(trade.realizedPnl)}',
                  style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.bold,
                      fontSize: 16),
                ),
                Text(
                  '${positive ? '+' : ''}${trade.realizedPnlPct.toStringAsFixed(2)}%',
                  style: TextStyle(color: color),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  int _decimals(double s) => s == s.roundToDouble() ? 0 : 4;
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.color});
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
                    color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
                  )),
          Text(value,
              style: TextStyle(
                  fontWeight: FontWeight.w600, color: color)),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(Icons.bar_chart,
            size: 64, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 16),
        Text('No closed trades yet',
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        const Text(
          'Log a buy and a matching sell on the Portfolio tab. Once a position closes (shares back to 0), it shows up here with full P/L stats.',
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
