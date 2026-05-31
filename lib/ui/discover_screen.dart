import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/asset_type.dart';
import '../services/api_client.dart';
import '../state/app_state.dart';
import 'signal_detail_screen.dart';

/// Scanner tab: hype candidates + dip-buy candidates.
/// "Hype" = currently moving hard or trending. "Dip-buy" = oscillating tickers
/// currently near the bottom of their 60-day range.
class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final app = context.read<AppState>();
      if (app.discover == null) app.refreshDiscover();
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final discover = app.discover;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Discover'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: app.loadingDiscover ? null : () => app.refreshDiscover(),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => app.refreshDiscover(),
        child: discover == null
            ? ListView(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(32, 96, 32, 16),
                  child: Column(
                    children: [
                      if (app.loadingDiscover)
                        const CircularProgressIndicator()
                      else ...[
                        Icon(Icons.travel_explore,
                            size: 64,
                            color:
                                Theme.of(context).colorScheme.primary),
                        const SizedBox(height: 16),
                        Text('Scan the market',
                            style:
                                Theme.of(context).textTheme.titleLarge),
                        const SizedBox(height: 8),
                        const Text(
                          'Pull down to find trending hype stocks/coins and oscillating tickers currently near the bottom of their recent range.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: () => app.refreshDiscover(),
                          icon: const Icon(Icons.refresh),
                          label: const Text('Scan now'),
                        ),
                      ],
                    ],
                  ),
                ),
              ])
            : ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Text(
                      'Generated ${DateFormat.jm().format(discover.generatedAt)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  _Section(
                    title: 'Trending now · potential hype',
                    icon: Icons.local_fire_department,
                    color: const Color(0xFFE0763A),
                    subtitle:
                        'Big movers and trending coins. Hype ≠ quality — verify before chasing.',
                    candidates: discover.hype,
                  ),
                  _Section(
                    title: 'Dip-buy candidates · bouncy in recent range',
                    icon: Icons.swap_vert,
                    color: const Color(0xFF1B873F),
                    subtitle:
                        'Currently near the low of a 60-day range and bouncing repeatedly. Suggests a swing-trade entry — never a guarantee.',
                    candidates: discover.dipBuy,
                  ),
                  if (discover.hype.isEmpty && discover.dipBuy.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(
                        child: Text(
                          'No candidates right now. Markets may be quiet — try again later.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.icon,
    required this.color,
    required this.subtitle,
    required this.candidates,
  });

  final String title;
  final IconData icon;
  final Color color;
  final String subtitle;
  final List<DiscoverCandidate> candidates;

  @override
  Widget build(BuildContext context) {
    if (candidates.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              children: [
                Icon(icon, color: color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(subtitle,
                style: Theme.of(context).textTheme.bodySmall),
          ),
          for (final c in candidates)
            _CandidateTile(candidate: c, accent: color),
        ],
      ),
    );
  }
}

class _CandidateTile extends StatelessWidget {
  const _CandidateTile({required this.candidate, required this.accent});
  final DiscoverCandidate candidate;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final fmt = NumberFormat.simpleCurrency();
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: accent.withOpacity(0.12),
          child: Icon(
            candidate.assetType == AssetType.crypto
                ? Icons.currency_bitcoin
                : Icons.business,
            color: accent,
            size: 20,
          ),
        ),
        title: Row(
          children: [
            Text(candidate.symbol,
                style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(width: 6),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: candidate.assetType == AssetType.crypto
                    ? const Color(0xFFEB8B1F).withOpacity(0.15)
                    : Colors.blueGrey.withOpacity(0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                candidate.assetType == AssetType.crypto ? 'CRYPTO' : 'STOCK',
                style: TextStyle(
                  color: candidate.assetType == AssetType.crypto
                      ? const Color(0xFFEB8B1F)
                      : Colors.blueGrey.shade700,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ],
        ),
        subtitle: Text(_subtitleFor(candidate, fmt)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Add to watchlist',
              icon: const Icon(Icons.add_circle_outline),
              onPressed: () async {
                await app.addItem(WatchlistItem(
                    symbol: candidate.symbol, type: candidate.assetType));
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                      content:
                          Text('${candidate.symbol} added to watchlist')),
                );
              },
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      SignalDetailScreen(symbol: candidate.symbol),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _subtitleFor(DiscoverCandidate c, NumberFormat fmt) {
    final parts = <String>[];
    if (c.changePercent != null) {
      final sign = c.changePercent! >= 0 ? '+' : '';
      parts.add('$sign${c.changePercent!.toStringAsFixed(2)}% today');
    }
    if (c.rangePositionPct != null) {
      parts.add('${c.rangePositionPct}% of 60-day range');
    }
    if (c.oscillationFlips != null && c.oscillationFlips! > 0) {
      parts.add('${c.oscillationFlips} bounces');
    }
    if (c.rangeLow != null && c.rangeHigh != null) {
      parts.add(
          '${fmt.format(c.rangeLow)} – ${fmt.format(c.rangeHigh)}');
    }
    return parts.isEmpty ? c.name ?? '' : parts.join(' · ');
  }
}
