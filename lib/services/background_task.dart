import 'package:workmanager/workmanager.dart';

import '../models/position.dart';
import '../models/stock_signal.dart';
import 'api_client.dart';
import 'notification_service.dart';
import 'portfolio_service.dart';
import 'schedule_policy.dart';
import 'settings_service.dart';
import 'watchlist_service.dart';

/// Unique name of the recurring WorkManager task.
const String kSmartTickerTask = 'smart_ticker_15m';

/// Top-level callback for WorkManager. Must be top-level so the Flutter
/// engine can reflectively find it when launched from a background isolate.
@pragma('vm:entry-point')
void backgroundCallbackDispatcher() {
  Workmanager().executeTask((taskName, _) async {
    try {
      final settings = SettingsService();
      final watchlist = WatchlistService();
      final portfolio = PortfolioService();
      final api = ApiClient(settings);

      // 1. Check if the schedule policy says we should actually run.
      final useSmart = await settings.useSmartSchedule();
      final lastRun = await settings.lastRunAt();
      final now = DateTime.now();

      bool shouldRun;
      if (useSmart) {
        shouldRun = SchedulePolicy.shouldRunNow(now, lastRun);
      } else {
        // Legacy "every N hours" fallback.
        final hours = await settings.refreshHours();
        final required = Duration(hours: hours < 1 ? 1 : hours);
        shouldRun = lastRun == null || now.difference(lastRun) >= required;
      }
      if (!shouldRun) return true; // skip silently

      // 2. Run the actual /analyze call.
      final items = await watchlist.getItems();
      final positions = await portfolio.getOpenPositions();
      if (items.isEmpty && positions.isEmpty) {
        await settings.setLastRunAt(now);
        return true;
      }

      final signals = await api.analyze(items: items, positions: positions);
      await watchlist.saveSignals(signals);
      await settings.setLastRunAt(now);

      // 3. Push notifications for actionable signals.
      final minConf = await settings.notifyMinConfidence();
      final ownedSymbols = positions.map((p) => p.symbol).toSet();
      Position? findPosition(String sym) {
        for (final p in positions) {
          if (p.symbol == sym) return p;
        }
        return null;
      }

      for (final s in signals) {
        if (s.error != null) continue;
        final owned = ownedSymbols.contains(s.symbol);
        if (!_shouldNotify(s, owned: owned, minConf: minConf)) continue;
        await NotificationService.instance.notifySignal(
          s,
          owned: owned,
          position: owned ? findPosition(s.symbol) : null,
        );
      }
      return true;
    } catch (_) {
      return false;
    }
  });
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

class BackgroundTaskManager {
  Future<void> initialize() async {
    await Workmanager().initialize(
      backgroundCallbackDispatcher,
      isInDebugMode: false,
    );
  }

  /// Register the 15-minute ticker. The callback decides whether to actually
  /// call /analyze based on [SchedulePolicy].
  Future<void> scheduleSmartTicker() async {
    await Workmanager().cancelByUniqueName(kSmartTickerTask);
    await Workmanager().registerPeriodicTask(
      kSmartTickerTask,
      kSmartTickerTask,
      // WorkManager's minimum on Android is 15 minutes. The OS may delay this
      // by up to ~5 min in Doze mode; the policy is tolerant of that.
      frequency: const Duration(minutes: 15),
      initialDelay: const Duration(minutes: 1),
      constraints: Constraints(networkType: NetworkType.connected),
      backoffPolicy: BackoffPolicy.linear,
      backoffPolicyDelay: const Duration(minutes: 5),
    );
  }

  /// Legacy entry point preserved for callers that don't know about the
  /// smart scheduler yet. Just delegates to [scheduleSmartTicker].
  Future<void> scheduleHourly({int frequencyHours = 1}) =>
      scheduleSmartTicker();

  Future<void> cancel() async {
    await Workmanager().cancelByUniqueName(kSmartTickerTask);
  }
}
