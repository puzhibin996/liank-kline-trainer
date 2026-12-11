import 'dart:math' as math;

import '../models/models.dart';

/// 本地行情沙盒：生成可控、可复现、带有趋势/箱体/突破结构的日线数据。
/// 真实行情（iTick 等）可在此实现同名接口后替换，训练引擎无需改动。
class MockMarket {
  static const instruments = <Instrument>[
    Instrument(code: '600519', name: '贵州茅台', sector: '白酒', basePrice: 1525.52),
    Instrument(code: '300750', name: '宁德时代', sector: '电池', basePrice: 202.12),
    Instrument(code: '002594', name: '比亚迪', sector: '汽车', basePrice: 72.69),
    Instrument(code: '601318', name: '中国平安', sector: '保险', basePrice: 55.00),
    Instrument(code: '688981', name: '中芯国际', sector: '半导体', basePrice: 78),
    Instrument(code: '000858', name: '五粮液', sector: '白酒', basePrice: 79.24),
    Instrument(code: '601899', name: '紫金矿业', sector: '有色', basePrice: 19),
    Instrument(code: '300059', name: '东方财富', sector: '券商', basePrice: 23),
    Instrument(code: '002415', name: '海康威视', sector: '安防', basePrice: 31),
    Instrument(code: '603288', name: '海天味业', sector: '调味品', basePrice: 43),
    Instrument(code: '601988', name: '中国银行', sector: '银行', basePrice: 5.6),
    Instrument(code: '000001', name: '平安银行', sector: '银行', basePrice: 12.09),
  ];

  static final Map<String, List<Candle>> _cache = {};

  static Instrument byCode(String code) =>
      instruments.firstWhere((e) => e.code == code, orElse: () => instruments.first);

  static Instrument randomInstrument(math.Random rnd) =>
      instruments[rnd.nextInt(instruments.length)];

  /// 720 根日线，固定结束日期，保证同一标的可复现
  static List<Candle> history(Instrument ins, {int length = 720}) {
    final key = '${ins.code}_$length';
    final cached = _cache[key];
    if (cached != null) return cached;

    final rnd = math.Random(_seedOf(ins.code));
    final dates = _tradingDays(length, DateTime(2026, 12, 4));
    final out = <Candle>[];

    double price = ins.basePrice * (0.82 + rnd.nextDouble() * 0.42);
    double anchor = price;
    int regime = 0; // 0 箱体 1 上升 2 下降 3 缩量 4 突破
    int regimeLeft = 0;
    double drift = 0;
    double vol = 0.016;

    for (int i = 0; i < length; i++) {
      if (regimeLeft-- <= 0) {
        final roll = rnd.nextDouble();
        if (roll < 0.30) {
          regime = 0;
          drift = 0;
          vol = 0.010 + rnd.nextDouble() * 0.006;
          regimeLeft = 22 + rnd.nextInt(26);
          anchor = price;
        } else if (roll < 0.58) {
          regime = 1;
          drift = 0.0032 + rnd.nextDouble() * 0.0028;
          vol = 0.012 + rnd.nextDouble() * 0.010;
          regimeLeft = 24 + rnd.nextInt(34);
        } else if (roll < 0.82) {
          regime = 2;
          drift = -(0.0026 + rnd.nextDouble() * 0.0028);
          vol = 0.013 + rnd.nextDouble() * 0.011;
          regimeLeft = 20 + rnd.nextInt(30);
        } else if (roll < 0.92) {
          regime = 3;
          drift = 0;
          vol = 0.005 + rnd.nextDouble() * 0.003;
          regimeLeft = 10 + rnd.nextInt(12);
        } else {
          regime = 4;
          drift = 0.0075 + rnd.nextDouble() * 0.005;
          vol = 0.020 + rnd.nextDouble() * 0.010;
          regimeLeft = 5 + rnd.nextInt(7);
        }
      }

      double ret = drift + _shock(rnd) * vol;
      if (regime == 0) ret += (anchor - price) / price * 0.06;
      if (regime == 4 && i > 0) ret += 0.0015;
      ret = ret.clamp(-0.098, 0.098);

      final gap = _shock(rnd) * vol * 0.3;
      final open = math.max(1.0, price * (1 + gap));
      final close = math.max(1.0, open * (1 + ret));
      final wick = (0.15 + rnd.nextDouble() * 0.55) * vol;
      final high = math.max(open, close) * (1 + wick);
      final low = math.min(open, close) * (1 - wick);

      final baseVol = 60000 + rnd.nextDouble() * 90000;
      final volume = baseVol * (0.65 + rnd.nextDouble() * 0.8) * (1 + ret.abs() * 22);

      out.add(Candle(
        time: dates[i],
        open: _round(open),
        high: _round(high),
        low: _round(low),
        close: _round(close),
        volume: volume.roundToDouble(),
      ));
      price = close;
    }

    // 把整段行情缩放到标的当前合理价位，避免长周期漂移出离谱价格
    final target = ins.basePrice * (0.92 + rnd.nextDouble() * 0.16);
    final scale = out.last.close == 0 ? 1.0 : target / out.last.close;
    for (int i = 0; i < out.length; i++) {
      final c = out[i];
      final open = _round(c.open * scale);
      final close = _round(c.close * scale);
      final high = _round(math.max(c.high * scale, math.max(open, close)));
      final low = _round(math.min(c.low * scale, math.min(open, close)));
      out[i] = Candle(
        time: c.time,
        open: open,
        high: high,
        low: low,
        close: close,
        volume: c.volume,
      );
    }

    _cache[key] = out;
    return out;
  }

  /// 按真实交易分钟拆分一天：09:30-11:30、13:00-15:00，
  /// 每 [minutes] 分钟一根，240 分钟因此对应 240/minutes 根。
  static List<Candle> intradayDay(Candle day, double prevClose, math.Random rnd,
      {int minutes = 5}) {
    final segments = (240 / minutes).round();
    final sigma = day.close * 0.0012 * math.sqrt(minutes / 5);
    final prices = List<double>.filled(segments, day.open);
    double walk = 0;
    for (int i = 1; i < segments - 1; i++) {
      walk += (rnd.nextDouble() + rnd.nextDouble() - 1) * sigma * 2;
      final base = day.open + (day.close - day.open) * i / (segments - 1);
      prices[i] = (base + walk).clamp(day.low, day.high).toDouble();
    }
    prices[0] = day.open;
    prices[segments - 1] = day.close;
    // 盘中触及当日最高 / 最低
    if (segments > 4) {
      prices[1 + rnd.nextInt(segments - 3)] = day.high;
      prices[1 + rnd.nextInt(segments - 3)] = day.low;
    }

    final out = <Candle>[];
    for (int i = 0; i < segments; i++) {
      final open = i == 0 ? day.open : prices[i - 1];
      final close = prices[i];
      final wick = day.close * 0.0004 * math.sqrt(minutes / 5) * (0.4 + rnd.nextDouble());
      final high = math.min(day.high, math.max(open, close) + wick);
      final low = math.max(day.low, math.min(open, close) - wick);
      final volume = day.volume / segments * (0.6 + rnd.nextDouble() * 0.8);
      out.add(Candle(
        time: _barTime(day.time, i, minutes),
        open: _round(open),
        high: _round(high),
        low: _round(low),
        close: _round(close),
        volume: volume.roundToDouble(),
      ));
    }
    return out;
  }

  /// 每根 K 线的结束时间（真实交易时段，跳过午休）
  static DateTime _barTime(DateTime day, int i, int minutes) {
    final elapsed = (i + 1) * minutes;
    final clock = elapsed <= 120 ? 9 * 60 + 30 + elapsed : 13 * 60 + (elapsed - 120);
    return DateTime(day.year, day.month, day.day, clock ~/ 60, clock % 60);
  }

  static List<DateTime> _tradingDays(int count, DateTime end) {
    final dates = <DateTime>[];
    var d = end;
    while (dates.length < count) {
      if (d.weekday <= DateTime.friday) dates.add(DateTime(d.year, d.month, d.day));
      d = d.subtract(const Duration(days: 1));
    }
    return dates.reversed.toList();
  }

  static double _shock(math.Random rnd) =>
      (rnd.nextDouble() + rnd.nextDouble() + rnd.nextDouble() - 1.5) * 0.9;

  static double _round(double v) => (v * 100).roundToDouble() / 100;
  static double _round4(double v) => (v * 10000).roundToDouble() / 10000;

  static int _seedOf(String code) {
    var h = 17;
    for (final unit in code.codeUnits) {
      h = h * 31 + unit;
    }
    return h & 0x7fffffff;
  }

  /// 行情页用的近 N 日走势
  static List<double> sparkline(String code, {int n = 42}) {
    final list = history(byCode(code));
    return list.sublist(list.length - n).map((e) => e.close).toList();
  }

  /// 行情页用的实时快照（伪实时，按秒波动）
  static Quote quote(String code) {
    final list = history(byCode(code));
    final last = list.last;
    final prev = list[list.length - 2];
    final t = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final wave = math.sin(t / 7 + _seedOf(code) % 13) * 0.0035;
    final price = _round4(last.close * (1 + wave));
    return Quote(
      instrument: byCode(code),
      price: price,
      prevClose: prev.close,
      open: last.open,
      high: last.high,
      low: last.low,
      turnOver: last.volume * price,
    );
  }
}

class Quote {
  const Quote({
    required this.instrument,
    required this.price,
    required this.prevClose,
    required this.open,
    required this.high,
    required this.low,
    required this.turnOver,
  });

  final Instrument instrument;
  final double price;
  final double prevClose;
  final double open;
  final double high;
  final double low;
  final double turnOver;

  double get change => price - prevClose;
  double get changePct => prevClose == 0 ? 0 : change / prevClose;
  bool get isUp => change >= 0;
}
