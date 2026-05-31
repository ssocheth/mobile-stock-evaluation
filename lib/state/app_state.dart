import 'package:flutter/foundation.dart';

import '../models/asset_type.dart';
import '../models/closed_trade.dart';
import '../models/position.dart';
import '../models/stock_signal.dart';
import '../models/trade_mode.dart';
import '../services/api_client.dart';
import '../services/csv_importer.dart';
import '../services/notification_service.dart';
import '../services/portfolio_service.dart';
import '../services/portfolio_stats.dart';
import '../services/settings_service.dart';
import '../services/watchlist_service.dart';
import '../models/transaction_source.dart';

class AppState extends ChangeNotifier {
  AppState({
    SettingsService? settings,
    WatchlistService? watchlist,
    PortfolioService? portfolio,
    ApiClient? api,
  })  : _settings = settings ?? SettingsService(),
        _watchlist = watchlist ?? WatchlistService(),
        _portfolio = portfolio ?? PortfolioService(),
        _api = api ?? ApiClient(settings ?? SettingsService());

  final SettingsService _settings;
  final WatchlistService _watchlist;
  final PortfolioService _portfolio;
  final ApiClient _api;

  List<WatchlistItem> _items = const [];
  List<Position> _positions = const [];
  List<Transaction> _transactions = const [];
  List<ClosedTrade> _closedTrades = const [];
  PortfolioStats _stats = PortfolioStats.empty();
  List<StockSignal> _signals = const [];
  DiscoverResponse? _discover;
  bool _loading = false;
  bool _loadingDiscover = false;
  String? _error;
  DateTime? _lastRefresh;

  List<WatchlistItem> get items => _items;
  List<Position> get positions => _positions;
  List<Transaction> get transactions => _transactions;
  List<ClosedTrade> get closedTrades => _closedTrades;
  PortfolioStats get stats => _stats;
  List<StockSignal> get signals => _signals;
  DiscoverResponse? get discover => _discover;
  bool get loading => _loading;
  bool get loadingDiscover => _loadingDiscover;
  String? get error => _error;
  DateTime? get lastRefresh => _lastRefresh;

  SettingsService get settings => _settings;
  PortfolioService get portfolio => _portfolio;

  double get totalUnrealizedPnl {
    double sum = 0;
    for (final p in _positions) {
      final s = signalFor(p.symbol);
      final px = s?.quote?.price ?? p.avgBuyPrice;
      sum += p.unrealizedPnl(px);
    }
    return sum;
  }

  double get totalCostBasis =>
      _positions.fold(0.0, (sum, p) => sum + p.costBasis);

  double get totalMarketValue {
    double sum = 0;
    for (final p in _positions) {
      final s = signalFor(p.symbol);
      final px = s?.quote?.price ?? p.avgBuyPrice;
      sum += px * p.shares;
    }
    return sum;
  }

  Future<void> load() async {
    _items = await _watchlist.getItems();
    _positions = await _portfolio.getOpenPositions();
    _transactions = await _portfolio.getTransactions();
    _closedTrades = await _portfolio.getClosedTrades();
    _stats = PortfolioStats.from(_closedTrades);
    _signals = await _watchlist.loadSignals();
    if (_signals.isNotEmpty) {
      _lastRefresh = _signals.first.generatedAt;
    }
    notifyListeners();
  }

  Future<void> _reloadPortfolio() async {
    _positions = await _portfolio.getOpenPositions();
    _transactions = await _portfolio.getTransactions();
    _closedTrades = await _portfolio.getClosedTrades();
    _stats = PortfolioStats.from(_closedTrades);
  }

  Future<void> refresh() async {
    if (_loading) return;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _items = await _watchlist.getItems();
      _positions = await _portfolio.getOpenPositions();
      _closedTrades = await _portfolio.getClosedTrades();
      _stats = PortfolioStats.from(_closedTrades);

      // Only send the last 20 trades total so prompts stay compact. Backend
      // further trims to 5 per symbol.
      final recentTrades = _closedTrades.length > 20
          ? _closedTrades.sublist(0, 20)
          : _closedTrades;

      final signals = await _api.analyze(
        items: _items,
        positions: _positions,
        recentTradesPerSymbol: recentTrades,
        overallStats: _stats.totalTrades > 0 ? _stats.toApiPayload() : null,
      );
      _signals = signals;
      _lastRefresh = DateTime.now();
      await _watchlist.saveSignals(signals);
      await _settings.setLastRunAt(_lastRefresh!);

      final minConf = await _settings.notifyMinConfidence();
      final ownedSymbols = _positions.map((p) => p.symbol).toSet();
      for (final s in signals) {
        if (s.error != null) continue;
        final owned = ownedSymbols.contains(s.symbol);
        if (!_shouldNotify(s, owned: owned, minConf: minConf)) continue;
        await NotificationService.instance.notifySignal(
          s,
          owned: owned,
          position: owned
              ? _positions.firstWhere((p) => p.symbol == s.symbol,
                  orElse: () => _positions.first)
              : null,
        );
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> refreshDiscover() async {
    if (_loadingDiscover) return;
    _loadingDiscover = true;
    notifyListeners();
    try {
      _discover = await _api.discover();
    } catch (e) {
      _error = e.toString();
    } finally {
      _loadingDiscover = false;
      notifyListeners();
    }
  }

  bool _shouldNotify(StockSignal s,
      {required bool owned, required double minConf}) {
    final adv = s.positionAdvice;
    if (owned && adv != null) {
      if (adv.action.isSellSide) return true;
      final px = s.quote?.price;
      if (px != null && adv.lockInGainAt != null && px >= adv.lockInGainAt!) {
        return true;
      }
      if (px != null && adv.cutLossAt != null && px <= adv.cutLossAt!) {
        return true;
      }
      if (adv.action == PositionAction.buyMore && s.confidence >= minConf) {
        return true;
      }
      return false;
    }
    if (!s.signal.isActionable) return false;
    return s.confidence >= minConf;
  }

  Future<void> addItem(WatchlistItem item) async {
    await _watchlist.addItem(item);
    _items = await _watchlist.getItems();
    notifyListeners();
  }

  Future<void> removeItem(WatchlistItem item) async {
    await _watchlist.removeItem(symbol: item.symbol, type: item.type);
    _items = await _watchlist.getItems();
    _signals = _signals
        .where((s) => !(s.symbol == item.symbol && s.assetType == item.type))
        .toList();
    notifyListeners();
  }

  Future<void> logBuy({
    required String symbol,
    required AssetType assetType,
    required TradeMode mode,
    required double shares,
    required double price,
    DateTime? at,
    String? note,
  }) async {
    await _portfolio.recordBuy(
      symbol: symbol,
      assetType: assetType,
      mode: mode,
      shares: shares,
      price: price,
      at: at,
      note: note,
    );
    await _watchlist.addItem(WatchlistItem(symbol: symbol, type: assetType));
    _items = await _watchlist.getItems();
    await _reloadPortfolio();
    notifyListeners();
  }

  Future<void> logSell({
    required String symbol,
    required double shares,
    required double price,
    DateTime? at,
    String? note,
  }) async {
    await _portfolio.recordSell(
      symbol: symbol,
      shares: shares,
      price: price,
      at: at,
      note: note,
    );
    await _reloadPortfolio();
    notifyListeners();
  }

  /// Import a parsed list of trades from a broker CSV.
  Future<BulkImportSummary> importTrades({
    required List<ParsedTrade> trades,
    required TradeMode mode,
    required TransactionSource source,
  }) async {
    final summary = await _portfolio.bulkImport(
      trades: trades,
      mode: mode,
      source: source,
    );
    // Make sure every imported symbol is in the watchlist so the next
    // analyze covers it.
    for (final t in trades) {
      await _watchlist.addItem(WatchlistItem(symbol: t.symbol, type: t.assetType));
    }
    _items = await _watchlist.getItems();
    await _reloadPortfolio();
    notifyListeners();
    return summary;
  }

  Future<void> forgetPosition(String symbol) async {
    await _portfolio.forget(symbol);
    await _reloadPortfolio();
    notifyListeners();
  }

  StockSignal? signalFor(String symbol) {
    final upper = symbol.toUpperCase();
    for (final s in _signals) {
      if (s.symbol == upper) return s;
    }
    return null;
  }

  Position? positionFor(String symbol) {
    final upper = symbol.toUpperCase();
    for (final p in _positions) {
      if (p.symbol == upper) return p;
    }
    return null;
  }
}
