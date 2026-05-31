import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/asset_type.dart';
import '../models/closed_trade.dart';
import '../models/position.dart';
import '../models/stock_signal.dart';
import 'settings_service.dart';

/// Thin HTTP client for the Stock Agent backend.
class ApiClient {
  ApiClient(this._settings);

  final SettingsService _settings;

  Future<List<StockSignal>> analyze({
    List<WatchlistItem> items = const [],
    List<Position> positions = const [],
    List<ClosedTrade> recentTradesPerSymbol = const [],
    Map<String, dynamic>? overallStats,
  }) async {
    if (items.isEmpty && positions.isEmpty) return const [];
    final baseUrl = await _settings.backendUrl();
    final appToken = await _settings.appToken();
    final model = await _settings.claudeModel();
    final uri = Uri.parse('$baseUrl/analyze');

    final resp = await http
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            if (appToken.isNotEmpty) 'X-App-Token': appToken,
          },
          body: jsonEncode({
            'items': items
                .map((i) => {'symbol': i.symbol, 'type': i.type.name})
                .toList(),
            'positions': positions.map((p) => p.toApiPayload()).toList(),
            'tradeHistory': recentTradesPerSymbol
                .map((t) => t.toApiPayload())
                .toList(),
            'tradingStats': overallStats,
            'model': model.apiId,
          }),
        )
        .timeout(const Duration(seconds: 90));

    if (resp.statusCode != 200) {
      throw ApiException('Backend ${resp.statusCode}: ${resp.body}');
    }
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    final results = (data['results'] as List?) ?? const [];
    return results
        .whereType<Map<String, dynamic>>()
        .map(StockSignal.fromJson)
        .toList(growable: false);
  }

  Future<DiscoverResponse> discover() async {
    final baseUrl = await _settings.backendUrl();
    final appToken = await _settings.appToken();
    final resp = await http.get(
      Uri.parse('$baseUrl/discover'),
      headers: {if (appToken.isNotEmpty) 'X-App-Token': appToken},
    ).timeout(const Duration(seconds: 30));
    if (resp.statusCode != 200) {
      throw ApiException('Backend ${resp.statusCode}: ${resp.body}');
    }
    return DiscoverResponse.fromJson(
        jsonDecode(resp.body) as Map<String, dynamic>);
  }

  Future<bool> ping() async {
    try {
      final baseUrl = await _settings.backendUrl();
      final resp = await http
          .get(Uri.parse('$baseUrl/health'))
          .timeout(const Duration(seconds: 5));
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    }
  }
}

class ApiException implements Exception {
  ApiException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Result of /discover. Two simple lists with enough info to display + add.
class DiscoverCandidate {
  final String symbol;
  final AssetType assetType;
  final String? name;
  final double? changePercent;
  final int? rangePositionPct;
  final int? oscillationFlips;
  final double? rangeHigh;
  final double? rangeLow;

  const DiscoverCandidate({
    required this.symbol,
    required this.assetType,
    this.name,
    this.changePercent,
    this.rangePositionPct,
    this.oscillationFlips,
    this.rangeHigh,
    this.rangeLow,
  });

  factory DiscoverCandidate.fromJson(Map<String, dynamic> j) =>
      DiscoverCandidate(
        symbol: (j['symbol']?.toString() ?? '').toUpperCase(),
        assetType: AssetType.fromString(j['assetType']?.toString()),
        name: j['name']?.toString(),
        changePercent: (j['changePercent'] as num?)?.toDouble(),
        rangePositionPct: (j['rangePositionPct'] as num?)?.toInt(),
        oscillationFlips: (j['oscillationFlips'] as num?)?.toInt(),
        rangeHigh: (j['rangeHigh'] as num?)?.toDouble(),
        rangeLow: (j['rangeLow'] as num?)?.toDouble(),
      );
}

class DiscoverResponse {
  final List<DiscoverCandidate> hype;
  final List<DiscoverCandidate> dipBuy;
  final DateTime generatedAt;

  const DiscoverResponse({
    required this.hype,
    required this.dipBuy,
    required this.generatedAt,
  });

  factory DiscoverResponse.fromJson(Map<String, dynamic> j) {
    List<DiscoverCandidate> parse(dynamic v) => (v as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(DiscoverCandidate.fromJson)
        .toList();
    return DiscoverResponse(
      hype: parse(j['hype']),
      dipBuy: parse(j['dipBuy']),
      generatedAt:
          DateTime.tryParse(j['generatedAt']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}
