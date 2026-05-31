import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/asset_type.dart';
import '../models/position.dart';
import '../models/stock_signal.dart';
import '../models/trade_mode.dart';
import '../state/app_state.dart';
import 'import_screen.dart';
import 'log_transaction_screen.dart';
import 'signal_detail_screen.dart';

class PortfolioScreen extends StatefulWidget {
  const PortfolioScreen({super.key});

  @override
  State<PortfolioScreen> createState() => _PortfolioScreenState();
}

class _PortfolioScreenState extends State<PortfolioScreen> {
  TradeMode? _filter; // null = all

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final fmt = NumberFormat.simpleCurrency();
    final allPositions = app.positions;
    final positions = _filter == null
        ? allPositions
        : allPositions.where((p) => p.mode == _filter).toList();

    // Recompute summary for the visible subset so "Paper" view shows only
    // paper P/L, not the combined number.
    double cost = 0, market = 0, pnl = 0;
    for (final p in positions) {
      final px = app.signalFor(p.symbol)?.quote?.price ?? p.avgBuyPrice;
      cost += p.costBasis;
      market += px * p.shares;
      pnl += p.unrealizedPnl(px);
    }
    final pnlPct = cost > 0 ? (pnl / cost) * 100 : 0.0;

    final visibleTxns = _filter == null
        ? app.transactions
        : app.transactions.where((t) => t.mode == _filter).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Portfolio'),
        actions: [
          IconButton(
            tooltip: 'Import from broker',
            icon: const Icon(Icons.file_download_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ImportScreen()),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => app.refresh(),
        child: ListView(
          padding: const EdgeInsets.only(bottom: 100),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Wrap(
                spacing: 6,
                children: [
                  _filterChip(label: 'All', value: null),
                  _filterChip(label: 'Paper', value: TradeMode.paper),
                  _filterChip(label: 'Real', value: TradeMode.real),
                ],
              ),
            ),
            if (positions.isEmpty)
              _EmptyState(
                onLog: () => _openLog(context),
                filter: _filter,
              )
            else ...[
              _SummaryCard(
                cost: cost,
                market: market,
                pnl: pnl,
                pnlPct: pnlPct,
                fmt: fmt,
                modeLabel: _filter?.label,
              ),
              ...positions.map((p) {
                final signal = app.signalFor(p.symbol);
                return _PositionCard(
                  position: p,
                  signal: signal,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          SignalDetailScreen(symbol: p.symbol),
                    ),
                  ),
                  onSell: () => _openLog(context,
                      symbol: p.symbol, side: TxnSide.sell),
                  onBuy: () => _openLog(context,
                      symbol: p.symbol, side: TxnSide.buy),
                );
              }),
              const SizedBox(height: 24),
              if (visibleTxns.isNotEmpty)
                _TransactionsCard(transactions: visibleTxns),
            ],
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openLog(context),
        icon: const Icon(Icons.add),
        label: const Text('Log trade'),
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

  void _openLog(BuildContext context,
      {String? symbol, TxnSide side = TxnSide.buy}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            LogTransactionScreen(initialSymbol: symbol, initialSide: side),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.cost,
    required this.market,
    required this.pnl,
    required this.pnlPct,
    required this.fmt,
    this.modeLabel,
  });

  final double cost;
  final double market;
  final double pnl;
  final double pnlPct;
  final NumberFormat fmt;
  final String? modeLabel;

  @override
  Widget build(BuildContext context) {
    final pnlColor =
        pnl >= 0 ? Colors.green.shade700 : Colors.red.shade700;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(modeLabel == null ? 'Total value' : '$modeLabel total value',
                style: Theme.of(context).textTheme.bodySmall),
            Text(fmt.format(market),
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            Row(
              children: [
                Text('Cost ${fmt.format(cost)}',
                    style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(width: 16),
                Text(
                  '${pnl >= 0 ? '+' : ''}${fmt.format(pnl)} (${pnl >= 0 ? '+' : ''}${pnlPct.toStringAsFixed(2)}%)',
                  style:
                      TextStyle(color: pnlColor, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PositionCard extends StatelessWidget {
  const _PositionCard({
    required this.position,
    required this.signal,
    required this.onTap,
    required this.onBuy,
    required this.onSell,
  });

  final Position position;
  final StockSignal? signal;
  final VoidCallback onTap;
  final VoidCallback onBuy;
  final VoidCallback onSell;

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.simpleCurrency();
    final price = signal?.quote?.price ?? position.avgBuyPrice;
    final pnl = position.unrealizedPnl(price);
    final pnlPct = position.unrealizedPnlPct(price);
    final pnlColor = pnl >= 0 ? Colors.green.shade700 : Colors.red.shade700;
    final advice = signal?.positionAdvice;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(position.symbol,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(
                                        fontWeight: FontWeight.bold)),
                            const SizedBox(width: 6),
                            if (position.assetType == AssetType.crypto)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEB8B1F)
                                      .withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text('CRYPTO',
                                    style: TextStyle(
                                        color: Color(0xFFEB8B1F),
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700)),
                              ),
                            const SizedBox(width: 4),
                            _ModeBadge(mode: position.mode),
                          ],
                        ),
                        Text(
                          '${position.shares.toStringAsFixed(_sharesDecimals(position.shares))} ${position.assetType == AssetType.crypto ? 'coins' : 'sh'} @ ${fmt.format(position.avgBuyPrice)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(fmt.format(price),
                          style: Theme.of(context).textTheme.titleMedium),
                      Text(
                        '${pnl >= 0 ? '+' : ''}${fmt.format(pnl)} (${pnlPct >= 0 ? '+' : ''}${pnlPct.toStringAsFixed(2)}%)',
                        style: TextStyle(
                            color: pnlColor, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ],
              ),
              if (advice != null && advice.owned) ...[
                const SizedBox(height: 12),
                _AdviceChip(advice: advice, fmt: fmt),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: onBuy,
                    icon: const Icon(Icons.add),
                    label: const Text('Buy more'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: onSell,
                    icon: const Icon(Icons.remove),
                    label: const Text('Sell'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  int _sharesDecimals(double shares) =>
      shares == shares.roundToDouble() ? 0 : 4;
}

class _AdviceChip extends StatelessWidget {
  const _AdviceChip({required this.advice, required this.fmt});
  final PositionAdvice advice;
  final NumberFormat fmt;

  @override
  Widget build(BuildContext context) {
    Color color;
    switch (advice.action) {
      case PositionAction.sellAll:
        color = const Color(0xFFD23B3B);
        break;
      case PositionAction.trim:
        color = const Color(0xFFE0763A);
        break;
      case PositionAction.buyMore:
        color = const Color(0xFF1B873F);
        break;
      case PositionAction.hold:
        color = const Color(0xFF6B7280);
        break;
      default:
        color = Theme.of(context).disabledColor;
    }
    final bits = <String>[];
    if (advice.lockInGainAt != null) {
      bits.add('Target ${fmt.format(advice.lockInGainAt)}');
    }
    if (advice.cutLossAt != null) {
      bits.add('Stop ${fmt.format(advice.cutLossAt)}');
    }
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(advice.action.label,
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.w600)),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            bits.isEmpty ? advice.reason : '${bits.join(" · ")} — ${advice.reason}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}

class _TransactionsCard extends StatelessWidget {
  const _TransactionsCard({required this.transactions});
  final List<Transaction> transactions;

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.simpleCurrency();
    final df = DateFormat.yMMMd().add_jm();
    final recent = transactions.take(12).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Recent transactions',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    )),
            const SizedBox(height: 8),
            for (final t in recent)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Icon(
                      t.side == TxnSide.buy
                          ? Icons.arrow_upward
                          : Icons.arrow_downward,
                      size: 16,
                      color: t.side == TxnSide.buy
                          ? Colors.green.shade700
                          : Colors.red.shade700,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${t.side == TxnSide.buy ? "BUY" : "SELL"} ${t.symbol} '
                        '${t.shares.toStringAsFixed(t.shares == t.shares.roundToDouble() ? 0 : 4)} @ ${fmt.format(t.price)}',
                      ),
                    ),
                    Text(df.format(t.at),
                        style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onLog, this.filter});
  final VoidCallback onLog;
  final TradeMode? filter;

  @override
  Widget build(BuildContext context) {
    final blurb = filter == TradeMode.paper
        ? 'No paper trades yet. Paper-trade first to see if the AI signals actually work for you, before risking real money.'
        : filter == TradeMode.real
            ? 'No real positions yet. Switch to Paper to test the strategy first.'
            : 'Tell Stock Agent what you own and your average buy price. It will tailor sell alerts to your real entry — so "lock in 12%" actually means 12% for you.';
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 96, 32, 16),
      child: Column(
        children: [
          Icon(Icons.account_balance_wallet_outlined,
              size: 72, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 16),
          Text('No positions yet',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(blurb, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onLog,
            icon: const Icon(Icons.add),
            label: const Text('Log first buy'),
          ),
        ],
      ),
    );
  }
}

class _ModeBadge extends StatelessWidget {
  const _ModeBadge({required this.mode});
  final TradeMode mode;

  @override
  Widget build(BuildContext context) {
    final isPaper = mode == TradeMode.paper;
    final color = isPaper ? Colors.blueGrey.shade700 : Colors.green.shade700;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        mode.shortLabel,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}
