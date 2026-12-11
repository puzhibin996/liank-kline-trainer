import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/models.dart';

class LocalDataset {
  LocalDataset({
    required this.candles,
    required this.minutes,
    required this.source,
  });

  final List<Candle> candles;
  final int minutes;
  final String source;
}

/// 本地多年真实行情（BaoStock + AKShare，随 App 打包）
class LocalMarketData {
  static final Map<String, LocalDataset?> _cache = {};
  static List<String>? _codes;

  /// 已打包的标的代码（来自 manifest）
  static Future<List<String>> codes() async {
    if (_codes != null) return _codes!;
    try {
      final raw = await rootBundle.loadString('assets/market/manifest.json');
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final stocks = map['stocks'] as List;
      _codes = stocks
          .whereType<Map>()
          .map((e) => e['code'] as String)
          .where((e) => e.isNotEmpty)
          .toList();
    } catch (_) {
      _codes = const [];
    }
    return _codes!;
  }

  /// 日线：preferred 为 baostock / akshare，失败时自动切换另一源
  static Future<LocalDataset?> loadDaily(String code, String preferred) async {
    final order = preferred == 'akshare' ? const ['ak', 'bs'] : const ['bs', 'ak'];
    for (final kind in order) {
      final dataset = await _load(
        kind == 'ak' ? 'daily_ak' : 'daily',
        code,
        minutes: 0,
      );
      if (dataset != null) return dataset;
    }
    return null;
  }

  /// 5 分钟历史（BaoStock 多年）
  static Future<LocalDataset?> loadIntraday(String code) =>
      _load('min5', code, minutes: 5);

  static Future<LocalDataset?> _load(
    String prefix,
    String code, {
    required int minutes,
  }) async {
    final key = '$prefix:$code';
    if (_cache.containsKey(key)) return _cache[key];
    try {
      final raw = await rootBundle.loadString('assets/market/${prefix}_$code.json');
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final bars = map['bars'] as List;
      final candles = <Candle>[];
      for (final item in bars) {
        if (item is! List || item.length < 6) continue;
        candles.add(Candle(
          time: DateTime.parse(item[0] as String),
          open: (item[1] as num).toDouble(),
          high: (item[2] as num).toDouble(),
          low: (item[3] as num).toDouble(),
          close: (item[4] as num).toDouble(),
          volume: (item[5] as num).toDouble(),
        ));
      }
      if (candles.isEmpty) {
        _cache[key] = null;
        return null;
      }
      final dataset = LocalDataset(
        candles: candles,
        minutes: minutes,
        source: map['source'] as String? ?? '本地真实数据',
      );
      _cache[key] = dataset;
      return dataset;
    } catch (_) {
      _cache[key] = null;
      return null;
    }
  }
}
