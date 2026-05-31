import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/position.dart';
import '../models/stock_signal.dart';
import '../state/app_state.dart';
import 'log_transaction_screen.dart';
import 'theme.dart';
import 'widgets/analytics_card.dart';
import 'widgets/explanation_card.dart';

class SignalDetailScreen extends StatelessWidget {
  const SignalDetailScreen({super.key, required this.symbol});

  final String symbol;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final signal = app.signalFor(symbol);
    if (signal == null) {
      return Scaffold(
        appBar: AppBar(title: Text(symbol)),
        body: const Center(child: Text('No data yet.')),
      );
    }
    final color = SignalColors.forSignal(signal.signal, context);
    final fmt = NumberFormat.simpleCurrency();

    return Scaffold(
      appBar: AppBar(
        title: Text(signal.symbol),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: app.loading ? null : () => app.refresh(),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (signal.error != null)
            Card(
              color: Colors.red.withOpacity(0.06),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text('Error: ${signal.error}'),
              ),
            )
          else ...[
            _HeaderBlock(signal: signal, color: color, fmt: fmt),
            const SizedBox(height: 12),
            ExplanationCard(signal: signal),
            const SizedBox(height: 12),
            _PositionBlock(symbol: signal.symbol),
            const SizedBox(height: 12),
            AnalyticsCard(signal: signal),
            const SizedBox(height: 12),
            if (signal.hypeFactors.isNotEmpty)
              _BulletsCard(
                title: 'Hype factors',
                bullets: signal.hypeFactors,
                icon: Icons.local_fire_department,
              ),
            if (signal.risks.isNotEmpty)
              _BulletsCard(
                title: 'Risks',
                bullets: signal.risks,
                icon: Icons.warning_amber_rounded,
              ),
            const SizedBox(height: 16),
            Text(
              'Generated ${DateFormat.yMMMd().add_jm().format(signal.generatedAt)}',
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'This is AI-generated analysis, not financial advice. Markets can move against any thesis. Confirm with your own research before trading.',
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HeaderBlock extends StatelessWidget {
  const _HeaderBlock(
      {required this.signal, required this.color, required this.fmt});

  final StockSignal signal;
  final Color color;
  final NumberFormat fmt;

  @override
  Widget build(BuildContext context) {
    final quote = signal.quote;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    signal.signal.label,
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 8),
                Text('${(signal.confidence * 100).round()}% confidence'),
                const Spacer(),
                Text(signal.timeHorizon,
                    style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
            const SizedBox(height: 16),
            if (quote != null) ...[
              Text('Current: ${fmt.format(quote.price)}',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                'Change: ${quote.change >= 0 ? '+' : ''}${quote.change.toStringAsFixed(2)}  '
                '(${quote.changePercent >= 0 ? '+' : ''}${quote.changePercent.toStringAsFixed(2)}%)',
                style: TextStyle(
                  color: quote.changePercent >= 0
                      ? Colors.green.shade700
                      : Colors.red.shade700,
                ),
              ),
              const SizedBox(height: 12),
            ],
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                if (signal.entryPrice != null)
                  _Pill(label: 'Entry', value: fmt.format(signal.entryPrice)),
                if (signal.exitPrice != null)
                  _Pill(
                      label: 'Target', value: fmt.format(signal.exitPrice)),
                if (signal.stopLoss != null)
                  _Pill(label: 'Stop', value: fmt.format(signal.stopLoss)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceVariant,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$label: ', style: Theme.of(context).textTheme.bodySmall),
          Text(value,
              style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}


class _PositionBlock extends StatelessWidget {
  const _PositionBlock({required this.symbol});
  final String symbol;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final position = app.positionFor(symbol);
    final signal = app.signalFor(symbol);
    final advice = signal?.positionAdvice;
    final fmt = NumberFormat.simpleCurrency();

    // Always show the Buy/Sell action row, regardless of whether the user owns
    // it yet, so logging the first trade is one tap away.
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.account_balance_wallet_outlined,
                    color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Text('Your position',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 8),
            if (position == null)
              const Text('You do not own this stock yet.')
            else
              _ownedBlock(context, position, signal, fmt),
            if (position != null && advice != null && advice.owned) ...[
              const SizedBox(height: 12),
              _adviceBlock(context, advice, fmt),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                FilledButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => LogTransactionScreen(
                          initialSymbol: symbol, initialSide: TxnSide.buy),
                    ),
                  ),
                  icon: const Icon(Icons.add),
                  label: const Text('Log buy'),
                ),
                const SizedBox(width: 8),
                if (position != null)
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => LogTransactionScreen(
                            initialSymbol: symbol, initialSide: TxnSide.sell),
                      ),
                    ),
                    icon: const Icon(Icons.remove),
                    label: const Text('Log sell'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _ownedBlock(BuildContext context, Position p, StockSignal? signal,
      NumberFormat fmt) {
    final price = signal?.quote?.price ?? p.avgBuyPrice;
    final pnl = p.unrealizedPnl(price);
    final pnlPct = p.unrealizedPnlPct(price);
    final pnlColor = pnl >= 0 ? Colors.green.shade700 : Colors.red.shade700;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
            '${p.shares.toStringAsFixed(p.shares == p.shares.roundToDouble() ? 0 : 4)} sh @ ${fmt.format(p.avgBuyPrice)} avg'),
        const SizedBox(height: 4),
        Text(
          'Unrealized P/L: ${pnl >= 0 ? '+' : ''}${fmt.format(pnl)} '
          '(${pnlPct >= 0 ? '+' : ''}${pnlPct.toStringAsFixed(2)}%)',
          style:
              TextStyle(color: pnlColor, fontWeight: FontWeight.w600),
        ),
        if (p.realizedPnl != 0) ...[
          const SizedBox(height: 2),
          Text('Realized so far: ${fmt.format(p.realizedPnl)}',
              style: Theme.of(context).textTheme.bodySmall),
        ],
      ],
    );
  }

  Widget _adviceBlock(
      BuildContext context, PositionAdvice advice, NumberFormat fmt) {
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
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
                child: Text(advice.reason,
                    style: Theme.of(context).textTheme.bodyMedium),
              ),
            ],
          ),
          if (advice.lockInGainAt != null ||
              advice.cutLossAt != null ||
              advice.suggestedExitPrice != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                if (advice.lockInGainAt != null)
                  _pill('Lock gain at', fmt.format(advice.lockInGainAt),
                      context),
                if (advice.cutLossAt != null)
                  _pill('Cut loss at', fmt.format(advice.cutLossAt), context),
                if (advice.suggestedExitPrice != null)
                  _pill('Suggested exit',
                      fmt.format(advice.suggestedExitPrice), context),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _pill(String label, String value, BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text('$label: $value',
            style: Theme.of(context).textTheme.bodySmall),
      );
}

class _BulletsCard extends StatelessWidget {
  const _BulletsCard({
    required this.title,
    required this.bullets,
    required this.icon,
  });

  final String title;
  final List<String> bullets;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 20),
                const SizedBox(width: 6),
                Text(title,
                    style:
                        Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            )),
              ],
            ),
            const SizedBox(height: 8),
            for (final b in bullets)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('• '),
                    Expanded(child: Text(b)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
