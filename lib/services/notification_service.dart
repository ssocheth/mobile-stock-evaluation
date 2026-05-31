import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../models/position.dart';
import '../models/stock_signal.dart';

/// Wraps flutter_local_notifications so platform plumbing lives in one place.
/// Works the same on Android today and on iOS once the iOS project is added.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const ios = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    await _plugin.initialize(
      const InitializationSettings(android: android, iOS: ios),
    );

    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();

    _initialized = true;
  }

  /// Push a signal notification. When `owned` is true and `positionAdvice`
  /// is present, the body is tailored to the user's actual P/L.
  Future<void> notifySignal(
    StockSignal s, {
    bool owned = false,
    Position? position,
  }) async {
    await init();
    final title = _buildTitle(s, owned: owned);
    final body = _buildBody(s, owned: owned, position: position);

    final channelId = owned ? 'portfolio_alerts' : 'stock_signals';
    final channelName = owned ? 'Portfolio alerts' : 'Stock signals';
    final androidDetails = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: 'Buy/sell alerts from Stock Agent',
      importance: Importance.high,
      priority: Priority.high,
    );
    const iosDetails = DarwinNotificationDetails();

    await _plugin.show(
      s.symbol.hashCode & 0x7FFFFFFF,
      title,
      body,
      NotificationDetails(android: androidDetails, iOS: iosDetails),
    );
  }

  String _buildTitle(StockSignal s, {required bool owned}) {
    final adv = s.positionAdvice;
    final px = s.quote?.price;
    if (owned && adv != null) {
      // Profit-take trigger.
      if (px != null &&
          adv.lockInGainAt != null &&
          px >= adv.lockInGainAt!) {
        return '🎯 ${s.symbol} hit target — lock in gain';
      }
      if (px != null && adv.cutLossAt != null && px <= adv.cutLossAt!) {
        return '🛑 ${s.symbol} hit stop — cut losses';
      }
      switch (adv.action) {
        case PositionAction.sellAll:
          return '📉 ${s.symbol} — SELL ALL';
        case PositionAction.trim:
          return '✂️ ${s.symbol} — Trim position';
        case PositionAction.buyMore:
          return '➕ ${s.symbol} — Add to position';
        case PositionAction.hold:
          return '⏸ ${s.symbol} — Hold';
        case PositionAction.wait:
        case PositionAction.unknown:
          return '${s.symbol} — ${s.signal.label}';
      }
    }
    final emoji = switch (s.signal) {
      SignalLevel.strongBuy => '🚀',
      SignalLevel.buy => '📈',
      SignalLevel.sell => '📉',
      SignalLevel.strongSell => '⚠️',
      _ => '•',
    };
    return '$emoji ${s.symbol} — ${s.signal.label} (${(s.confidence * 100).round()}%)';
  }

  String _buildBody(StockSignal s,
      {required bool owned, Position? position}) {
    final body = StringBuffer();
    final px = s.quote?.price;
    if (px != null) body.write('\$${px.toStringAsFixed(2)}  ');
    if (owned && position != null && px != null) {
      final pnlPct = position.unrealizedPnlPct(px);
      final sign = pnlPct >= 0 ? '+' : '';
      body.write('P/L $sign${pnlPct.toStringAsFixed(2)}%  ');
    }
    final adv = s.positionAdvice;
    if (owned && adv != null) {
      if (adv.lockInGainAt != null) {
        body.write('Target \$${adv.lockInGainAt!.toStringAsFixed(2)}  ');
      }
      if (adv.cutLossAt != null) {
        body.write('Stop \$${adv.cutLossAt!.toStringAsFixed(2)}  ');
      }
      if (adv.reason.isNotEmpty) {
        body.write('— ${adv.reason}');
      }
    } else {
      if (s.entryPrice != null) {
        body.write('Entry \$${s.entryPrice!.toStringAsFixed(2)}  ');
      }
      if (s.exitPrice != null) {
        body.write('Target \$${s.exitPrice!.toStringAsFixed(2)}');
      }
    }
    return body.toString().trim();
  }
}
