import 'live_market_service.dart';
import 'sentiment_service.dart';

/// 新闻方向：利好 / 利空 / 中性（含多空并存）。
enum NewsTone { bullish, bearish, neutral }

class _ThemeRule {
  const _ThemeRule({
    required this.keys,
    required this.positive,
    required this.negative,
    required this.reason,
  });

  final List<String> keys;
  final List<String> positive;
  final List<String> negative;
  final String reason;
}

/// 单条快讯的规则化多空分析结果。
class NewsAnalysis {
  const NewsAnalysis({
    required this.news,
    required this.tone,
    required this.score,
    required this.positiveHits,
    required this.negativeHits,
    required this.positiveSectors,
    required this.negativeSectors,
    required this.relatedSectors,
    required this.positiveStocks,
    required this.negativeStocks,
    required this.leaderStocks,
    required this.reasons,
    required this.headline,
    required this.conclusion,
    required this.marketCheck,
    required this.hasMarketData,
  });

  final FlashNewsItem news;
  final NewsTone tone;

  /// 多空强度，-100 到 100，由命中关键词加权得到。
  final int score;
  final List<String> positiveHits;
  final List<String> negativeHits;
  final List<MarketSector> positiveSectors;
  final List<MarketSector> negativeSectors;

  /// 文本涉及但方向不明确的板块。
  final List<MarketSector> relatedSectors;

  /// 新闻直接点名且方向一致的个股。
  final List<MarketStock> positiveStocks;
  final List<MarketStock> negativeStocks;

  /// 受影响板块的当日领涨股，仅作联动参考。
  final List<MarketStock> leaderStocks;
  final List<String> reasons;
  final String headline;
  final String conclusion;
  final String marketCheck;
  final bool hasMarketData;

  String get toneLabel => switch (tone) {
    NewsTone.bullish => '利好',
    NewsTone.bearish => '利空',
    NewsTone.neutral => '中性',
  };

  bool get mixed => positiveHits.isNotEmpty && negativeHits.isNotEmpty;

  bool get hasImpact =>
      positiveSectors.isNotEmpty ||
      negativeSectors.isNotEmpty ||
      positiveStocks.isNotEmpty ||
      negativeStocks.isNotEmpty;
}

/// 基于公开关键词规则的多空分析，不使用大模型，也不虚构数据。
class NewsAnalysisService {
  const NewsAnalysisService._();

  static const _positiveWords = <String, double>{
    '业绩预增': 3,
    '净利润增长': 3,
    '扭亏': 2,
    '中标': 2,
    '签约': 1.5,
    '合作协议': 1.5,
    '订单': 1,
    '回购': 2,
    '增持': 2,
    '获批': 2,
    '投产': 1.5,
    '扩产': 1.5,
    '降准': 3,
    '降息': 2.5,
    '补贴': 2,
    '涨价': 2,
    '提价': 2,
    '创新高': 1.5,
    '突破': 1,
    '需求旺盛': 2,
    '供不应求': 2,
    '政策支持': 2,
    '涨停': 1.5,
    '净流入': 1,
    '上调': 1.5,
    '复苏': 1.5,
    '增长': 1,
    '利好': 2,
    '满产': 1.5,
    '出口增长': 2,
    '新产品': 1,
    '买入': 1.5,
  };

  static const _negativeWords = <String, double>{
    '业绩预亏': 3,
    '亏损': 2.5,
    '减持': 2.5,
    '处罚': 2.5,
    '立案': 3,
    '退市': 3.5,
    '停产': 2.5,
    '诉讼': 2,
    '违约': 3,
    '召回': 2,
    '调查': 2,
    '制裁': 2.5,
    '加征关税': 3,
    '暴跌': 2.5,
    '商誉减值': 3,
    '下调': 1.5,
    '风险警示': 2.5,
    '净流出': 1,
    '违规': 2,
    '暂停': 1.5,
    '终止': 1.5,
    '破产': 3.5,
    '问询': 1.5,
    '需求疲软': 2,
    '跌停': 1.5,
    '价格下跌': 2,
    '毛利率下滑': 2.5,
    '警告': 1.5,
    '下滑': 2,
    '债务': 1.5,
  };

  static const _themes = <_ThemeRule>[
    _ThemeRule(
      keys: ['降准'],
      positive: ['银行', '证券', '保险', '房地产'],
      negative: [],
      reason: '降准释放流动性，金融与地产链对流动性最敏感。',
    ),
    _ThemeRule(
      keys: ['降息'],
      positive: ['证券', '保险', '房地产'],
      negative: [],
      reason: '利率下行改善估值水平并降低融资成本。',
    ),
    _ThemeRule(
      keys: ['加息'],
      positive: [],
      negative: ['证券', '房地产'],
      reason: '利率上行压制估值，并抬升融资成本。',
    ),
    _ThemeRule(
      keys: ['集采'],
      positive: [],
      negative: ['医药', '医疗'],
      reason: '集中采购通常压缩产品价格与利润空间。',
    ),
    _ThemeRule(
      keys: ['加征关税', '制裁'],
      positive: [],
      negative: ['电子', '汽车', '纺织'],
      reason: '贸易摩擦抬升出口成本，出口链短期承压。',
    ),
  ];

  static Map<String, NewsAnalysis> analyzeAll(
    List<FlashNewsItem> news,
    MarketOverview? overview,
  ) {
    return {for (final item in news) item.id: analyze(item, overview)};
  }

  /// 轻量预筛：消息里出现多空关键词才进入完整分析，避免全天数百条快讯逐条匹配全市场。
  static bool looksDirectional(String text) {
    if (text.isEmpty) return false;
    for (final word in _positiveWords.keys) {
      if (text.contains(word)) return true;
    }
    for (final word in _negativeWords.keys) {
      if (text.contains(word)) return true;
    }
    return false;
  }

  static NewsAnalysis analyze(FlashNewsItem news, MarketOverview? overview) {
    final text = '${news.title} ${news.content}';
    final positiveHits = <String>[];
    final negativeHits = <String>[];
    var positiveScore = 0.0;
    var negativeScore = 0.0;

    _positiveWords.forEach((word, weight) {
      if (text.contains(word)) {
        positiveHits.add(word);
        positiveScore += weight;
      }
    });
    _negativeWords.forEach((word, weight) {
      if (text.contains(word)) {
        negativeHits.add(word);
        negativeScore += weight;
      }
    });

    final reasons = <String>[];
    final matched = overview == null
        ? const <MarketSector>[]
        : SentimentService.matchSectors(overview, text);
    final namedStocks = overview == null
        ? const <MarketStock>[]
        : SentimentService.matchStocks(overview, text);

    // 行业性停产/减产/限产属于供给收缩，通常推升价格，对上游板块偏利好；
    // 若新闻点名具体公司，则仍按该公司自身经营风险处理。
    final supplyCut =
        namedStocks.isEmpty &&
        RegExp('停产|减产|限产|检修|供应紧张|供给收缩').hasMatch(text) &&
        RegExp('矿山|产能|煤矿|产量|供应|供给|行业|原油|欧佩克|OPEC|钢铁|煤炭').hasMatch(text);
    if (supplyCut) {
      for (final word in const ['停产', '减产', '限产', '暂停']) {
        if (negativeHits.remove(word)) {
          negativeScore -= _negativeWords[word] ?? 0;
        }
      }
      positiveHits.add('供给收缩');
      positiveScore += 2.5;
      reasons.add('行业性停产/减产属于供给收缩，通常推升相关产品价格，对上游资源板块偏利好。');
    }

    final raw = positiveScore - negativeScore;
    final score = (raw * 12).clamp(-100, 100).round();
    final tone = switch (raw) {
      >= 1 => NewsTone.bullish,
      <= -1 => NewsTone.bearish,
      _ => NewsTone.neutral,
    };

    final positiveSectors = <MarketSector>[];
    final negativeSectors = <MarketSector>[];
    if (tone == NewsTone.bullish) positiveSectors.addAll(matched);
    if (tone == NewsTone.bearish) negativeSectors.addAll(matched);

    if (overview != null) {
      for (final rule in _themes) {
        if (!rule.keys.any(text.contains)) continue;
        reasons.add(rule.reason);
        for (final sector in overview.sectors) {
          if (rule.positive.any(sector.name.contains) &&
              !positiveSectors.contains(sector)) {
            positiveSectors.add(sector);
          }
          if (rule.negative.any(sector.name.contains) &&
              !negativeSectors.contains(sector)) {
            negativeSectors.add(sector);
          }
        }
      }
    }

    if (positiveHits.isNotEmpty) {
      reasons.insert(0, '命中积极表述：${positiveHits.take(5).join('、')}。');
    }
    if (negativeHits.isNotEmpty) {
      reasons.insert(
        positiveHits.isEmpty ? 0 : 1,
        '命中风险表述：${negativeHits.take(5).join('、')}。',
      );
    }
    if (matched.isNotEmpty) {
      reasons.add('正文直接提及板块：${matched.take(4).map((e) => e.name).join('、')}。');
    }
    if (namedStocks.isNotEmpty) {
      reasons.add(
        '正文点名个股：${namedStocks.take(4).map((e) => e.name).join('、')}。',
      );
    }

    final related = matched
        .where(
          (s) => !positiveSectors.contains(s) && !negativeSectors.contains(s),
        )
        .toList();

    final bySymbol = overview == null
        ? const <String, MarketStock>{}
        : {for (final s in overview.stocks) s.symbol: s};
    final leaderStocks = <MarketStock>[];
    for (final sector in [...positiveSectors, ...negativeSectors]) {
      final leader = bySymbol[sector.leaderSymbol];
      if (leader != null && !leaderStocks.contains(leader)) {
        leaderStocks.add(leader);
      }
    }

    final positiveStocks = tone == NewsTone.bullish
        ? namedStocks.take(6).toList()
        : const <MarketStock>[];
    final negativeStocks = tone == NewsTone.bearish
        ? namedStocks.take(6).toList()
        : const <MarketStock>[];

    final headline = _headline(
      tone: tone,
      positiveSectors: positiveSectors,
      negativeSectors: negativeSectors,
      related: related,
      namedStocks: namedStocks,
    );
    final marketCheck = _marketCheck(
      tone: tone,
      positiveSectors: positiveSectors,
      negativeSectors: negativeSectors,
      namedStocks: namedStocks,
      hasMarketData: overview != null,
    );
    final conclusion = _conclusion(
      tone: tone,
      score: score,
      positiveSectors: positiveSectors,
      negativeSectors: negativeSectors,
      related: related,
      positiveStocks: positiveStocks,
      negativeStocks: negativeStocks,
      leaderStocks: leaderStocks,
      marketCheck: marketCheck,
      hasMarketData: overview != null,
      mixed: positiveHits.isNotEmpty && negativeHits.isNotEmpty,
    );

    return NewsAnalysis(
      news: news,
      tone: tone,
      score: score,
      positiveHits: positiveHits,
      negativeHits: negativeHits,
      positiveSectors: positiveSectors.take(6).toList(),
      negativeSectors: negativeSectors.take(6).toList(),
      relatedSectors: related.take(6).toList(),
      positiveStocks: positiveStocks,
      negativeStocks: negativeStocks,
      leaderStocks: leaderStocks.take(6).toList(),
      reasons: reasons,
      headline: headline,
      conclusion: conclusion,
      marketCheck: marketCheck,
      hasMarketData: overview != null,
    );
  }

  static String _headline({
    required NewsTone tone,
    required List<MarketSector> positiveSectors,
    required List<MarketSector> negativeSectors,
    required List<MarketSector> related,
    required List<MarketStock> namedStocks,
  }) {
    String sectors(List<MarketSector> list) =>
        list.take(2).map((e) => e.name).join('、');
    switch (tone) {
      case NewsTone.bullish:
        if (positiveSectors.isEmpty && namedStocks.isEmpty) {
          return '偏利好，但未指向具体板块，先按情绪面消息观察。';
        }
        final target = positiveSectors.isEmpty
            ? '新闻点名个股'
            : '${sectors(positiveSectors)}${positiveSectors.length > 2 ? ' 等' : ''}';
        return '偏利好：$target 有望受益，关注量能与领涨股持续性。';
      case NewsTone.bearish:
        if (negativeSectors.isEmpty && namedStocks.isEmpty) {
          return '偏利空，但未指向具体板块，注意情绪面扰动。';
        }
        final target = negativeSectors.isEmpty
            ? '新闻点名个股'
            : '${sectors(negativeSectors)}${negativeSectors.length > 2 ? ' 等' : ''}';
        return '偏利空：$target 短期承压，回避追高并等待风险释放。';
      case NewsTone.neutral:
        if (related.isNotEmpty) {
          return '方向中性：涉及 ${sectors(related)}，需等待资金与后续消息确认。';
        }
        return '方向中性：未识别明确多空信号，按一般资讯参考。';
    }
  }

  static String _marketCheck({
    required NewsTone tone,
    required List<MarketSector> positiveSectors,
    required List<MarketSector> negativeSectors,
    required List<MarketStock> namedStocks,
    required bool hasMarketData,
  }) {
    if (!hasMarketData) return '行情数据尚未加载，暂不做当日涨跌验证。';
    final sector = switch (tone) {
      NewsTone.bullish =>
        positiveSectors.isEmpty ? null : positiveSectors.first,
      NewsTone.bearish =>
        negativeSectors.isEmpty ? null : negativeSectors.first,
      NewsTone.neutral => null,
    };
    if (sector == null) {
      if (namedStocks.isEmpty) return '未匹配到可验证的板块或个股行情。';
      final stock = namedStocks.first;
      return '新闻点名的 ${stock.name} 当日 ${stock.changePercent.toStringAsFixed(2)}%，仅作联动参考。';
    }
    final pct = sector.changePercent;
    final sameDirection = switch (tone) {
      NewsTone.bullish => pct > 0,
      NewsTone.bearish => pct < 0,
      NewsTone.neutral => false,
    };
    final base =
        '当日 ${sector.name} ${pct >= 0 ? '+' : ''}${pct.toStringAsFixed(2)}%，'
        '领涨股 ${sector.leaderName} ${sector.leaderPercent.toStringAsFixed(2)}%。';
    if (tone == NewsTone.neutral) return '$base方向不明，观察后续资金是否跟随。';
    return sameDirection
        ? '$base板块走势与消息方向一致，说明情绪已被资金部分定价。'
        : '$base板块走势与消息方向背离，可能存在滞后或提前定价，需等待二次确认。';
  }

  static String _conclusion({
    required NewsTone tone,
    required int score,
    required List<MarketSector> positiveSectors,
    required List<MarketSector> negativeSectors,
    required List<MarketSector> related,
    required List<MarketStock> positiveStocks,
    required List<MarketStock> negativeStocks,
    required List<MarketStock> leaderStocks,
    required String marketCheck,
    required bool hasMarketData,
    required bool mixed,
  }) {
    final buffer = StringBuffer();
    buffer.writeln(
      '【方向】${switch (tone) {
        NewsTone.bullish => '偏利好',
        NewsTone.bearish => '偏利空',
        NewsTone.neutral => '中性',
      }}（多空强度 $score，范围 -100 到 100，由关键词加权得到）。',
    );
    if (mixed) {
      buffer.writeln('【多空并存】正文同时出现积极与风险表述，方向判断置信度下降，建议以资金验证为准。');
    }
    if (positiveSectors.isNotEmpty) {
      buffer.writeln('【利好板块】${positiveSectors.map((e) => e.name).join('、')}。');
    }
    if (negativeSectors.isNotEmpty) {
      buffer.writeln('【利空板块】${negativeSectors.map((e) => e.name).join('、')}。');
    }
    if (positiveStocks.isNotEmpty) {
      buffer.writeln(
        '【利好个股】新闻点名：${positiveStocks.map((e) => e.name).join('、')}。',
      );
    }
    if (negativeStocks.isNotEmpty) {
      buffer.writeln(
        '【利空个股】新闻点名：${negativeStocks.map((e) => e.name).join('、')}。',
      );
    }
    if (leaderStocks.isNotEmpty) {
      buffer.writeln(
        '【联动参考】受影响板块当日领涨股：${leaderStocks.take(4).map((e) => e.name).join('、')}（未被新闻点名，仅作板块联动观察）。',
      );
    }
    if (related.isNotEmpty) {
      buffer.writeln('【相关但方向不明】${related.map((e) => e.name).join('、')}。');
    }
    buffer.writeln('【行情验证】$marketCheck');
    if (!hasMarketData) {
      buffer.writeln('【数据说明】当前未加载全市场行情，板块与个股映射暂不可用。');
    }
    buffer.write('【风险提示】本结论由公开关键词规则与当日行情自动生成，可能误读语境，仅供参考，不构成投资建议。');
    return buffer.toString();
  }
}
