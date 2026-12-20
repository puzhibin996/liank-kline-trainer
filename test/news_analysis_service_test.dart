import 'package:flutter_test/flutter_test.dart';
import 'package:ktrain/services/live_market_service.dart';
import 'package:ktrain/services/news_analysis_service.dart';

MarketStock _stock({
  required String symbol,
  required String code,
  required String name,
  required double pct,
}) {
  return MarketStock(
    symbol: symbol,
    code: code,
    name: name,
    price: 12.34,
    changePercent: pct,
    amount: 500000000,
    turnoverRate: 2,
    mainNet: 10000000,
    mainNetPercent: 2,
    inactive: false,
  );
}

MarketSector _sector({
  required String code,
  required String name,
  required double pct,
  required String leaderSymbol,
  required String leaderName,
  required double leaderPct,
}) {
  return MarketSector(
    code: code,
    name: name,
    count: 60,
    changePercent: pct,
    amount: 10000000000,
    leaderSymbol: leaderSymbol,
    leaderCode: leaderSymbol.substring(2),
    leaderPercent: leaderPct,
    leaderPrice: 12.34,
    leaderName: leaderName,
    netInflow: 200000000,
    netInflowPercent: 2,
  );
}

MarketOverview _overview() {
  return MarketOverview(
    asOf: DateTime(2026, 12, 14, 15, 0),
    updatedAt: DateTime(2026, 12, 14, 7, 0),
    source: '新浪财经 / 腾讯证券',
    stocks: [
      _stock(symbol: 'sh600726', code: '600726', name: '华电能源', pct: 10.05),
      _stock(symbol: 'sz000001', code: '000001', name: '平安银行', pct: 2.5),
      _stock(symbol: 'sh600028', code: '600028', name: '中国石化', pct: -1.2),
      _stock(symbol: 'sh601088', code: '601088', name: '中国神华', pct: 1.4),
      _stock(symbol: 'sz300587', code: '300587', name: '天铁科技', pct: 3.6),
    ],
    sectors: [
      _sector(
        code: 'new_dlhy',
        name: '电力行业',
        pct: 2.48,
        leaderSymbol: 'sh600726',
        leaderName: '华电能源',
        leaderPct: 10.05,
      ),
      _sector(
        code: 'new_yh',
        name: '银行',
        pct: 0.8,
        leaderSymbol: 'sz000001',
        leaderName: '平安银行',
        leaderPct: 2.5,
      ),
      _sector(
        code: 'new_syhy',
        name: '石油行业',
        pct: -0.71,
        leaderSymbol: 'sh600028',
        leaderName: '中国石化',
        leaderPct: -1.2,
      ),
      _sector(
        code: 'new_mthy',
        name: '煤炭行业',
        pct: 1.4,
        leaderSymbol: 'sh601088',
        leaderName: '中国神华',
        leaderPct: 1.4,
      ),
    ],
    stale: false,
  );
}

FlashNewsItem _news(String title) {
  return FlashNewsItem(
    id: title,
    time: DateTime(2026, 12, 14, 10, 30),
    title: title,
    content: '',
    source: '金十',
    important: false,
    url: '',
  );
}

void main() {
  test('中标与订单类快讯判为利好并映射板块个股', () {
    final analysis = NewsAnalysisService.analyze(
      _news('华电能源中标大额订单，电力行业需求旺盛'),
      _overview(),
    );

    expect(analysis.tone, NewsTone.bullish);
    expect(analysis.toneLabel, '利好');
    expect(analysis.score, greaterThan(0));
    expect(analysis.positiveSectors.map((e) => e.name), contains('电力行业'));
    expect(analysis.positiveStocks.map((e) => e.name), contains('华电能源'));
    expect(analysis.headline, contains('利好'));
    expect(analysis.conclusion, contains('【利好板块】'));
    expect(analysis.conclusion, contains('【利好个股】'));
    expect(analysis.marketCheck, contains('一致'));
    expect(analysis.leaderStocks.map((e) => e.name), contains('华电能源'));
  });

  test('减持立案类快讯判为利空并给出承压结论', () {
    final analysis = NewsAnalysisService.analyze(
      _news('中国石化遭大股东减持，石油行业毛利率下滑'),
      _overview(),
    );

    expect(analysis.tone, NewsTone.bearish);
    expect(analysis.negativeSectors.map((e) => e.name), contains('石油行业'));
    expect(analysis.negativeStocks.map((e) => e.name), contains('中国石化'));
    expect(analysis.headline, contains('利空'));
    expect(analysis.conclusion, contains('【利空板块】'));
    expect(analysis.conclusion, contains('风险提示'));
    expect(analysis.marketCheck, contains('一致'));
  });

  test('无关键词快讯判为中性', () {
    final analysis = NewsAnalysisService.analyze(
      _news('今日天气晴好，与市场无关'),
      _overview(),
    );

    expect(analysis.tone, NewsTone.neutral);
    expect(analysis.score, 0);
    expect(analysis.hasImpact, isFalse);
    expect(analysis.headline, contains('中性'));
  });

  test('降准主题规则映射金融板块', () {
    final analysis = NewsAnalysisService.analyze(
      _news('央行宣布降准 0.5 个百分点，释放长期流动性'),
      _overview(),
    );

    expect(analysis.tone, NewsTone.bullish);
    expect(analysis.positiveSectors.map((e) => e.name), contains('银行'));
    expect(analysis.reasons.any((r) => r.contains('降准释放流动性')), isTrue);
  });

  test('行情缺失时保留文本判断并说明数据缺失', () {
    final analysis = NewsAnalysisService.analyze(_news('某公司获得大额订单'), null);

    expect(analysis.tone, NewsTone.bullish);
    expect(analysis.hasMarketData, isFalse);
    expect(analysis.positiveSectors, isEmpty);
    expect(analysis.marketCheck, contains('尚未加载'));
    expect(analysis.conclusion, contains('数据说明'));
  });

  test('多空并存的快讯会提示置信度下降', () {
    final analysis = NewsAnalysisService.analyze(
      _news('华电能源订单增长，但股东减持计划同步推进'),
      _overview(),
    );

    expect(analysis.mixed, isTrue);
    expect(analysis.conclusion, contains('多空并存'));
  });

  test('行业性停产按供给收缩判为利好并映射煤炭板块', () {
    final analysis = NewsAnalysisService.analyze(
      _news('山西炼焦煤矿山停产39座 产能共计3560万吨'),
      _overview(),
    );

    expect(analysis.tone, NewsTone.bullish);
    expect(analysis.positiveSectors.map((e) => e.name), contains('煤炭行业'));
    expect(analysis.reasons.any((r) => r.contains('供给收缩')), isTrue);
  });

  test('点名公司的停产仍按该公司经营风险判为利空', () {
    final analysis = NewsAnalysisService.analyze(
      _news('中国石化部分装置停产，产能利用率下滑'),
      _overview(),
    );

    expect(analysis.tone, NewsTone.bearish);
    expect(analysis.negativeStocks.map((e) => e.name), contains('中国石化'));
  });

  test('别名映射：原油价格新闻可关联石油行业', () {
    final analysis = NewsAnalysisService.analyze(
      _news('欧佩克宣布减产，原油价格大幅上涨'),
      _overview(),
    );

    expect(analysis.tone, NewsTone.bullish);
    expect(analysis.positiveSectors.map((e) => e.name), contains('石油行业'));
  });

  test('非领涨个股同样能被点名映射', () {
    final analysis = NewsAnalysisService.analyze(
      _news('天铁科技：重点推进固态电池材料开发，签署合作协议'),
      _overview(),
    );

    expect(analysis.tone, NewsTone.bullish);
    expect(analysis.positiveStocks.map((e) => e.name), contains('天铁科技'));
    expect(analysis.conclusion, contains('天铁科技'));
  });
}
