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

double _marketDouble(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

double? _marketNullableDouble(dynamic value) {
  if (value == null || value == '') return null;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString());
}

DateTime? _marketDate(dynamic value) =>
    DateTime.tryParse(value?.toString() ?? '')?.toLocal();

/// 全市场个股快照，百分比字段直接存储百分点，例如 2.35 表示 2.35%。
class MarketStock {
  const MarketStock({
    required this.symbol,
    required this.code,
    required this.name,
    required this.price,
    required this.changePercent,
    required this.amount,
    required this.turnoverRate,
    required this.mainNet,
    required this.mainNetPercent,
    required this.inactive,
    this.change,
    this.previousClose,
    this.open,
    this.high,
    this.low,
    this.volume,
    this.marketCap,
    this.floatMarketCap,
    this.tickTime = '',
  });

  final String symbol;
  final String code;
  final String name;
  final double price;
  final double changePercent;
  final double amount;
  final double turnoverRate;
  final double? mainNet;
  final double? mainNetPercent;
  final bool inactive;
  final double? change;
  final double? previousClose;
  final double? open;
  final double? high;
  final double? low;
  final double? volume;
  final double? marketCap;
  final double? floatMarketCap;
  final String tickTime;

  factory MarketStock.fromJson(Map<String, dynamic> json) => MarketStock(
    symbol: json['symbol']?.toString() ?? '',
    code: json['code']?.toString() ?? '',
    name: json['name']?.toString() ?? '',
    price: _marketDouble(json['price']),
    changePercent: _marketDouble(json['changePercent']),
    amount: _marketDouble(json['amount']),
    turnoverRate: _marketDouble(json['turnoverRate']),
    mainNet: _marketNullableDouble(json['mainNet']),
    mainNetPercent: _marketNullableDouble(json['mainNetPercent']),
    inactive: json['inactive'] == true,
    change: _marketNullableDouble(json['change']),
    previousClose: _marketNullableDouble(json['previousClose']),
    open: _marketNullableDouble(json['open']),
    high: _marketNullableDouble(json['high']),
    low: _marketNullableDouble(json['low']),
    volume: _marketNullableDouble(json['volume']),
    marketCap: _marketNullableDouble(json['marketCap']),
    floatMarketCap: _marketNullableDouble(json['floatMarketCap']),
    tickTime: json['tickTime']?.toString() ?? '',
  );
}

/// 行业板块及其领涨股、板块资金净流入。
class MarketSector {
  const MarketSector({
    required this.code,
    required this.name,
    required this.count,
    required this.changePercent,
    required this.amount,
    required this.leaderSymbol,
    required this.leaderCode,
    required this.leaderPercent,
    required this.leaderPrice,
    required this.leaderName,
    required this.netInflow,
    required this.netInflowPercent,
  });

  final String code;
  final String name;
  final int count;
  final double changePercent;
  final double amount;
  final String leaderSymbol;
  final String leaderCode;
  final double leaderPercent;
  final double leaderPrice;
  final String leaderName;
  final double? netInflow;
  final double? netInflowPercent;

  factory MarketSector.fromJson(Map<String, dynamic> json) => MarketSector(
    code: json['code']?.toString() ?? '',
    name: json['name']?.toString() ?? '',
    count:
        (json['count'] as num?)?.toInt() ??
        int.tryParse(json['count']?.toString() ?? '') ??
        0,
    changePercent: _marketDouble(json['changePercent']),
    amount: _marketDouble(json['amount']),
    leaderSymbol: json['leaderSymbol']?.toString() ?? '',
    leaderCode: json['leaderCode']?.toString() ?? '',
    leaderPercent: _marketDouble(json['leaderPercent']),
    leaderPrice: _marketDouble(json['leaderPrice']),
    leaderName: json['leaderName']?.toString() ?? '',
    netInflow: _marketNullableDouble(json['netInflow']),
    netInflowPercent: _marketNullableDouble(json['netInflowPercent']),
  );
}

class MarketOverview {
  const MarketOverview({
    required this.asOf,
    required this.updatedAt,
    required this.source,
    required this.stocks,
    required this.sectors,
    required this.stale,
  });

  final DateTime? asOf;
  final DateTime? updatedAt;
  final String source;
  final List<MarketStock> stocks;
  final List<MarketSector> sectors;
  final bool stale;

  factory MarketOverview.fromJson(Map<String, dynamic> json) {
    final stockRows = json['stocks'] as List<dynamic>?;
    final sectorRows = json['sectors'] as List<dynamic>?;
    if (stockRows == null || sectorRows == null) {
      throw const FormatException('全市场行情数据格式异常');
    }
    return MarketOverview(
      asOf: _marketDate(json['asOf']),
      updatedAt: _marketDate(json['updatedAt']),
      source: json['source']?.toString() ?? '新浪财经 / 腾讯证券',
      stocks: stockRows
          .map((row) => MarketStock.fromJson(row as Map<String, dynamic>))
          .toList(),
      sectors: sectorRows
          .map((row) => MarketSector.fromJson(row as Map<String, dynamic>))
          .toList(),
      stale: json['stale'] == true,
    );
  }
}

class SectorStocks {
  const SectorStocks({
    required this.sector,
    required this.stocks,
    required this.asOf,
    required this.source,
  });

  final MarketSector sector;
  final List<MarketStock> stocks;
  final DateTime? asOf;
  final String source;

  int get total => stocks.length;

  factory SectorStocks.fromJson(Map<String, dynamic> json) {
    final rows = json['stocks'] as List<dynamic>?;
    final sector = json['sector'] as Map<String, dynamic>?;
    if (rows == null || sector == null) {
      throw const FormatException('板块成分股数据格式异常');
    }
    return SectorStocks(
      sector: MarketSector.fromJson(sector),
      stocks: rows
          .map((row) => MarketStock.fromJson(row as Map<String, dynamic>))
          .toList(),
      asOf: _marketDate(json['asOf']),
      source: json['source']?.toString() ?? '新浪财经',
    );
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
  static const _klineBase =
      'https://web.ifzq.gtimg.cn/appstock/app/fqkline/get';
  static const _flashUrl = 'https://www.jin10.com/flash_newest.js';

  /// 桌面端（file://）没有同源服务，复用已部署的线上聚合接口。
  static const String _remoteBase = 'https://37oldluswtsxugzbi2o.traesite.cn';

  static Uri _api(String path) {
    if (Uri.base.scheme == 'http' || Uri.base.scheme == 'https') {
      return Uri.base.resolve(path);
    }
    return Uri.parse('$_remoteBase$path');
  }

  static Future<LiveDailyQuote> fetchDaily(
    Instrument instrument, {
    int limit = 30,
  }) async {
    final symbol = _symbolOf(instrument.code);
    final uri = Uri.parse('$_klineBase?param=$symbol,day,,,$limit,qfq');
    final response = await http.get(uri).timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw Exception('行情接口返回 ${response.statusCode}');
    }
    return parseDaily(instrument, response.body);
  }

  /// 同源聚合接口返回全部沪深北 A 股、行业板块和资金流，不使用训练池样本代替。
  static Future<MarketOverview> fetchMarketOverview({
    bool force = false,
  }) async {
    final uri = _api('/api/market/overview${force ? '?force=1' : ''}');
    final response = await http.get(uri).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw Exception('全市场行情接口返回 ${response.statusCode}');
    }
    return parseMarketOverview(response.body);
  }

  static MarketOverview parseMarketOverview(String body) =>
      MarketOverview.fromJson(jsonDecode(body) as Map<String, dynamic>);

  static Future<SectorStocks> fetchSectorStocks(String sectorCode) async {
    final uri = _api('/api/market/sector')
        .replace(queryParameters: {'code': sectorCode});
    final response = await http.get(uri).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw Exception('板块成分股接口返回 ${response.statusCode}');
    }
    return parseSectorStocks(response.body);
  }

  static SectorStocks parseSectorStocks(String body) =>
      SectorStocks.fromJson(jsonDecode(body) as Map<String, dynamic>);

  /// 优先走同源聚合代理（金十 + 东财 + 新浪），失败时回退到金十直连。
  static Future<List<FlashNewsItem>> fetchFlash({int limit = 60}) async {
    try {
      return await _fetchProxy(limit);
    } catch (_) {
      // 忽略代理异常，继续走直连兜底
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
    final uri = _api('/api/flash?limit=$limit');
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
        time:
            DateTime.tryParse(item['time']?.toString() ?? '')?.toLocal() ??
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
        time:
            DateTime.tryParse(item['time']?.toString() ?? '') ?? DateTime.now(),
        title: title,
        content: rawContent,
        source: data['source']?.toString() ?? '',
        important: item['important'] == 1,
        url: data['source_link']?.toString() ?? '',
      );
    }).toList();
  }

  static String _symbolOf(String code) {
    if (code.startsWith('6')) return 'sh$code';
    if (code.startsWith(RegExp(r'[489]'))) return 'bj$code';
    return 'sz$code';
  }

  static String _cleanHtml(String value) => value
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .trim();
}
