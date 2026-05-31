import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/asset_type.dart';
import '../models/stock_signal.dart';
import '../state/app_state.dart';
import 'settings_screen.dart';
import 'signal_detail_screen.dart';
import 'widgets/signal_card.dart';

enum _Filter { all, stocks, crypto, safe, hype }

class WatchlistScreen extends StatefulWidget {
  const WatchlistScreen({super.key});

  @override
  State<WatchlistScreen> createState() => _WatchlistScreenState();
}

class _WatchlistScreenState extends State<WatchlistScreen> {
  _Filter _filter = _Filter.all;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AppState>().load();
    });
  }

  Future<void> _addItemDialog() async {
    final controller = TextEditingController();
    AssetType type = AssetType.stock;
    final result = await showDialog<WatchlistItem>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Add to watchlist'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<AssetType>(
                segments: const [
                  ButtonSegment(value: AssetType.stock, label: Text('Stock')),
                  ButtonSegment(value: AssetType.crypto, label: Text('Crypto')),
                ],
                selected: {type},
                onSelectionChanged: (s) => setLocal(() => type = s.first),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  hintText:
                      type == AssetType.crypto ? 'e.g. BTC' : 'e.g. AAPL',
                ),
                onSubmitted: (v) {
                  if (v.trim().isEmpty) return;
                  Navigator.pop(
                    ctx,
                    WatchlistItem(symbol: v.trim().toUpperCase(), type: type),
                  );
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (controller.text.trim().isEmpty) return;
                Navigator.pop(
                  ctx,
                  WatchlistItem(
                      symbol: controller.text.trim().toUpperCase(),
                      type: type),
                );
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
    if (result == null) return;
    if (!mounted) return;
    await context.read<AppState>().addItem(result);
  }

  bool _matchesFilter(WatchlistItem item, StockSignal? signal) {
    switch (_filter) {
      case _Filter.all:
        return true;
      case _Filter.stocks:
        return item.type == AssetType.stock;
      case _Filter.crypto:
        return item.type == AssetType.crypto;
      case _Filter.safe:
        return signal?.riskTier == RiskTier.safeLongTerm;
      case _Filter.hype:
        return signal?.riskTier == RiskTier.hypeHighRisk;
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final fmt = DateFormat.jm();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Stock Agent'),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => app.refresh(),
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        app.lastRefresh == null
                            ? 'Pull down to refresh'
                            : 'Last update: ${fmt.format(app.lastRefresh!)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    if (app.loading)
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Row(
                  children: [
                    for (final f in _Filter.values) ...[
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: FilterChip(
                          label: Text(_filterLabel(f)),
                          selected: _filter == f,
                          onSelected: (_) => setState(() => _filter = f),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (app.error != null)
              SliverToBoxAdapter(
                child: Container(
                  margin: const EdgeInsets.all(12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(app.error!,
                      style: TextStyle(color: Colors.red.shade800)),
                ),
              ),
            if (app.items.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.show_chart,
                          size: 64,
                          color: Theme.of(context).colorScheme.primary),
                      const SizedBox(height: 16),
                      Text('Add your first asset',
                          style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 8),
                      const Text(
                        'Track stocks or crypto. Stock Agent refreshes hourly and notifies you when Claude sees a strong signal.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              )
            else
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (ctx, i) {
                    final visible = _visibleItems(app);
                    if (i >= visible.length) return null;
                    final item = visible[i];
                    final signal = app.signalFor(item.symbol);
                    if (signal == null) {
                      return Card(
                        child: ListTile(
                          title: Row(
                            children: [
                              Text(item.symbol),
                              const SizedBox(width: 6),
                              if (item.type == AssetType.crypto)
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
                            ],
                          ),
                          subtitle: const Text('No data yet — refresh'),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => app.removeItem(item),
                          ),
                        ),
                      );
                    }
                    return Dismissible(
                      key: ValueKey('sig-${item.symbol}-${item.type.name}'),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        color: Colors.red,
                        child: const Icon(Icons.delete, color: Colors.white),
                      ),
                      onDismissed: (_) => app.removeItem(item),
                      child: SignalCard(
                        signal: signal,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                SignalDetailScreen(symbol: item.symbol),
                          ),
                        ),
                      ),
                    );
                  },
                  childCount: _visibleItems(app).length,
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 100)),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addItemDialog,
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
    );
  }

  List<WatchlistItem> _visibleItems(AppState app) => app.items
      .where((i) => _matchesFilter(i, app.signalFor(i.symbol)))
      .toList();

  String _filterLabel(_Filter f) {
    switch (f) {
      case _Filter.all:
        return 'All';
      case _Filter.stocks:
        return 'Stocks';
      case _Filter.crypto:
        return 'Crypto';
      case _Filter.safe:
        return 'Safe · long-term';
      case _Filter.hype:
        return 'High-risk · hype';
    }
  }
}
