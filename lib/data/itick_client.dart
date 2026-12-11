import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/models.dart';

class ItickException implements Exception {
  ItickException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// iTick REST 行情客户端（CORS 已开放，可直接在 Web 调用）
class ItickClient {
  ItickClient(this.token);

  final String token;
  static const _base = 'https://api.itick.org';
  static const _cnOffset = Duration(hours: 8);

  static String regionForCode(String code) {
    if (code.startsWith('6') || code.startsWith('9') || code.startsWith('68')) return 'SH';
    return 'SZ';
  }

  Future<List<Candle>> kline({
    required String region,
    required String code,
    required int kType,
    required int limit,
    int? et,
  }) async {
    final uri = Uri.parse('$_base/stock/kline').replace(queryParameters: {
      'region': region,
      'code': code,
      'kType': '$kType',
      'limit': '$limit',
      if (et != null) 'et': '$et',
    });
    http.Response res;
    try {
      res = await http
          .get(uri, headers: {'accept': 'application/json', 'token': token})
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      throw ItickException('网络请求失败：$e');
    }
    if (res.statusCode != 200) {
      throw ItickException('iTick HTTP ${res.statusCode}：${res.body}');
    }
    final decoded = jsonDecode(res.body);
    if (decoded is! Map) throw ItickException('iTick 返回格式异常');
    final codeValue = decoded['code'];
    if (codeValue != 0 && codeValue != 200) {
      throw ItickException(decoded['msg']?.toString() ?? 'iTick 返回错误 $codeValue');
    }
    final data = decoded['data'];
    if (data is! List) return const [];

    final out = <Candle>[];
    for (final row in data) {
      if (row is! Map) continue;
      final t = (row['t'] as num?)?.toInt();
      final o = (row['o'] as num?)?.toDouble();
      final h = (row['h'] as num?)?.toDouble();
      final l = (row['l'] as num?)?.toDouble();
      final c = (row['c'] as num?)?.toDouble();
      final v = (row['v'] as num?)?.toDouble() ?? 0;
      if (t == null || o == null || h == null || l == null || c == null) continue;
      if (o <= 0 || c <= 0) continue;
      out.add(Candle(
        // 统一转换为北京时间，便于按交易日分组
        time: DateTime.fromMillisecondsSinceEpoch(t, isUtc: true).add(_cnOffset),
        open: o,
        high: h,
        low: l,
        close: c,
        volume: v,
      ));
    }
    out.sort((a, b) => a.time.compareTo(b.time));
    return out;
  }

  static int utcMillis(Candle c) =>
      c.time.subtract(_cnOffset).millisecondsSinceEpoch;
}
