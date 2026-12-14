import 'dart:math' as math;

/// 训练周期：日线 / 分时（每天 30 段）
enum TrainingMode { daily, intraday }

/// 单根 K 线
class Candle {
  const Candle({
    required this.time,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    required this.volume,
  });

  final DateTime time;
  final double open;
  final double high;
  final double low;
  final double close;
  final double volume;

  bool get isUp => close >= open;
  double get change => close - open;
  double get amplitude => open == 0 ? 0 : (high - low) / open;
}

/// 标的元数据
class Instrument {
  const Instrument({
    required this.code,
    required this.name,
    required this.sector,
    required this.basePrice,
  });

  final String code;
  final String name;
  final String sector;
  final double basePrice;

  String get display => '$code $name';
}

enum TradeAction { buy, sell }

/// 一笔成交
class TradeRecord {
  const TradeRecord({
    required this.barIndex,
    required this.time,
    required this.action,
    required this.price,
    required this.qty,
  });

  final int barIndex;
  final DateTime time;
  final TradeAction action;
  final double price;
  final int qty;

  bool get isBuy => action == TradeAction.buy;
  double get amount => price * qty;
}

/// 一笔已平仓交易（用于统计）
class ClosedTrade {
  const ClosedTrade({
    required this.entryIndex,
    required this.exitIndex,
    required this.entryPrice,
    required this.exitPrice,
    required this.qty,
    required this.pnl,
    required this.long,
  });

  final int entryIndex;
  final int exitIndex;
  final double entryPrice;
  final double exitPrice;
  final int qty;
  final double pnl;
  final bool long;

  double get returnPct => entryPrice == 0 ? 0 : pnl / (entryPrice * qty);
  int get holdBars => exitIndex - entryIndex;

  Map<String, dynamic> toJson() => {
        'entryIndex': entryIndex,
        'exitIndex': exitIndex,
        'entryPrice': entryPrice,
        'exitPrice': exitPrice,
        'qty': qty,
        'pnl': pnl,
        'long': long,
      };

  factory ClosedTrade.fromJson(Map<String, dynamic> j) => ClosedTrade(
        entryIndex: (j['entryIndex'] as num?)?.toInt() ?? 0,
        exitIndex: (j['exitIndex'] as num?)?.toInt() ?? 0,
        entryPrice: (j['entryPrice'] as num?)?.toDouble() ?? 0,
        exitPrice: (j['exitPrice'] as num?)?.toDouble() ?? 0,
        qty: (j['qty'] as num?)?.toInt() ?? 0,
        pnl: (j['pnl'] as num?)?.toDouble() ?? 0,
        long: j['long'] as bool? ?? true,
      );
}

/// 策略定义
class Strategy {
  const Strategy({
    required this.id,
    required this.name,
    required this.tagline,
    required this.description,
    required this.level,
    required this.allowShort,
    required this.accent,
  });

  final String id;
  final String name;
  final String tagline;
  final String description;
  final int level; // 1 入门 2 进阶 3 高阶
  final bool allowShort;
  final int accent; // 色彩值

  String get levelText => switch (level) { 1 => '入门', 2 => '进阶', _ => '高阶' };
}

/// 一局训练的结果快照
class SessionResult {
  SessionResult({
    required this.symbol,
    required this.name,
    required this.strategyId,
    required this.strategyName,
    required this.mode,
    required this.initialCash,
    required this.finalEquity,
    required this.equityCurve,
    required this.benchmarkCurve,
    required this.closed,
    required this.tradeCount,
    required this.startTime,
    required this.endTime,
    required this.finishedAt,
    required this.bars,
    required this.maxDrawdown,
    required this.winRate,
    required this.profitFactor,
    required this.avgHoldBars,
    required this.longRatio,
    required this.realized,
  });

  final String symbol;
  final String name;
  final String strategyId;
  final String strategyName;
  final TrainingMode mode;
  final double initialCash;
  final double finalEquity;
  final List<double> equityCurve;
  final List<double> benchmarkCurve;
  final List<ClosedTrade> closed;
  final int tradeCount;
  final DateTime startTime;
  final DateTime endTime;
  final DateTime finishedAt;
  final int bars;
  final double maxDrawdown;
  final double winRate;
  final double profitFactor;
  final double avgHoldBars;
  final double longRatio;
  final double realized;

  double get totalReturn => finalEquity / initialCash - 1;
  double get benchmarkReturn => benchmarkCurve.isEmpty ? 0 : benchmarkCurve.last / benchmarkCurve.first - 1;
  double get excess => totalReturn - benchmarkReturn;

  /// 复盘记录落库时使用的紧凑序列化（曲线保留两位小数以控制体积）
  Map<String, dynamic> toJson() => {
        'symbol': symbol,
        'name': name,
        'strategyId': strategyId,
        'strategyName': strategyName,
        'mode': mode.name,
        'initialCash': initialCash,
        'finalEquity': finalEquity,
        'equityCurve': equityCurve.map((e) => double.parse(e.toStringAsFixed(2))).toList(),
        'benchmarkCurve': benchmarkCurve.map((e) => double.parse(e.toStringAsFixed(2))).toList(),
        'closed': closed.map((e) => e.toJson()).toList(),
        'tradeCount': tradeCount,
        'startTime': startTime.toIso8601String(),
        'endTime': endTime.toIso8601String(),
        'finishedAt': finishedAt.toIso8601String(),
        'bars': bars,
        'maxDrawdown': maxDrawdown,
        'winRate': winRate,
        'profitFactor': profitFactor,
        'avgHoldBars': avgHoldBars,
        'longRatio': longRatio,
        'realized': realized,
      };

  factory SessionResult.fromJson(Map<String, dynamic> j) {
    List<double> curve(Object? raw) => raw is List
        ? raw.whereType<num>().map((e) => e.toDouble()).toList()
        : <double>[];
    List<ClosedTrade> trades(Object? raw) => raw is List
        ? raw
            .whereType<Map>()
            .map((e) => ClosedTrade.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : <ClosedTrade>[];
    DateTime time(Object? raw, [DateTime? fallback]) =>
        DateTime.tryParse(raw as String? ?? '') ?? fallback ?? DateTime.now();
    return SessionResult(
      symbol: j['symbol'] as String? ?? '',
      name: j['name'] as String? ?? '',
      strategyId: j['strategyId'] as String? ?? 'random',
      strategyName: j['strategyName'] as String? ?? '自由练习',
      mode: (j['mode'] as String?) == 'intraday' ? TrainingMode.intraday : TrainingMode.daily,
      initialCash: (j['initialCash'] as num?)?.toDouble() ?? 1000000,
      finalEquity: (j['finalEquity'] as num?)?.toDouble() ?? 1000000,
      equityCurve: curve(j['equityCurve']),
      benchmarkCurve: curve(j['benchmarkCurve']),
      closed: trades(j['closed']),
      tradeCount: (j['tradeCount'] as num?)?.toInt() ?? 0,
      startTime: time(j['startTime']),
      endTime: time(j['endTime']),
      finishedAt: time(j['finishedAt']),
      bars: (j['bars'] as num?)?.toInt() ?? 0,
      maxDrawdown: (j['maxDrawdown'] as num?)?.toDouble() ?? 0,
      winRate: (j['winRate'] as num?)?.toDouble() ?? 0,
      profitFactor: (j['profitFactor'] as num?)?.toDouble() ?? 0,
      avgHoldBars: (j['avgHoldBars'] as num?)?.toDouble() ?? 0,
      longRatio: (j['longRatio'] as num?)?.toDouble() ?? 0,
      realized: (j['realized'] as num?)?.toDouble() ?? 0,
    );
  }

  int get score {
    if (tradeCount == 0) return 40;
    var s = 62.0;
    s += excess * 120;
    s += (winRate - .5) * 26;
    s -= maxDrawdown * 45;
    s += (profitFactor - 1).clamp(-1, 1.6) * 7;
    if (tradeCount < 2) s -= 12;
    if (tradeCount > bars / 8) s -= 8;
    return s.round().clamp(18, 99);
  }

  String get verdict {
    final sc = score;
    if (sc >= 85) return '盘感在线 · 节奏大师';
    if (sc >= 72) return '方法成型 · 继续打磨';
    if (sc >= 58) return '思路清晰 · 执行待稳';
    if (sc >= 45) return '有想法 · 缺纪律';
    return '先把动作做对';
  }

  List<String> get insights {
    final list = <String>[];
    if (tradeCount == 0) {
      list.add('本局没有出手：先练习识别「趋势 + 关键位」，再决定是否交易。');
      return list;
    }
    if (tradeCount < 3) {
      list.add('样本偏少：建议一局至少完成 3~5 笔交易，才能判断方法是否可复制。');
    }
    if (tradeCount > math.max(4, bars / 12)) {
      list.add('换手偏高：平均 ${(bars / math.max(tradeCount, 1)).round()} 根K线交易一次，注意等待信号确认。');
    }
    if (winRate < .35) {
      list.add('胜率偏低：优先练习在支撑/压力位附近进场，减少追涨杀跌。');
    }
    if (profitFactor < 1) {
      list.add('盈亏比不足：让盈利单多走一段，亏损单严格按计划离场。');
    }
    if (maxDrawdown > .18) {
      list.add('回撤偏大：单笔风险控制在总资金 2% 以内，分批建仓降低波动。');
    }
    if (excess > .03) {
      list.add('跑赢同期持有：你的择时动作创造了正超额，继续保持。');
    } else if (excess < -.03) {
      list.add('跑输同期持有：本段行情更奖励「拿住」，减少无谓进出。');
    }
    if (avgHoldBars < 3) {
      list.add('持仓过短：多数交易在 3 根K线内结束，容易只赚到噪音。');
    }
    if (list.isEmpty) {
      list.add('节奏稳健：收益、回撤与交易频率都在合理区间，可以尝试更高难度标的。');
    }
    return list;
  }
}
