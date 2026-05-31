import 'package:shared_preferences/shared_preferences.dart';

import '../models/claude_model.dart';
import '../models/trade_mode.dart';

/// Persisted user settings: backend URL, optional shared token, notify threshold.
class SettingsService {
  static const _kBackend = 'backend_url';
  static const _kToken = 'app_token';
  static const _kNotifyMin = 'notify_min_confidence';
  static const _kRefreshHours = 'refresh_hours';

  // Sensible defaults. Android emulator routes the host's localhost via 10.0.2.2.
  static const String defaultBackend = 'http://10.0.2.2:8787';

  Future<String> backendUrl() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_kBackend) ?? defaultBackend;
  }

  Future<void> setBackendUrl(String url) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kBackend, url);
  }

  Future<String> appToken() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_kToken) ?? '';
  }

  Future<void> setAppToken(String token) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kToken, token);
  }

  Future<double> notifyMinConfidence() async {
    final p = await SharedPreferences.getInstance();
    return p.getDouble(_kNotifyMin) ?? 0.65;
  }

  Future<void> setNotifyMinConfidence(double v) async {
    final p = await SharedPreferences.getInstance();
    await p.setDouble(_kNotifyMin, v);
  }

  Future<int> refreshHours() async {
    final p = await SharedPreferences.getInstance();
    return p.getInt(_kRefreshHours) ?? 1;
  }

  Future<void> setRefreshHours(int hours) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kRefreshHours, hours);
  }

  static const _kLastRunAt = 'last_analyze_at';
  static const _kSmartSchedule = 'use_smart_schedule';

  Future<DateTime?> lastRunAt() async {
    final p = await SharedPreferences.getInstance();
    final ms = p.getInt(_kLastRunAt);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> setLastRunAt(DateTime at) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kLastRunAt, at.millisecondsSinceEpoch);
  }

  /// Defaults true. When true, the background worker uses [SchedulePolicy].
  /// When false, it falls back to the simple "every N hours" refresh.
  Future<bool> useSmartSchedule() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kSmartSchedule) ?? true;
  }

  Future<void> setUseSmartSchedule(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kSmartSchedule, v);
  }

  static const _kClaudeModel = 'claude_model';

  /// User-selected Claude model. Default is Haiku 4.5 to keep costs low.
  Future<ClaudeModel> claudeModel() async {
    final p = await SharedPreferences.getInstance();
    return ClaudeModel.fromString(p.getString(_kClaudeModel));
  }

  Future<void> setClaudeModel(ClaudeModel m) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kClaudeModel, m.name);
  }

  static const _kDefaultTradeMode = 'default_trade_mode';

  Future<TradeMode> defaultTradeMode() async {
    final p = await SharedPreferences.getInstance();
    return TradeMode.fromString(p.getString(_kDefaultTradeMode));
  }

  Future<void> setDefaultTradeMode(TradeMode m) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kDefaultTradeMode, m.name);
  }
}
