import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import '../core/format.dart';
import '../data/mock_market.dart';
import '../data/repository.dart';
import '../data/strategies.dart';
import '../models/models.dart';
import 'live_market_service.dart';
import 'news_analysis_service.dart';

/// 北京时间工具：不依赖设备时区，统一按东八区墙钟判断尾盘窗口。
class BeijingClock {
  const BeijingClock._();

  static const Duration _offset = Duration(hours: 8);

  static DateTime now([DateTime? instant]) =>
      (instant ?? DateTime.now()).toUtc().add(_offset);

  static DateTime dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  static int minutesOfDay(DateTime value) => value.hour * 60 + value.minute;

  /// 快讯时间先归一为 UTC，再换算成北京墙钟，避免设备时区影响消息与K线对齐。
  static DateTime fromNews(DateTime time) => time.toUtc().add(_offset);
}

/// 盘后窗口状态：交易日 15:05–23:55 开放当日盘面训练。
class AfterCloseStatus {
  const AfterCloseStatus({
    required this.open,
    required this.label,
    required this.hint,
  });

  final bool open;
  final String label;
  final String hint;
}

class AfterCloseWindow {
  const AfterCloseWindow._();

  /// 收盘后 15:05 开放到当天 23:55，含 15:05:00，不含 23:55:00。
  static const int startMinute = 15 * 60 + 5;
  static const int endMinute = 23 * 60 + 55;

  static const String ruleText =
      '盘后当日训练在交易日 15:05–23:55 开放，使用当日真实 5 分钟行情回放，'
      '并按消息发布时间弹出当日利空/利好快讯，由你决定是否交易。'
      '当天可反复训练；周六日不开放，法定休市日若没有当日分时行情同样无法开始。';

  static bool isTradingDay(DateTime beijing) =>
      beijing.weekday >= DateTime.monday && beijing.weekday <= DateTime.friday;

  static bool isOpen({DateTime? instant}) {
    final bj = BeijingClock.now(instant);
    final minute = BeijingClock.minutesOfDay(bj);
    return isTradingDay(bj) && minute >= startMinute && minute < endMinute;
  }

  static Duration? remaining({DateTime? instant}) {
    if (!isOpen(instant: instant)) return null;
    final bj = BeijingClock.now(instant);
    final end = DateTime(bj.year, bj.month, bj.day, 23, 55);
    final current = DateTime(
      bj.year,
      bj.month,
      bj.day,
      bj.hour,
      bj.minute,
      bj.second,
    );
    return end.difference(current);
  }

  /// 下一次开放时间（北京墙钟），已开放时返回 null。
  static DateTime? nextOpen({DateTime? instant}) {
    final bj = BeijingClock.now(instant);
    if (isOpen(instant: instant)) return null;
    final minute = BeijingClock.minutesOfDay(bj);
    if (isTradingDay(bj) && minute < startMinute) {
      return DateTime(bj.year, bj.month, bj.day, 15, 5);
    }
    for (var i = 1; i <= 10; i++) {
      final candidate = DateTime(
        bj.year,
        bj.month,
        bj.day,
      ).add(Duration(days: i));
      if (isTradingDay(candidate)) {
        return DateTime(candidate.year, candidate.month, candidate.day, 15, 5);
      }
    }
    return null;
  }

  static String nextOpenLabel({DateTime? instant}) {
    final next = nextOpen(instant: instant);
    if (next == null) return '下个交易日';
    final bj = BeijingClock.now(instant);
    final sameDay =
        next.year == bj.year && next.month == bj.month && next.day == bj.day;
    if (sameDay) return '今日 15:05';
    return '${two(next.month)}-${two(next.day)} 15:05';
  }

  static AfterCloseStatus status({DateTime? instant}) {
    if (isOpen(instant: instant)) {
      final left = remaining(instant: instant);
      final minutes = left == null ? 0 : (left.inSeconds / 60).ceil();
      return AfterCloseStatus(open: true, label: '开放中', hint: '剩余 $minutes 分钟');
    }
    final bj = BeijingClock.now(instant);
    if (!isTradingDay(bj)) {
      return AfterCloseStatus(
        open: false,
        label: '今日休市',
        hint: '${nextOpenLabel(instant: instant)} 开放',
      );
    }
    if (BeijingClock.minutesOfDay(bj) < startMinute) {
      return AfterCloseStatus(open: false, label: '未到时间', hint: '今日 15:05 开放');
    }
    return AfterCloseStatus(
      open: false,
      label: '今日已结束',
      hint: '${nextOpenLabel(instant: instant)} 开放',
    );
  }
}

/// 当日真实 5 分钟行情。
class TodayIntradayData {
  const TodayIntradayData({
    required this.code,
    required this.name,
    required this.sector,
    required this.bars,
    required this.prevClose,
    required this.isToday,
    required this.source,
    this.date,
  });

  final String code;
  final String name;
  final String sector;
  final List<Candle> bars;
  final double prevClose;

  /// 返回的最新分时是否就是北京时间的今天，用于识别休市与行情未更新。
  final bool isToday;
  final String source;
  final DateTime? date;
}

/// 训练中按时间线弹出的当日消息。
class TodayNewsEvent {
  const TodayNewsEvent({
    required this.barIndex,
    required this.time,
    required this.analysis,
  });

  final int barIndex;
  final DateTime time;
  final NewsAnalysis analysis;
}

/// 一局盘后训练所需数据。
class TodayTrainingSession {
  const TodayTrainingSession({
    required this.session,
    required this.news,
    required this.dateLabel,
    required this.overview,
    required this.source,
  });

  final TrainingSession session;
  final List<TodayNewsEvent> news;
  final String dateLabel;
  final MarketOverview? overview;
  final String source;
}

/// 盘后当日盘面训练：真实当日分时 + 当日消息时间线。
class AfterCloseTrainingService {
  const AfterCloseTrainingService._();

  static const String _minuteBase =
      'https://web.ifzq.gtimg.cn/appstock/app/minute/query';

  /// 原生 App 没有同源服务，仍复用已部署的同源代理；不可达时再直连腾讯。
  static const String _remoteBase = 'https://37oldluswtsxugzbi2o.traesite.cn';

  static Uri _api(String path) {
    if (Uri.base.scheme == 'http' || Uri.base.scheme == 'https') {
      return Uri.base.resolve(path);
    }
    return Uri.parse('$_remoteBase$path');
  }

  /// 一局最多弹出 12 条消息，避免消息过密打断操作。
  static const int maxNews = 12;

  static String symbolOf(String code) {
    if (code.startsWith('6')) return 'sh$code';
    if (code.startsWith(RegExp(r'[489]'))) return 'bj$code';
    return 'sz$code';
  }

  static Future<TodayTrainingSession> prepare({
    String? code,
    MarketOverview? overview,
    List<FlashNewsItem>? news,
  }) async {
    var market = overview;
    if (market == null) {
      try {
        market = await LiveMarketService.fetchMarketOverview();
      } catch (_) {
        // 行情不可用时仍可用指定标的的当日分时训练，只是消息无法映射板块。
      }
    }

    final today = BeijingClock.dateOnly(BeijingClock.now());
    final candidates = _candidates(market, code);
    TodayIntradayData? loaded;
    Instrument? picked;
    Object? lastError;
    for (final candidate in candidates) {
      try {
        final fetched = await fetchIntraday(
          candidate.code,
          name: candidate.name,
          sector: _sectorNameFor(market, candidate),
          today: today,
        );
        if (!fetched.isToday || fetched.bars.length < 8) {
          lastError = Exception('今日无完整分时成交');
          continue;
        }
        loaded = fetched;
        picked = candidate;
        break;
      } catch (error) {
        lastError = error;
      }
    }
    if (loaded == null || picked == null) {
      final label = code == null
          ? '随机热门股'
          : '${_instrumentOf(market, code).name}（$code）';
      throw Exception('$label 当日分时不可用：${_reason(lastError)}');
    }
    final data = loaded;
    final target = picked;
    final sector = _sectorNameFor(market, target);

    var prevClose = data.prevClose;
    if (prevClose <= 0) {
      try {
        final daily = await LiveMarketService.fetchDaily(
          Instrument(
            code: target.code,
            name: target.name,
            sector: sector,
            basePrice: data.bars.first.open,
          ),
          limit: 5,
        );
        if (daily.bars.length >= 2) {
          prevClose = daily.bars[daily.bars.length - 2].close;
        }
      } catch (_) {
        // 前收仅用于涨跌与均价展示，失败时退回当日首根开盘价。
      }
    }
    if (prevClose <= 0) prevClose = data.bars.first.open;

    var feed = news ?? const <FlashNewsItem>[];
    if (news == null) {
      try {
        feed = await _fetchTodayFeed();
      } catch (_) {
        // 快讯失败不影响分时训练，只是没有消息弹窗。
      }
    }

    final events = buildNewsEvents(
      bars: data.bars,
      news: feed,
      overview: market,
    );
    final date = data.date ?? data.bars.first.time;
    final session = TrainingSession(
      instrument: Instrument(
        code: target.code,
        name: target.name,
        sector: sector,
        basePrice: data.bars.last.close,
      ),
      strategy: strategyById('random'),
      candles: data.bars,
      startIndex: 0,
      mode: TrainingMode.intraday,
      slicesPerDay: data.bars.length,
      intradayMinutes: 5,
      firstPrevClose: prevClose,
      real: true,
      source: '腾讯证券 · 当日5分钟',
    );
    return TodayTrainingSession(
      session: session,
      news: events,
      dateLabel: '${two(date.month)}-${two(date.day)} 当日盘面',
      overview: market,
      source: data.source,
    );
  }

  /// 优先取同源“当日消息时间线”（分页覆盖全天），失败再回退最近快讯。
  static Future<List<FlashNewsItem>> _fetchTodayFeed() async {
    try {
      final response = await http
          .get(_api('/api/news/today'))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final items = LiveMarketService.parseFlashPayload(response.body);
        if (items.isNotEmpty) return items;
      }
    } catch (_) {
      // 接口不可用时退回最近快讯。
    }
    return LiveMarketService.fetchFlash(limit: 120);
  }

  static Future<TodayIntradayData> fetchIntraday(
    String code, {
    String name = '',
    String sector = '当日盘面',
    DateTime? today,
  }) async {
    Object? proxyError;
    // 优先走代理，避免浏览器跨域、重定向或防盗链导致失败；原生也可复用。
    try {
      final response = await http
          .get(_api('/api/market/intraday?code=$code'))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        return parseIntraday(
          code,
          response.body,
          name: name,
          sector: sector,
          today: today,
        );
      }
      proxyError = Exception('分时代理返回 ${response.statusCode}');
    } catch (error) {
      proxyError = error;
    }

    try {
      final uri = Uri.parse('$_minuteBase?code=${symbolOf(code)}');
      final response = await http.get(uri).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) {
        throw Exception('腾讯分时接口返回 ${response.statusCode}');
      }
      return parseIntraday(
        code,
        response.body,
        name: name,
        sector: sector,
        today: today,
      );
    } catch (error) {
      throw Exception('${_reason(proxyError)} / ${_reason(error)}');
    }
  }

  /// 腾讯分时接口返回当日逐分钟价格，这里聚合为 5 分钟K线。
  static TodayIntradayData parseIntraday(
    String code,
    String body, {
    String name = '',
    String sector = '当日盘面',
    DateTime? today,
  }) {
    final root = jsonDecode(body) as Map<String, dynamic>;
    if (root['code'] != 0) throw const FormatException('当日分时数据格式异常');
    final symbol = symbolOf(code);
    final payload = root['data']?[symbol] as Map<String, dynamic>?;
    final inner = payload?['data'] as Map<String, dynamic>?;
    final rows = inner?['data'] as List<dynamic>?;
    if (rows == null || rows.isEmpty) {
      throw const FormatException('暂无当日分时数据');
    }

    final stamp = inner?['date']?.toString() ?? '';
    DateTime? day;
    if (stamp.length >= 8) {
      final year = int.tryParse(stamp.substring(0, 4));
      final month = int.tryParse(stamp.substring(4, 6));
      final date = int.tryParse(stamp.substring(6, 8));
      if (year != null && month != null && date != null) {
        day = DateTime(year, month, date);
      }
    }
    final target = today ?? day;
    if (target == null) throw const FormatException('当日分时缺少交易日期');
    if (day != null &&
        (day.year != target.year ||
            day.month != target.month ||
            day.day != target.day)) {
      return TodayIntradayData(
        code: code,
        name: name,
        sector: sector,
        bars: const [],
        prevClose: 0,
        isToday: false,
        source: '腾讯证券 · 分时',
      );
    }

    final bars = <Candle>[];
    DateTime? bucketTime;
    var open = 0.0;
    var high = 0.0;
    var low = 0.0;
    var close = 0.0;
    var firstCum = 0.0;
    var lastCum = 0.0;

    void flush() {
      final time = bucketTime;
      if (time == null) return;
      bars.add(
        Candle(
          time: time,
          open: open,
          high: high,
          low: low,
          close: close,
          volume: math.max(0, lastCum - firstCum),
        ),
      );
    }

    for (final row in rows) {
      final parts = row.toString().trim().split(RegExp(r'\s+'));
      if (parts.length < 3) continue;
      final clock = parts[0];
      if (clock.length < 4) continue;
      final hour = int.tryParse(clock.substring(0, 2));
      final minute = int.tryParse(clock.substring(2, 4));
      final price = double.tryParse(parts[1]);
      final cumulative = double.tryParse(parts[2]) ?? 0;
      if (hour == null || minute == null || price == null) continue;

      final minutes = hour * 60 + minute;
      final int endMinute;
      if (minutes >= 570 && minutes <= 690) {
        endMinute = 570 + math.max(1, ((minutes - 570) / 5).ceil()) * 5;
      } else if (minutes >= 780 && minutes <= 900) {
        endMinute = 780 + math.max(1, ((minutes - 780) / 5).ceil()) * 5;
      } else {
        continue;
      }
      final time = DateTime(
        target.year,
        target.month,
        target.day,
        endMinute ~/ 60,
        endMinute % 60,
      );
      if (bucketTime == null || time != bucketTime) {
        flush();
        bucketTime = time;
        open = price;
        high = price;
        low = price;
        close = price;
        firstCum = cumulative;
        lastCum = cumulative;
      } else {
        if (price > high) high = price;
        if (price < low) low = price;
        close = price;
        lastCum = cumulative;
      }
    }
    flush();
    if (bars.isEmpty) throw const FormatException('暂无当日分时数据');

    final qt = payload?['qt']?[symbol] as List<dynamic>?;
    final realName = qt != null && qt.length > 1 ? qt[1].toString() : name;
    final prevClose = qt != null && qt.length > 4 ? _number(qt[4]) : 0.0;
    return TodayIntradayData(
      code: code,
      name: realName.isEmpty ? name : realName,
      sector: sector,
      bars: bars,
      prevClose: prevClose,
      isToday: true,
      source: '腾讯证券 · 分时',
      date: DateTime(target.year, target.month, target.day),
    );
  }

  /// 把当日快讯映射到分时K线：消息出现时训练才弹出，最后一根不弹以免撞上结算。
  static List<TodayNewsEvent> buildNewsEvents({
    required List<Candle> bars,
    required List<FlashNewsItem> news,
    MarketOverview? overview,
    int limit = maxNews,
  }) {
    if (bars.length < 3 || news.isEmpty) return const [];
    final day = bars.first.time;
    final lastIndex = bars.length - 2;
    final best = <int, TodayNewsEvent>{};

    for (final item in news) {
      final text = '${item.title} ${item.content}'.trim();
      if (text.isEmpty) continue;
      final time = BeijingClock.fromNews(item.time);
      if (time.year != day.year ||
          time.month != day.month ||
          time.day != day.day) {
        continue;
      }
      final minutes = BeijingClock.minutesOfDay(time);
      if (minutes < 570 || minutes > 900) continue;
      if (!item.important && !NewsAnalysisService.looksDirectional(text)) {
        continue;
      }

      final analysis = NewsAnalysisService.analyze(item, overview);
      if (!item.important && analysis.tone == NewsTone.neutral) continue;

      var index = -1;
      for (var i = 1; i <= lastIndex; i++) {
        if (BeijingClock.minutesOfDay(bars[i].time) >= minutes) {
          index = i;
          break;
        }
      }
      if (index < 0) continue;

      final event = TodayNewsEvent(
        barIndex: index,
        time: time,
        analysis: analysis,
      );
      final current = best[index];
      if (current == null || _priority(event) > _priority(current)) {
        best[index] = event;
      }
    }

    final sorted = best.values.toList()
      ..sort((a, b) {
        final weight = _priority(b).compareTo(_priority(a));
        if (weight != 0) return weight;
        return a.barIndex.compareTo(b.barIndex);
      });
    return sorted.take(limit).toList()
      ..sort((a, b) => a.barIndex.compareTo(b.barIndex));
  }

  static int _priority(TodayNewsEvent event) {
    final important = event.analysis.news.important ? 1000 : 0;
    return important + event.analysis.score.abs();
  }

  static double _number(dynamic value) =>
      double.tryParse(value?.toString() ?? '') ?? 0;

  static Instrument _instrumentOf(MarketOverview? market, String code) {
    if (market != null) {
      for (final stock in market.stocks) {
        if (stock.code == code) {
          return Instrument(
            code: stock.code,
            name: stock.name,
            sector: '当日盘面',
            basePrice: stock.price > 0 ? stock.price : 1,
          );
        }
      }
    }
    for (final item in MockMarket.instruments) {
      if (item.code == code) return item;
    }
    return Instrument(code: code, name: code, sector: '当日盘面', basePrice: 1);
  }

  /// 指定标的只试一只；随机模式准备多个候选，单只无分时成交时自动换下一只。
  static List<Instrument> _candidates(MarketOverview? market, String? code) {
    if (code != null) return [_instrumentOf(market, code)];
    final pool = <Instrument>[];
    if (market != null) {
      final liquid =
          market.stocks
              .where((s) => !s.inactive && s.price > 0 && s.amount > 0)
              .toList()
            ..sort((a, b) => b.amount.compareTo(a.amount));
      for (final stock in liquid.take(24)) {
        pool.add(
          Instrument(
            code: stock.code,
            name: stock.name,
            sector: '当日盘面',
            basePrice: stock.price,
          ),
        );
      }
    }
    if (pool.isEmpty) {
      return [
        MockMarket.randomInstrument(
          math.Random(DateTime.now().microsecondsSinceEpoch),
        ),
      ];
    }
    final offset = math.Random(DateTime.now().microsecondsSinceEpoch)
        .nextInt(pool.length);
    return [...pool.skip(offset), ...pool.take(offset)].take(6).toList();
  }

  static String _reason(Object? error) {
    if (error == null) return '未返回当日分时数据';
    final text = error.toString().replaceFirst('Exception: ', '');
    if (text.contains('TimeoutException')) return '请求超时，请检查网络';
    if (text.contains('ClientException') || text.contains('Failed to fetch')) {
      return '网络请求被浏览器拦截';
    }
    return text.length > 100 ? '${text.substring(0, 100)}…' : text;
  }

  static String _sectorNameFor(MarketOverview? market, Instrument instrument) {
    if (market != null) {
      for (final sector in market.sectors) {
        if (sector.leaderCode == instrument.code ||
            sector.leaderSymbol.endsWith(instrument.code)) {
          return sector.name;
        }
      }
    }
    return instrument.sector.isEmpty ? '当日盘面' : instrument.sector;
  }
}
