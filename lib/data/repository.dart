import 'dart:math' as math;

import '../data/indicators.dart';
import '../data/mock_market.dart';
import '../data/strategies.dart';
import '../models/models.dart';
import '../services/user_store.dart';
import 'itick_client.dart';
import 'local_market.dart';

/// 一局训练所需的数据
class TrainingSession {
  TrainingSession({
    required this.instrument,
    required this.strategy,
    required this.candles,
    required this.startIndex,
    this.mode = TrainingMode.daily,
    this.slicesPerDay = 1,
    this.intradayMinutes = 1,
    this.firstPrevClose = 0,
    this.real = false,
    this.source = '本地沙盒',
    this.contextCandles,
    this.contextAnchor = 0,
    this.dailyCandles,
    this.dailyAnchor = 0,
  });

  final Instrument instrument;
  final Strategy strategy;
  final List<Candle> candles;
  final int startIndex;
  final TrainingMode mode;
  final int slicesPerDay;
  final int intradayMinutes;
  final double firstPrevClose;
  final bool real;
  final String source;

  /// 图表展示用的完整历史（可跨年）；为空时等同 candles
  final List<Candle>? contextCandles;

  /// contextCandles 中对应本局第一根 K 线的下标
  final int contextAnchor;

  /// 分时模式下可切换的日线历史
  final List<Candle>? dailyCandles;
  final int dailyAnchor;

  late final List<Candle> displayCandles = contextCandles ?? candles;
  late final Indicators displayIndicators =
      Indicators.fromCandles(displayCandles);
  late final List<Candle> dayCandles = dailyCandles ?? candles;
  late final Indicators dayIndicators = Indicators.fromCandles(dayCandles);

  bool get hasDailyContext => dailyCandles != null && dailyCandles!.length > 1;

  int displayIndexOf(int engineIndex) =>
      contextAnchor + (engineIndex - startIndex);

  int dailyIndexOf(int engineDayIndex) => dailyAnchor + engineDayIndex;

  late final Indicators indicators = Indicators.fromCandles(candles);

  bool get isIntraday => mode == TrainingMode.intraday;

  int dayStartIndex(int index) =>
      isIntraday ? (index ~/ slicesPerDay) * slicesPerDay : index;

  double prevCloseFor(int index) {
    if (!isIntraday) {
      return index > 0 ? candles[index - 1].close : candles[index].open;
    }
    final ds = dayStartIndex(index);
    return ds > 0 ? candles[ds - 1].close : firstPrevClose;
  }
}

/// 数据仓库：默认走本地沙盒；接入真实行情时替换 [buildSession] 内部实现即可。
class MarketRepository {
  static Future<TrainingSession> buildSession({
    String? code,
    String? strategyId,
    TrainingMode mode = TrainingMode.daily,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 240));
    final rnd = math.Random(DateTime.now().microsecondsSinceEpoch);
    final sampleCodes = await LocalMarketData.codes();
    final ins = code != null
        ? MockMarket.byCode(code)
        : (sampleCodes.isEmpty
            ? MockMarket.randomInstrument(rnd)
            : MockMarket.byCode(sampleCodes[rnd.nextInt(sampleCodes.length)]));
    final strategy = strategyById(strategyId ?? 'random');

    String? realError;
    if (UserStore.itickToken.isNotEmpty) {
      try {
        return await _buildReal(ins, strategy, mode, UserStore.itickToken);
      } catch (e) {
        realError = e.toString();
      }
    }

    final source = realError == null ? '本地沙盒' : '本地沙盒（iTick 不可用）';

    // 本地真实数据包：日线双源可选，分时 5 分钟（BaoStock 多年历史）
    if (mode == TrainingMode.daily) {
      final local =
          await LocalMarketData.loadDaily(ins.code, UserStore.dailySource);
      if (local != null && local.candles.length >= 180) {
        final full = local.candles;
        final start = rnd.nextInt(full.length - 180 + 1);
        return TrainingSession(
          instrument: ins,
          strategy: strategy,
          candles: full.sublist(start, start + 180),
          startIndex: 0,
          contextCandles: full,
          contextAnchor: start,
          mode: TrainingMode.daily,
          real: true,
          source: local.source,
        );
      }
    } else {
      final local = await LocalMarketData.loadIntraday(ins.code);
      const perDay = 48;
      const days = 180;
      if (local != null) {
        final full = local.candles;
        final totalDays = full.length ~/ perDay;
        if (totalDays >= days) {
          final startDay = rnd.nextInt(totalDays - days + 1);
          final endDay = startDay + days;
          final before = math.min(62, startDay);
          final contextStartDay = startDay - before;
          final bars =
              full.sublist(startDay * perDay, endDay * perDay);
          final context = full.sublist(
              contextStartDay * perDay, endDay * perDay);

          List<Candle>? dailyFull;
          var dailyAnchor = 0;
          final dailyDs =
              await LocalMarketData.loadDaily(ins.code, UserStore.dailySource);
          if (dailyDs != null) {
            dailyFull = dailyDs.candles;
            var idx = dailyFull
                .lastIndexWhere((c) => !c.time.isAfter(bars.first.time));
            if (idx < 0) idx = 0;
            dailyAnchor = idx.clamp(0, dailyFull.length - 1).toInt();
          }

          final prevClose = startDay > 0
              ? full[startDay * perDay - 1].close
              : bars.first.open;
          return TrainingSession(
            instrument: ins,
            strategy: strategy,
            candles: bars,
            startIndex: 0,
            mode: TrainingMode.intraday,
            slicesPerDay: perDay,
            intradayMinutes: local.minutes,
            firstPrevClose: prevClose,
            contextCandles: context,
            contextAnchor: before * perDay,
            dailyCandles: dailyFull,
            dailyAnchor: dailyAnchor,
            real: true,
            source: local.source,
          );
        }
      }
    }

    final daily = MockMarket.history(ins);
    if (mode == TrainingMode.intraday) {
      // 180 个交易日 × 240 根 1 分钟 K 线
      const perDay = 240;
      const days = 180;
      final endDay = daily.length - 1;
      final startDay = endDay - days + 1;
      final prevClose = daily[startDay - 1].close;
      final slices = <Candle>[];
      for (int d = startDay; d <= endDay; d++) {
        final ref = d == startDay ? prevClose : daily[d - 1].close;
        slices.addAll(MockMarket.intradayDay(daily[d], ref, rnd, minutes: 1));
      }
      return TrainingSession(
        instrument: ins,
        strategy: strategy,
        candles: slices,
        startIndex: 0,
        mode: TrainingMode.intraday,
        slicesPerDay: perDay,
        intradayMinutes: 1,
        firstPrevClose: prevClose,
        source: source,
      );
    }

    // 日线：一个训练周期固定 180 根
    const replayBars = 180;
    final startIndex = daily.length - replayBars;
    return TrainingSession(
      instrument: ins,
      strategy: strategy,
      candles: daily,
      startIndex: startIndex.clamp(80, daily.length - 40),
      mode: TrainingMode.daily,
      source: source,
    );
  }

  static Future<TrainingSession> _buildReal(
    Instrument ins,
    Strategy strategy,
    TrainingMode mode,
    String token,
  ) async {
    final client = ItickClient(token);
    final region = ItickClient.regionForCode(ins.code);

    if (mode == TrainingMode.daily) {
      final bars = await client.kline(
        region: region,
        code: ins.code,
        kType: 8,
        limit: 220,
      );
      if (bars.length < 120) throw ItickException('日线数据不足（${bars.length} 根）');
      final take = bars.length > 180 ? bars.sublist(bars.length - 180) : bars;
      return TrainingSession(
        instrument: ins,
        strategy: strategy,
        candles: take,
        startIndex: 0,
        mode: TrainingMode.daily,
        real: true,
        source: 'iTick 真实',
      );
    }

    // 1 分钟线：向前分页拉取 180 个交易日 + 1 天（用于首日昨收）
    const perDay = 240;
    const days = 180;
    const need = perDay * (days + 1);
    final byTs = <int, Candle>{};
    int? et;
    int requests = 0;
    while (byTs.length < need && requests < 70) {
      final batch = await client.kline(
        region: region,
        code: ins.code,
        kType: 1,
        limit: 720,
        et: et,
      );
      requests++;
      if (batch.isEmpty) break;
      for (final c in batch) {
        byTs[ItickClient.utcMillis(c)] = c;
      }
      final oldest = ItickClient.utcMillis(batch.first);
      if (et != null && oldest >= et) break;
      et = oldest - 1;
    }

    final sorted = byTs.values.toList()..sort((a, b) => a.time.compareTo(b.time));
    final byDay = <String, List<Candle>>{};
    for (final c in sorted) {
      final minute = c.time.hour * 60 + c.time.minute;
      final regular =
          (minute >= 570 && minute <= 690) || (minute >= 780 && minute <= 900);
      if (!regular) continue; // 去掉集合竞价等非连续交易分钟
      final key = '${c.time.year}-${c.time.month}-${c.time.day}';
      (byDay[key] ??= []).add(c);
    }
    final complete = byDay.values.where((d) => d.length >= perDay).toList();
    if (complete.length < days) {
      throw ItickException('1 分钟历史不足 180 个交易日（仅 ${complete.length} 天）');
    }

    final picks = complete.sublist(complete.length - days);
    final slices = <Candle>[];
    for (final day in picks) {
      final bars = day.length > perDay ? day.sublist(day.length - perDay) : day;
      slices.addAll(bars);
    }
    final prevIndex = complete.length - days - 1;
    final prevClose =
        prevIndex >= 0 ? complete[prevIndex].last.close : picks.first.first.open;

    return TrainingSession(
      instrument: ins,
      strategy: strategy,
      candles: slices,
      startIndex: 0,
      mode: TrainingMode.intraday,
      slicesPerDay: perDay,
      intradayMinutes: 1,
      firstPrevClose: prevClose,
      real: true,
      source: 'iTick 真实',
    );
  }
}
