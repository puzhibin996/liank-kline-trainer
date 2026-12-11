import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/models.dart';

class LiveDailyBar {
  const LiveDailyBar({
    required this.date,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    required this.volume,
  });

  final DateTime date;
  final double open;
  final double high;
  final double low;
  final double close;
  final double volume;
}

class LiveDailyQuote {
  const LiveDailyQuote({required this.instrument, required this.bars});

  final Instrument instrument;
  final List<LiveDailyBar> bars;

  LiveDailyBar get latest => bars.last;

  double? get changePct {
    if (bars.length < 2 || bars[bars.length - 2].close == 0) return null;
    return latest.close / bars[bars.length - 2].close - 1;
  }
}

class FlashNewsItem {
  const FlashNewsItem({
    required this.id,
    required this.time,
    required this.title,
    required this.content,
    required this.source,
    required this.important,
    required this.url,
  });

  final String id;
  final DateTime time;
  final String title;
  final String content;
  final String source;
  final bool important;
  final String url;
}

/// 无需密钥的公开行情与快讯源，接口均允许浏览器跨域读取。
class LiveMarketService {
  static const _klineBase = 'https://web.ifzq.gtimg.cn/appstock/app/fqkline/get';
  static const _flashUrl = 'https://www.jin10.com/flash_newest.js';

  static Future<LiveDailyQuote> fetchDaily(Instrument instrument) async {
    final symbol = _symbolOf(instrument.code);
    final uri = Uri.parse('$_klineBase?param=$symbol,day,,,6,qfq');
    final response = await http.get(uri).timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw Exception('行情接口返回 ${response.statusCode}');
    }
    return parseDaily(instrument, response.body);
  }

  /// 优先走同源聚合代理（金十 + 东财 + 新浪），失败时回退到金十直连。
  static Future<List<FlashNewsItem>> fetchFlash({int limit = 60}) async {
    if (Uri.base.scheme == 'http' || Uri.base.scheme == 'https') {
      try {
        return await _fetchProxy(limit);
      } catch (_) {
        // 忽略代理异常，继续走直连兜底
      }
    }
    final response = await http
        .get(Uri.parse(_flashUrl))
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw Exception('快讯接口返回 ${response.statusCode}');
    }
    return parseFlash(response.body);
  }

  static Future<List<FlashNewsItem>> _fetchProxy(int limit) async {
    final uri = Uri.base.resolve('/api/flash?limit=$limit');
    final response = await http.get(uri).timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw Exception('聚合接口返回 ${response.statusCode}');
    }
    return parseFlashPayload(response.body);
  }

  /// 解析聚合代理返回的规范化结构
  static List<FlashNewsItem> parseFlashPayload(String body) {
    final root = jsonDecode(body) as Map<String, dynamic>;
    final rows = root['items'] as List<dynamic>?;
    if (rows == null) throw const FormatException('聚合数据格式异常');
    return rows.map((row) {
      final item = row as Map<String, dynamic>;
      return FlashNewsItem(
        id: item['id']?.toString() ?? '',
        time: DateTime.tryParse(item['time']?.toString() ?? '')?.toLocal() ??
            DateTime.now(),
        title: item['title']?.toString() ?? '',
        content: item['content']?.toString() ?? '',
        source: item['source']?.toString() ?? '',
        important: item['important'] == true || item['important'] == 1,
        url: item['url']?.toString() ?? '',
      );
    }).toList();
  }

  static LiveDailyQuote parseDaily(Instrument instrument, String body) {
    final root = jsonDecode(body) as Map<String, dynamic>;
    if (root['code'] != 0) throw const FormatException('行情数据格式异常');
    final symbol = _symbolOf(instrument.code);
    final data = root['data']?[symbol] as Map<String, dynamic>?;
    final rows = (data?['qfqday'] ?? data?['day']) as List<dynamic>?;
    if (rows == null || rows.isEmpty) throw const FormatException('暂无日K数据');

    final bars = rows.map((row) {
      final values = row as List<dynamic>;
      return LiveDailyBar(
        date: DateTime.parse(values[0] as String),
        open: double.parse(values[1].toString()),
        close: double.parse(values[2].toString()),
        high: double.parse(values[3].toString()),
        low: double.parse(values[4].toString()),
        volume: double.parse(values[5].toString()),
      );
    }).toList();
    return LiveDailyQuote(instrument: instrument, bars: bars);
  }

  static List<FlashNewsItem> parseFlash(String body) {
    final start = body.indexOf('[');
    final end = body.lastIndexOf(']');
    if (start < 0 || end <= start) throw const FormatException('快讯数据格式异常');
    final rows = jsonDecode(body.substring(start, end + 1)) as List<dynamic>;
    return rows.map((row) {
      final item = row as Map<String, dynamic>;
      final data = item['data'] as Map<String, dynamic>? ?? const {};
      final rawContent = _cleanHtml(data['content']?.toString() ?? '');
      var title = _cleanHtml(data['title']?.toString() ?? '');
      if (title.isEmpty) {
        final match = RegExp(r'^【(.+?)】').firstMatch(rawContent);
        title = match?.group(1) ?? '';
      }
      return FlashNewsItem(
        id: item['id'].toString(),
        time: DateTime.tryParse(item['time']?.toString() ?? '') ?? DateTime.now(),
        title: title,
        content: rawContent,
        source: data['source']?.toString() ?? '',
        important: item['important'] == 1,
        url: data['source_link']?.toString() ?? '',
      );
    }).toList();
  }

  static String _symbolOf(String code) => code.startsWith('6') ? 'sh$code' : 'sz$code';

  static String _cleanHtml(String value) => value
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .trim();
}
