import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import '../core/format.dart';
import 'live_market_service.dart';

/// 板块情绪热度：板块被新闻提及的次数，与当日真实涨跌一起展示。
class SectorEmotion {
  const SectorEmotion({required this.sector, required this.newsCount});

  final MarketSector sector;
  final int newsCount;

  /// 交易情绪强度：板块涨幅 + 资金占比 + 领涨股涨幅。
  double get score {
    final fundRatio = sector.amount > 0 && sector.netInflow != null
        ? sector.netInflow! / sector.amount * 100
        : 0.0;
    return sector.changePercent * 1.2 +
        fundRatio.clamp(-25.0, 25.0) * 0.8 +
        sector.leaderPercent * 0.3;
  }
}

/// 单条快讯与板块、个股的联动结果，涨跌均为当日真实行情。
class NewsLink {
  const NewsLink({
    required this.news,
    required this.sectors,
    required this.stocks,
  });

  final FlashNewsItem news;
  final List<MarketSector> sectors;
  final List<MarketStock> stocks;
}

/// 全市场原始读数：既可由行情快照聚合，也可由服务端采样点还原，
/// 保证「实时温度」与「走势采样点」使用同一套口径。
class SentimentReading {
  const SentimentReading({
    required this.total,
    required this.tradable,
    required this.advance,
    required this.decline,
    required this.flat,
    required this.limitUp,
    required this.limitDown,
    required this.strongUp,
    required this.strongDown,
    required this.avgChange,
    required this.totalAmount,
    required this.totalMainNet,
    this.time,
  });

  final int total;
  final int tradable;
  final int advance;
  final int decline;
  final int flat;
  final int limitUp;
  final int limitDown;
  final int strongUp;
  final int strongDown;
  final double avgChange;
  final double totalAmount;
  final double totalMainNet;
  final DateTime? time;

  factory SentimentReading.fromJson(Map<String, dynamic> json) =>
      SentimentReading(
        total: _intOf(json['total']),
        tradable: _intOf(json['tradable']),
        advance: _intOf(json['advance']),
        decline: _intOf(json['decline']),
        flat: _intOf(json['flat']),
        limitUp: _intOf(json['limitUp']),
        limitDown: _intOf(json['limitDown']),
        strongUp: _intOf(json['strongUp']),
        strongDown: _intOf(json['strongDown']),
        avgChange: _numOf(json['avgChange']),
        totalAmount: _numOf(json['amount']),
        totalMainNet: _numOf(json['mainNet']),
        time: _beijingWallClock(json['t']),
      );

  static double _numOf(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse('${value ?? ''}') ?? 0;
  }

  static int _intOf(dynamic value) => _numOf(value).round();

  /// 接口时间带 +08:00 偏移，统一换算成北京时间墙钟，
  /// 避免在非东八区设备（如 CI 的 UTC 环境）显示与断言出现 8 小时偏移。
  static DateTime? _beijingWallClock(dynamic value) {
    final parsed = DateTime.tryParse('${value ?? ''}');
    if (parsed == null) return null;
    if (!parsed.isUtc) return parsed;
    return parsed.add(const Duration(hours: 8));
  }
}

/// 四个因子的得分，权重之和为 1，加权后即为情绪温度。
class SentimentScores {
  const SentimentScores({
    required this.breadth,
    required this.strength,
    required this.extreme,
    required this.fund,
    required this.temperature,
    required this.breadthRatio,
    required this.fundRatio,
  });

  /// 涨跌广度分（上涨占比 × 100）。
  final double breadth;

  /// 涨跌强度分（平均涨幅映射）。
  final double strength;

  /// 涨跌停极值分。
  final double extreme;

  /// 资金方向分（主力净流入占成交额）。
  final double fund;

  /// 加权后的情绪温度 0-100。
  final double temperature;

  /// 上涨家数占比 0-1，用于阶段判断。
  final double breadthRatio;

  /// 主力净流入占成交额比例。
  final double fundRatio;
}

/// 情绪因子：解释温度「为什么高、为什么低」的最小单元。
class SentimentFactor {
  const SentimentFactor({
    required this.key,
    required this.label,
    required this.weight,
    required this.score,
    required this.reading,
    required this.note,
  });

  final String key;
  final String label;
  final double weight;
  final double score;

  /// 关键读数，例如「上涨占比 66.9%」。
  final String reading;

  /// 明细说明，例如「上涨 3,727 家 · 下跌 1,843 家」。
  final String note;

  /// 相对中性 50 分的加权贡献，四因子之和等于「温度 - 50」。
  double get deviation => (score - 50) * weight;

  bool get supportsBull => deviation >= 0;

  String get deviationLabel => _signed(deviation);

  static String _signed(double value) =>
      '${value >= 0 ? '+' : ''}${value.toStringAsFixed(1)}';
}

/// 情绪温度采样点：服务端按全市场快照逐分钟聚合，本地统一计算温度。
class SentimentSnapshot {
  const SentimentSnapshot({
    required this.time,
    required this.temperature,
    required this.phase,
    required this.factors,
    required this.reading,
  });

  final DateTime time;
  final double temperature;
  final String phase;
  final List<SentimentFactor> factors;
  final SentimentReading reading;

  factory SentimentSnapshot.from(SentimentReading reading) {
    final scores = SentimentService.scoreOf(reading);
    return SentimentSnapshot(
      time: reading.time ?? DateTime.now(),
      temperature: scores.temperature,
      phase: SentimentService.phaseOf(scores, reading),
      factors: SentimentService.factorsOf(reading, scores),
      reading: reading,
    );
  }
}

/// 全市场情绪快照，全部由当日真实行情聚合，不做主观打分。
class MarketSentiment {
  const MarketSentiment({
    required this.total,
    required this.tradable,
    required this.advance,
    required this.decline,
    required this.flat,
    required this.limitUp,
    required this.limitDown,
    required this.strongUp,
    required this.strongDown,
    required this.avgChange,
    required this.totalAmount,
    required this.totalMainNet,
    required this.temperature,
    required this.breadthScore,
    required this.strengthScore,
    required this.extremeScore,
    required this.fundScore,
    required this.phase,
    required this.phaseHint,
    required this.factors,
    required this.driver,
    required this.driverType,
    required this.conclusion,
    required this.rootCauses,
    required this.divergences,
    required this.hotSectors,
    required this.coldSectors,
  });

  final int total;
  final int tradable;
  final int advance;
  final int decline;
  final int flat;
  final int limitUp;
  final int limitDown;
  final int strongUp;
  final int strongDown;
  final double avgChange;
  final double totalAmount;
  final double totalMainNet;
  final double temperature;
  final double breadthScore;
  final double strengthScore;
  final double extremeScore;
  final double fundScore;
  final String phase;
  final String phaseHint;

  /// 四因子拆解，用于解释温度高低的具体来源。
  final List<SentimentFactor> factors;

  /// 影响最大的因子名称，例如「涨跌广度」。
  final String driver;

  /// 驱动类型，例如「涨跌广度驱动」「多因素共振」。
  final String driverType;

  /// 一句话结论，回答「为什么涨、为什么跌」。
  final String conclusion;

  /// 逐因子根因说明，按影响绝对值排序。
  final List<String> rootCauses;

  /// 因子之间的背离与风险提示。
  final List<String> divergences;

  final List<SectorEmotion> hotSectors;
  final List<SectorEmotion> coldSectors;

  double get breadth =>
      advance + decline == 0 ? 0 : advance / (advance + decline) * 100;
}

class SentimentService {
  const SentimentService._();

  /// 涨跌停幅度：北交所 30%，创业板/科创板 20%，主板 10%（ST 5%）。
  static double limitRatio(String code, String name) {
    if (code.startsWith('4') || code.startsWith('8') || code.startsWith('92')) {
      return 0.30;
    }
    final isGem =
        code.startsWith('300') ||
        code.startsWith('301') ||
        code.startsWith('688') ||
        code.startsWith('689');
    if (isGem) return 0.20;
    return name.toUpperCase().contains('ST') ? 0.05 : 0.10;
  }

  static double? _previousClose(MarketStock stock) {
    if (stock.previousClose != null && stock.previousClose! > 0) {
      return stock.previousClose;
    }
    if (stock.price <= 0) return null;
    final base = 1 + stock.changePercent / 100;
    if (base <= 0.01) return null;
    return stock.price / base;
  }

  static double _round2(double value) => (value * 100).roundToDouble() / 100;

  /// 按交易所涨跌停规则估算涨停；无成交或数据缺失时不计入。
  static bool isLimitUp(MarketStock stock) {
    if (stock.price <= 0 || stock.amount <= 0) return false;
    final previous = _previousClose(stock);
    if (previous == null) return false;
    final limit = _round2(previous * (1 + limitRatio(stock.code, stock.name)));
    return stock.price >= limit - 0.001;
  }

  static bool isLimitDown(MarketStock stock) {
    if (stock.price <= 0 || stock.amount <= 0) return false;
    final previous = _previousClose(stock);
    if (previous == null) return false;
    final limit = _round2(previous * (1 - limitRatio(stock.code, stock.name)));
    return stock.price <= limit + 0.001;
  }

  static double _clamp(double value, double low, double high) =>
      math.min(high, math.max(low, value));

  /// 从全市场行情快照聚合原始读数。
  static SentimentReading readingOf(MarketOverview overview) {
    var advance = 0;
    var decline = 0;
    var flat = 0;
    var limitUp = 0;
    var limitDown = 0;
    var strongUp = 0;
    var strongDown = 0;
    var totalAmount = 0.0;
    var totalMainNet = 0.0;
    var changeSum = 0.0;
    var weighted = 0;

    for (final stock in overview.stocks) {
      final hasTrade = stock.price > 0 && stock.amount > 0;
      if (hasTrade) {
        totalAmount += stock.amount;
        totalMainNet += stock.mainNet ?? 0;
        changeSum += stock.changePercent;
        weighted++;
      }
      if (stock.inactive || !hasTrade) {
        flat++;
        continue;
      }
      if (stock.changePercent > 0) {
        advance++;
      } else if (stock.changePercent < 0) {
        decline++;
      } else {
        flat++;
      }
      if (stock.changePercent >= 5) strongUp++;
      if (stock.changePercent <= -5) strongDown++;
      if (isLimitUp(stock)) limitUp++;
      if (isLimitDown(stock)) limitDown++;
    }

    return SentimentReading(
      time: overview.asOf,
      total: overview.stocks.length,
      tradable: weighted,
      advance: advance,
      decline: decline,
      flat: flat,
      limitUp: limitUp,
      limitDown: limitDown,
      strongUp: strongUp,
      strongDown: strongDown,
      avgChange: weighted == 0 ? 0.0 : changeSum / weighted,
      totalAmount: totalAmount,
      totalMainNet: totalMainNet,
    );
  }

  /// 四因子得分与加权温度，实时行情与走势采样点共用同一套算法。
  static SentimentScores scoreOf(SentimentReading reading) {
    final breadth = reading.advance + reading.decline == 0
        ? 0.0
        : reading.advance / (reading.advance + reading.decline);
    final breadthScore = breadth * 100;
    final strengthScore = _clamp(50 + reading.avgChange * 12, 0, 100);
    final extremes = math.max(30, reading.advance + reading.decline);
    final extremeScore = _clamp(
      50 + (reading.limitUp - reading.limitDown) * 120 / extremes,
      0,
      100,
    );
    final fundRatio = reading.totalAmount > 0
        ? reading.totalMainNet / reading.totalAmount
        : 0.0;
    final fundScore = _clamp(50 + fundRatio * 900, 0, 100);
    final temperature = _clamp(
      breadthScore * 0.30 +
          strengthScore * 0.25 +
          extremeScore * 0.20 +
          fundScore * 0.25,
      0,
      100,
    );
    return SentimentScores(
      breadth: breadthScore,
      strength: strengthScore,
      extreme: extremeScore,
      fund: fundScore,
      temperature: temperature,
      breadthRatio: breadth,
      fundRatio: fundRatio,
    );
  }

  /// 情绪阶段，与温度、广度、涨跌停共同决定。
  static String phaseOf(SentimentScores scores, SentimentReading reading) =>
      _phaseOf(
        temperature: scores.temperature,
        breadth: scores.breadthRatio,
        avgChange: reading.avgChange,
        limitUp: reading.limitUp,
        limitDown: reading.limitDown,
      );

  /// 四因子拆解：每一项都带真实读数，避免只给一个无法解释的温度。
  static List<SentimentFactor> factorsOf(
    SentimentReading reading,
    SentimentScores scores,
  ) {
    return [
      SentimentFactor(
        key: 'breadth',
        label: '涨跌广度',
        weight: .30,
        score: scores.breadth,
        reading: '上涨占比 ${scores.breadth.toStringAsFixed(1)}%',
        note:
            '上涨 ${reading.advance} 家 · 下跌 ${reading.decline} 家 · '
            '平盘/无成交 ${reading.flat} 家',
      ),
      SentimentFactor(
        key: 'strength',
        label: '涨跌强度',
        weight: .25,
        score: scores.strength,
        reading: '平均涨幅 ${fmtPercent(reading.avgChange)}',
        note:
            '涨超 5% ${reading.strongUp} 家 · '
            '跌超 5% ${reading.strongDown} 家',
      ),
      SentimentFactor(
        key: 'extreme',
        label: '涨跌停极值',
        weight: .20,
        score: scores.extreme,
        reading: '涨停(估) ${reading.limitUp} · 跌停(估) ${reading.limitDown}',
        note: '按交易所涨跌幅规则与前收估算，涨停越多极值分越高',
      ),
      SentimentFactor(
        key: 'fund',
        label: '资金方向',
        weight: .25,
        score: scores.fund,
        reading: '主力净流入 ${fmtCompact(reading.totalMainNet)}',
        note:
            '占成交额 ${(scores.fundRatio * 100).toStringAsFixed(2)}% · '
            '成交 ${fmtCompact(reading.totalAmount)}',
      ),
    ];
  }

  static String _signed(double value) =>
      '${value >= 0 ? '+' : ''}${value.toStringAsFixed(1)}';

  /// 影响最大的因子，用于标注「主因」。
  static SentimentFactor _driverOf(List<SentimentFactor> factors) {
    var best = factors.first;
    for (final factor in factors.skip(1)) {
      if (factor.deviation.abs() > best.deviation.abs()) best = factor;
    }
    return best;
  }

  /// 驱动类型：单因子驱动、多因子共振或托累，避免笼统描述。
  static String driverTypeOf(List<SentimentFactor> factors, double temperature) {
    final positive = factors.where((f) => f.deviation >= 3).toList()
      ..sort((a, b) => b.deviation.compareTo(a.deviation));
    final negative = factors.where((f) => f.deviation <= -3).toList()
      ..sort((a, b) => a.deviation.compareTo(b.deviation));
    if (temperature >= 50) {
      if (positive.length >= 2) return '多因素共振';
      if (positive.isNotEmpty) return '${positive.first.label}驱动';
      return '多空均衡';
    }
    if (negative.length >= 2) return '多因素拖累';
    if (negative.isNotEmpty) return '${negative.first.label}拖累';
    return '多空均衡';
  }

  static List<String> _rootCausesOf(List<SentimentFactor> factors) {
    final sorted = [...factors]
      ..sort((a, b) => b.deviation.abs().compareTo(a.deviation.abs()));
    return sorted
        .map(
          (f) =>
              '${f.label}（权重 ${(f.weight * 100).round()}%）得 '
              '${f.score.toStringAsFixed(0)} 分，'
              '${f.deviation >= 0 ? '推升' : '拖累'}温度 '
              '${_signed(f.deviation)}：${f.note}',
        )
        .toList();
  }

  /// 因子之间的背离：温度与结构不一致时提示，避免只看总分。
  static List<String> _divergencesOf(
    SentimentReading reading,
    SentimentScores scores,
  ) {
    final list = <String>[];
    final breadth = scores.breadth;
    if (breadth >= 55 && scores.fund < 45) {
      list.add(
        '上涨家数占优，但主力资金净流出 '
        '${fmtCompact(reading.totalMainNet.abs())}'
        '（占成交额 ${(scores.fundRatio * 100).toStringAsFixed(2)}%），'
        '属于资金背离的普涨，持续性需观察资金是否回流。',
      );
    }
    if (breadth < 45 && reading.limitUp >= 20) {
      list.add(
        '涨停 ${reading.limitUp} 家但上涨家数不足一半，'
        '情绪集中在少数方向，赚钱效应扩散有限。',
      );
    }
    if (reading.avgChange > 0 && breadth < 50) {
      list.add('平均涨幅为正但上涨家数不足一半，权重股拉动指数，个股体感偏弱。');
    }
    if (reading.strongDown > reading.strongUp && breadth >= 50) {
      list.add(
        '上涨家数占优，但跌超 5% 家数（${reading.strongDown}）'
        '多于涨超 5% 家数（${reading.strongUp}），个股分化明显。',
      );
    }
    if (breadth >= 55 && reading.limitDown >= 10) {
      list.add('普涨中仍有 ${reading.limitDown} 家跌停，注意个股层面的闪崩风险。');
    }
    if (scores.extreme >= 65 && scores.fund < 45) {
      list.add('涨停数量推高极值分，但资金方向偏弱，属于情绪高、资金弱的组合，警惕次日回落。');
    }
    return list;
  }

  static String _conclusionOf({
    required SentimentScores scores,
    required String phase,
    required List<SentimentFactor> factors,
    required String driverType,
    required List<String> divergences,
  }) {
    final sorted = [...factors]
      ..sort((a, b) => b.deviation.abs().compareTo(a.deviation.abs()));
    final positives = sorted.where((f) => f.deviation >= 2).toList();
    final negatives = sorted.where((f) => f.deviation <= -2).toList();
    String detail(List<SentimentFactor> list) => list
        .take(2)
        .map((f) => '「${f.label}」${_signed(f.deviation)} 分')
        .join('、');

    final buffer = StringBuffer(
      '情绪温度 ${scores.temperature.toStringAsFixed(0)}（$phase）',
    );
    final delta = scores.temperature - 50;
    if (delta.abs() < 1) {
      buffer.write('，四因子接近中性，多空暂未形成明显方向');
    } else if (delta > 0) {
      buffer.write('，高于中性 ${delta.toStringAsFixed(1)} 分');
      buffer.write(
        positives.isEmpty ? '；无单一推升项' : '；推升项：${detail(positives)}',
      );
      buffer.write(
        negatives.isEmpty ? '，四因子全部同向。' : '；拖累项：${detail(negatives)}。',
      );
    } else {
      buffer.write('，低于中性 ${delta.abs().toStringAsFixed(1)} 分');
      buffer.write(
        negatives.isEmpty ? '；无单一拖累项' : '；拖累项：${detail(negatives)}',
      );
      buffer.write(
        positives.isEmpty ? '，四因子全部同向。' : '；支撑项：${detail(positives)}。',
      );
    }
    buffer.write('判定为$driverType。');
    if (divergences.isNotEmpty) {
      buffer.write('需注意：${divergences.first}');
    }
    return buffer.toString();
  }

  static MarketSentiment build(MarketOverview overview) {
    final reading = readingOf(overview);
    final scores = scoreOf(reading);
    final factors = factorsOf(reading, scores);
    final divergences = _divergencesOf(reading, scores);
    final phase = phaseOf(scores, reading);
    final driverType = driverTypeOf(factors, scores.temperature);
    final driver = _driverOf(factors);

    final emotions =
        overview.sectors
            .map((sector) => SectorEmotion(sector: sector, newsCount: 0))
            .toList()
          ..sort((a, b) => b.score.compareTo(a.score));

    return MarketSentiment(
      total: reading.total,
      tradable: reading.tradable,
      advance: reading.advance,
      decline: reading.decline,
      flat: reading.flat,
      limitUp: reading.limitUp,
      limitDown: reading.limitDown,
      strongUp: reading.strongUp,
      strongDown: reading.strongDown,
      avgChange: reading.avgChange,
      totalAmount: reading.totalAmount,
      totalMainNet: reading.totalMainNet,
      temperature: scores.temperature,
      breadthScore: scores.breadth,
      strengthScore: scores.strength,
      extremeScore: scores.extreme,
      fundScore: scores.fund,
      phase: phase,
      phaseHint: _phaseHint(phase),
      factors: factors,
      driver: driver.label,
      driverType: driverType,
      conclusion: _conclusionOf(
        scores: scores,
        phase: phase,
        factors: factors,
        driverType: driverType,
        divergences: divergences,
      ),
      rootCauses: _rootCausesOf(factors),
      divergences: divergences,
      hotSectors: emotions.take(6).toList(),
      coldSectors: emotions.reversed.take(4).toList(),
    );
  }

  /// 桌面端（file://）没有同源服务，复用已部署的线上聚合接口。
  static const String _remoteBase = 'https://37oldluswtsxugzbi2o.traesite.cn';

  static Uri _api(String path) {
    if (Uri.base.scheme == 'http' || Uri.base.scheme == 'https') {
      return Uri.base.resolve(path);
    }
    return Uri.parse('$_remoteBase$path');
  }

  /// 情绪走势采样点由服务端按全市场快照逐分钟聚合，这里统一计算温度与阶段。
  static Future<List<SentimentSnapshot>> fetchTrend() async {
    final uri = _api('/api/market/sentiment/trend');
    final response = await http.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('情绪走势接口返回 ${response.statusCode}');
    }
    return parseTrend(response.body);
  }

  static List<SentimentSnapshot> parseTrend(String body) {
    final root = jsonDecode(body) as Map<String, dynamic>;
    final rows = root['points'];
    if (rows is! List) return const [];
    final points = <SentimentSnapshot>[];
    for (final row in rows) {
      if (row is! Map<String, dynamic>) continue;
      final reading = SentimentReading.fromJson(row);
      if (reading.total <= 0) continue;
      points.add(SentimentSnapshot.from(reading));
    }
    points.sort((a, b) => a.time.compareTo(b.time));
    return points;
  }

  static String _phaseOf({
    required double temperature,
    required double breadth,
    required double avgChange,
    required int limitUp,
    required int limitDown,
  }) {
    // 冰点必须同时满足上涨家数极少，避免普涨日因零星跌停误判。
    if (breadth < 0.28 || (limitDown >= 30 && breadth < 0.40)) return '冰点';
    if (breadth < 0.45 && avgChange < 0) return '退潮';
    if (temperature >= 78 && limitUp >= 50) return '高潮';
    if (temperature >= 58) return '发酵';
    if (temperature >= 42) return '分歧';
    return '修复';
  }

  static String _phaseHint(String phase) {
    switch (phase) {
      case '冰点':
        return '下跌家数占优、跌停明显增多，情绪处于低位，谨慎追涨。';
      case '修复':
        return '跌多涨少但跌幅收敛，资金试探性回流，关注率先翻红的方向。';
      case '分歧':
        return '多空力量接近，指数与个股分化，主线需要资金与新闻共同验证。';
      case '发酵':
        return '上涨家数与资金同步改善，主线板块开始扩散，情绪处在加速阶段。';
      case '高潮':
        return '涨停家数集中、普涨明显，情绪偏热，注意高位分化风险。';
      case '退潮':
        return '上涨家数快速回落且均值为负，情绪正在退潮，控制仓位等待止跌。';
      default:
        return '情绪数据由当日真实行情聚合。';
    }
  }

  static String _sectorToken(String name) {
    var token = name;
    for (final suffix in const ['行业', '制造', '服务', '产业', '设备']) {
      if (token.length > 3 && token.endsWith(suffix)) {
        token = token.substring(0, token.length - suffix.length);
      }
    }
    return token;
  }

  // 全市场个股名称的前两字索引：把每条新闻的匹配从全量扫描降为常数级查表。
  static MarketOverview? _indexSource;
  static Map<String, List<MarketStock>> _nameIndex = const {};

  static void _ensureNameIndex(MarketOverview overview) {
    if (identical(_indexSource, overview)) return;
    final index = <String, List<MarketStock>>{};
    for (final stock in overview.stocks) {
      final name = stock.name;
      if (name.length < 2 || stock.price <= 0) continue;
      index.putIfAbsent(name.substring(0, 2), () => []).add(stock);
    }
    _indexSource = overview;
    _nameIndex = index;
  }

  /// 行业别名：快讯常用说法与板块标准名称的对应，仅作文本匹配。
  static const _sectorAliases = <String, List<String>>{
    '煤炭': ['煤矿', '焦煤', '焦炭', '炼焦'],
    '石油': ['原油', '油价', '油田', '天然气', '欧佩克', 'OPEC'],
    '电力': ['电价', '用电', '发电', '电网', '电厂'],
    '汽车': ['车企', '新能源车', '乘用车', '整车'],
    '医药': ['药品', '创新药', '集采', '疫苗'],
    '证券': ['券商'],
    '银行': ['银行业', '存款利率', '贷款利率'],
    '半导体': ['芯片', '晶圆', '存储器'],
    '房地产': ['楼市', '房价', '地产'],
    '钢铁': ['钢材', '铁矿石', '螺纹钢'],
    '有色': ['铜价', '铝价', '稀土', '黄金'],
    '酿酒': ['白酒', '茅台', '啤酒'],
    '军工': ['国防', '军费', '舰船'],
    '电子': ['消费电子', '面板', 'PCB'],
    '通信': ['5G', '6G', '光模块', '算力'],
    '农业': ['生猪', '猪价', '粮食'],
    '化工': ['化肥', '农药', '化品'],
    '机械': ['工程机械', '机器人'],
    '传媒': ['游戏', '影视', '短剧'],
    '计算机': ['软件', '人工智能', '大模型', '信创'],
  };

  /// 按行业板块名称与常见别名匹配文本，供新闻联动与利好利空分析共用。
  static List<MarketSector> matchSectors(MarketOverview overview, String text) {
    if (text.isEmpty) return const [];
    final sectors = <MarketSector>[];
    for (final sector in overview.sectors) {
      final token = _sectorToken(sector.name);
      if (token.length < 2) continue;
      final aliases = _sectorAliases[token] ?? const <String>[];
      if (text.contains(token) || aliases.any(text.contains)) {
        sectors.add(sector);
      }
    }
    sectors.sort((a, b) => b.changePercent.compareTo(a.changePercent));
    return sectors;
  }

  /// 按个股名称匹配文本，覆盖全市场股票，而非仅领涨或异动候选。
  static List<MarketStock> matchStocks(MarketOverview overview, String text) {
    if (text.isEmpty) return const [];
    _ensureNameIndex(overview);
    final found = <String, MarketStock>{};
    for (var i = 0; i + 2 <= text.length; i++) {
      final candidates = _nameIndex[text.substring(i, i + 2)];
      if (candidates == null) continue;
      for (final stock in candidates) {
        if (text.contains(stock.name)) found[stock.symbol] = stock;
      }
    }
    final stocks = found.values.toList()
      ..sort((a, b) => b.changePercent.compareTo(a.changePercent));
    return stocks;
  }

  /// 把快讯文本与行业板块、候选个股名称做匹配，形成"新闻 → 板块/个股"联动。
  static List<NewsLink> linkNews(
    MarketOverview overview,
    List<FlashNewsItem> news,
  ) {
    if (news.isEmpty) return const [];
    final links = <NewsLink>[];

    for (final item in news) {
      final text = '${item.title}${item.content}';
      if (text.isEmpty) continue;
      final sectors = matchSectors(overview, text);
      final stocks = matchStocks(overview, text);
      if (sectors.isEmpty && stocks.isEmpty) continue;
      links.add(
        NewsLink(
          news: item,
          sectors: sectors.take(3).toList(),
          stocks: stocks.take(4).toList(),
        ),
      );
    }

    links.sort((a, b) {
      final ai = a.news.important ? 1 : 0;
      final bi = b.news.important ? 1 : 0;
      if (ai != bi) return bi.compareTo(ai);
      final aWeight = a.sectors.length + a.stocks.length;
      final bWeight = b.sectors.length + b.stocks.length;
      if (aWeight != bWeight) return bWeight.compareTo(aWeight);
      return b.news.time.compareTo(a.news.time);
    });
    return links;
  }

  /// 新闻提及次数统计，用于"情绪聚焦板块"排行。
  static List<SectorEmotion> sectorHeat(
    MarketOverview overview,
    List<FlashNewsItem> news,
  ) {
    if (news.isEmpty) return const [];
    final counts = <String, int>{};
    for (final item in news) {
      final text = '${item.title}${item.content}';
      if (text.isEmpty) continue;
      for (final sector in overview.sectors) {
        final token = _sectorToken(sector.name);
        if (token.length < 2 || !text.contains(token)) continue;
        counts[sector.code] = (counts[sector.code] ?? 0) + 1;
      }
    }
    final result =
        overview.sectors
            .where((sector) => (counts[sector.code] ?? 0) > 0)
            .map(
              (sector) => SectorEmotion(
                sector: sector,
                newsCount: counts[sector.code] ?? 0,
              ),
            )
            .toList()
          ..sort((a, b) {
            final byCount = b.newsCount.compareTo(a.newsCount);
            if (byCount != 0) return byCount;
            return b.sector.changePercent.compareTo(a.sector.changePercent);
          });
    return result;
  }
}
