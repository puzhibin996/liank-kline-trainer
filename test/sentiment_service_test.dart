import 'package:flutter_test/flutter_test.dart';
import 'package:ktrain/services/live_market_service.dart';
import 'package:ktrain/services/sentiment_service.dart';

MarketStock _stock({
  required String symbol,
  required String code,
  required String name,
  required double price,
  required double pct,
  double amount = 100000000,
  double? mainNet = 0,
  double? previousClose,
}) {
  return MarketStock(
    symbol: symbol,
    code: code,
    name: name,
    price: price,
    changePercent: pct,
    amount: amount,
    turnoverRate: 1.2,
    mainNet: mainNet,
    mainNetPercent: 1.0,
    inactive: price <= 0 && amount <= 0,
    previousClose: previousClose,
  );
}

MarketSector _sector({
  required String code,
  required String name,
  required double pct,
  required String leaderSymbol,
  required String leaderCode,
  required String leaderName,
  required double leaderPct,
  double amount = 5000000000,
  double? netInflow = 100000000,
}) {
  return MarketSector(
    code: code,
    name: name,
    count: 50,
    changePercent: pct,
    amount: amount,
    leaderSymbol: leaderSymbol,
    leaderCode: leaderCode,
    leaderPercent: leaderPct,
    leaderPrice: 10,
    leaderName: leaderName,
    netInflow: netInflow,
    netInflowPercent: 2,
  );
}

MarketOverview _overview({
  required List<MarketStock> stocks,
  required List<MarketSector> sectors,
}) {
  return MarketOverview(
    asOf: DateTime(2026, 12, 14, 15, 0),
    updatedAt: DateTime(2026, 12, 14, 7, 0),
    source: '新浪财经 / 腾讯证券',
    stocks: stocks,
    sectors: sectors,
    stale: false,
  );
}

FlashNewsItem _news({required String title, bool important = false}) {
  return FlashNewsItem(
    id: title,
    time: DateTime(2026, 12, 14, 10, 30),
    title: title,
    content: '',
    source: '金十',
    important: important,
    url: '',
  );
}

void main() {
  test('涨跌停按交易所规则与前收估算', () {
    // 主板 10%：4.18 → 4.60
    expect(
      SentimentService.isLimitUp(
        _stock(
          symbol: 'sh600000',
          code: '600000',
          name: '浦发银行',
          price: 4.60,
          pct: 10.05,
        ),
      ),
      isTrue,
    );
    // 主板接近但未封板：10.00 → 10.99
    expect(
      SentimentService.isLimitUp(
        _stock(
          symbol: 'sh600001',
          code: '600001',
          name: '测试主板',
          price: 10.99,
          pct: 9.9,
        ),
      ),
      isFalse,
    );
    // 创业板 20%
    expect(
      SentimentService.isLimitUp(
        _stock(
          symbol: 'sz300001',
          code: '300001',
          name: '测试创业',
          price: 12.00,
          pct: 20.0,
        ),
      ),
      isTrue,
    );
    // 北交所 30%
    expect(
      SentimentService.isLimitUp(
        _stock(
          symbol: 'bj830799',
          code: '830799',
          name: '测试北交',
          price: 13.00,
          pct: 30.0,
        ),
      ),
      isTrue,
    );
    // ST 主板 5%
    expect(
      SentimentService.isLimitUp(
        _stock(
          symbol: 'sh600002',
          code: '600002',
          name: 'ST测试',
          price: 10.50,
          pct: 5.0,
        ),
      ),
      isTrue,
    );
    // 跌停
    expect(
      SentimentService.isLimitDown(
        _stock(
          symbol: 'sh600000',
          code: '600000',
          name: '浦发银行',
          price: 3.76,
          pct: -10.05,
        ),
      ),
      isTrue,
    );
  });

  test('情绪指标由真实涨跌家数与资金聚合', () {
    final overview = _overview(
      stocks: [
        _stock(
          symbol: 'sh600726',
          code: '600726',
          name: '华电能源',
          price: 4.60,
          pct: 10.05,
          mainNet: 180000000,
        ),
        _stock(
          symbol: 'sz300001',
          code: '300001',
          name: '测试创业',
          price: 12.00,
          pct: 20.0,
          mainNet: 90000000,
        ),
        _stock(
          symbol: 'sz000001',
          code: '000001',
          name: '平安银行',
          price: 11.00,
          pct: 2.5,
          mainNet: 30000000,
        ),
        _stock(
          symbol: 'sh600000',
          code: '600000',
          name: '浦发银行',
          price: 8.90,
          pct: -2.4,
          mainNet: -20000000,
        ),
        _stock(
          symbol: 'sh600009',
          code: '600009',
          name: '上海机场',
          price: 3.76,
          pct: -10.05,
          mainNet: -60000000,
        ),
        _stock(
          symbol: 'sh600010',
          code: '600010',
          name: '包钢股份',
          price: 0,
          pct: 0,
          amount: 0,
          mainNet: null,
        ),
      ],
      sectors: [
        _sector(
          code: 'new_dlhy',
          name: '电力行业',
          pct: 3.2,
          leaderSymbol: 'sh600726',
          leaderCode: '600726',
          leaderName: '华电能源',
          leaderPct: 10.05,
        ),
        _sector(
          code: 'new_yh',
          name: '银行',
          pct: -1.8,
          leaderSymbol: 'sz000001',
          leaderCode: '000001',
          leaderName: '平安银行',
          leaderPct: 2.5,
          netInflow: -300000000,
        ),
      ],
    );

    final sentiment = SentimentService.build(overview);
    expect(sentiment.total, 6);
    expect(sentiment.tradable, 5);
    expect(sentiment.advance, 3);
    expect(sentiment.decline, 2);
    expect(sentiment.flat, 1);
    expect(sentiment.limitUp, 2);
    expect(sentiment.limitDown, 1);
    expect(sentiment.strongUp, 2);
    expect(sentiment.strongDown, 1);
    expect(sentiment.temperature, inInclusiveRange(0, 100));
    expect(sentiment.phase, isNotEmpty);
    expect(sentiment.hotSectors.first.sector.name, '电力行业');
    expect(sentiment.coldSectors.first.sector.name, '银行');
  });

  test('全市场普跌时情绪温度明显低于普涨', () {
    List<MarketStock> build(double pct) => List.generate(
      20,
      (index) => _stock(
        symbol: 'sh6000$index',
        code: '60001$index',
        name: '测试$index',
        price: 10 * (1 + pct / 100),
        pct: pct,
      ),
    );

    final bull = SentimentService.build(
      _overview(
        stocks: build(3),
        sectors: [
          _sector(
            code: 'new_dlhy',
            name: '电力行业',
            pct: 3,
            leaderSymbol: 'sh60000',
            leaderCode: '600010',
            leaderName: '测试0',
            leaderPct: 3,
          ),
        ],
      ),
    );
    final bear = SentimentService.build(
      _overview(
        stocks: build(-3),
        sectors: [
          _sector(
            code: 'new_dlhy',
            name: '电力行业',
            pct: -3,
            leaderSymbol: 'sh60000',
            leaderCode: '600010',
            leaderName: '测试0',
            leaderPct: -3,
          ),
        ],
      ),
    );

    expect(bull.temperature, greaterThan(bear.temperature));
    expect(bear.phase, anyOf('冰点', '退潮'));
  });

  test('普涨日不会因为零星跌停被判为冰点', () {
    final stocks = <MarketStock>[
      for (var i = 0; i < 40; i++)
        _stock(
          symbol: 'sh6001$i',
          code: '60010$i',
          name: '上涨$i',
          price: 10.5,
          pct: 1.2,
        ),
      for (var i = 0; i < 6; i++)
        _stock(
          symbol: 'sz0002$i',
          code: '00020$i',
          name: '跌停$i',
          price: 9.0,
          pct: -10.0,
        ),
    ];
    final sentiment = SentimentService.build(
      _overview(
        stocks: stocks,
        sectors: [
          _sector(
            code: 'new_dlhy',
            name: '电力行业',
            pct: 1.2,
            leaderSymbol: 'sh60010',
            leaderCode: '600100',
            leaderName: '上涨0',
            leaderPct: 1.2,
          ),
        ],
      ),
    );

    expect(sentiment.advance, 40);
    expect(sentiment.decline, 6);
    expect(sentiment.limitDown, greaterThan(0));
    expect(sentiment.phase, isNot('冰点'));
  });

  test('新闻与板块、个股形成联动', () {
    final overview = _overview(
      stocks: [
        _stock(
          symbol: 'sh600726',
          code: '600726',
          name: '华电能源',
          price: 4.60,
          pct: 10.05,
        ),
        _stock(
          symbol: 'sz000001',
          code: '000001',
          name: '平安银行',
          price: 11.00,
          pct: 2.5,
        ),
      ],
      sectors: [
        _sector(
          code: 'new_dlhy',
          name: '电力行业',
          pct: 3.2,
          leaderSymbol: 'sh600726',
          leaderCode: '600726',
          leaderName: '华电能源',
          leaderPct: 10.05,
        ),
        _sector(
          code: 'new_yh',
          name: '银行',
          pct: -1.8,
          leaderSymbol: 'sz000001',
          leaderCode: '000001',
          leaderName: '平安银行',
          leaderPct: 2.5,
        ),
      ],
    );

    final links = SentimentService.linkNews(overview, [
      _news(title: '华电能源涨停，电力板块集体走强', important: true),
      _news(title: '今日天气晴好，与市场无关'),
    ]);

    expect(links, hasLength(1));
    expect(links.single.sectors.single.name, '电力行业');
    expect(links.single.stocks.single.name, '华电能源');
    expect(links.single.news.important, isTrue);
  });

  test('新闻聚焦板块按提及次数排序', () {    final overview = _overview(
      stocks: [
        _stock(
          symbol: 'sh600726',
          code: '600726',
          name: '华电能源',
          price: 4.60,
          pct: 10.05,
        ),
      ],
      sectors: [
        _sector(
          code: 'new_dlhy',
          name: '电力行业',
          pct: 3.2,
          leaderSymbol: 'sh600726',
          leaderCode: '600726',
          leaderName: '华电能源',
          leaderPct: 10.05,
        ),
        _sector(
          code: 'new_yh',
          name: '银行',
          pct: -1.8,
          leaderSymbol: 'sz000001',
          leaderCode: '000001',
          leaderName: '平安银行',
          leaderPct: 2.5,
        ),
      ],
    );

    final heat = SentimentService.sectorHeat(overview, [
      _news(title: '电力需求回升'),
      _news(title: '电力板块资金流入'),
      _news(title: '银行间利率小幅回落'),
    ]);

    expect(heat.first.sector.name, '电力行业');
    expect(heat.first.newsCount, 2);
    expect(heat.any((item) => item.sector.name == '银行'), isTrue);
  });

  test('情绪温度可拆成四个因子，贡献合计等于温度偏离', () {
    final sentiment = SentimentService.build(
      _overview(
        stocks: [
          for (var i = 0; i < 30; i++)
            _stock(
              symbol: 'sh6001$i',
              code: '60010$i',
              name: '上涨$i',
              price: 10.2,
              pct: 2,
              mainNet: 20000000,
            ),
          for (var i = 0; i < 10; i++)
            _stock(
              symbol: 'sz0002$i',
              code: '00020$i',
              name: '下跌$i',
              price: 9.8,
              pct: -2,
              mainNet: -10000000,
            ),
        ],
        sectors: [
          _sector(
            code: 'new_dlhy',
            name: '电力行业',
            pct: 2,
            leaderSymbol: 'sh60010',
            leaderCode: '600100',
            leaderName: '上涨0',
            leaderPct: 2,
          ),
        ],
      ),
    );

    expect(sentiment.factors, hasLength(4));
    expect(sentiment.factors.map((e) => e.key).toList(), [
      'breadth',
      'strength',
      'extreme',
      'fund',
    ]);
    final deviationSum = sentiment.factors.fold<double>(
      0,
      (sum, factor) => sum + factor.deviation,
    );
    expect(
      deviationSum,
      closeTo(sentiment.temperature - 50, 0.001),
    );
    expect(sentiment.driver, isNotEmpty);
    expect(sentiment.driverType, isNotEmpty);
    expect(sentiment.conclusion, contains('情绪温度'));
    expect(sentiment.rootCauses, hasLength(4));
    // 主因必须能在四因子里对上，且偏暖时给出高于中性的结论
    expect(
      sentiment.factors.any((factor) => factor.label == sentiment.driver),
      isTrue,
    );
    expect(sentiment.temperature, greaterThan(50));
    expect(sentiment.conclusion, contains('高于中性'));
  });

  test('普涨但主力资金净流出时给出资金背离提示', () {
    final sentiment = SentimentService.build(
      _overview(
        stocks: [
          for (var i = 0; i < 40; i++)
            _stock(
              symbol: 'sh6003$i',
              code: '60030$i',
              name: '普涨$i',
              price: 10.3,
              pct: 3,
              mainNet: -50000000,
            ),
          for (var i = 0; i < 5; i++)
            _stock(
              symbol: 'sz0004$i',
              code: '00040$i',
              name: '回落$i',
              price: 9.9,
              pct: -1,
              mainNet: -10000000,
            ),
        ],
        sectors: [
          _sector(
            code: 'new_dlhy',
            name: '电力行业',
            pct: 3,
            leaderSymbol: 'sh60030',
            leaderCode: '600300',
            leaderName: '普涨0',
            leaderPct: 3,
          ),
        ],
      ),
    );

    expect(sentiment.divergences, isNotEmpty);
    expect(sentiment.divergences.first, contains('资金背离'));
    expect(sentiment.conclusion, contains('资金背离'));
    expect(sentiment.fundScore, lessThan(50));
  });

  test('走势采样点还原出的温度与实时快照一致', () {
    final overview = _overview(
      stocks: [
        _stock(
          symbol: 'sh600726',
          code: '600726',
          name: '华电能源',
          price: 4.60,
          pct: 10.05,
          mainNet: 180000000,
        ),
        _stock(
          symbol: 'sz000001',
          code: '000001',
          name: '平安银行',
          price: 11.00,
          pct: -2.5,
          mainNet: -30000000,
        ),
        _stock(
          symbol: 'sh600010',
          code: '600010',
          name: '包钢股份',
          price: 0,
          pct: 0,
          amount: 0,
          mainNet: null,
        ),
      ],
      sectors: [
        _sector(
          code: 'new_dlhy',
          name: '电力行业',
          pct: 3.2,
          leaderSymbol: 'sh600726',
          leaderCode: '600726',
          leaderName: '华电能源',
          leaderPct: 10.05,
        ),
      ],
    );

    final live = SentimentService.build(overview);
    final reading = SentimentService.readingOf(overview);
    final snapshot = SentimentSnapshot.from(reading);

    expect(snapshot.temperature, closeTo(live.temperature, 0.0001));
    expect(snapshot.phase, live.phase);
    expect(snapshot.reading.advance, live.advance);
    expect(snapshot.reading.limitUp, live.limitUp);
    expect(snapshot.factors, hasLength(4));
    expect(snapshot.time, overview.asOf);
  });

  test('走势接口解析：空点与正常点', () {
    expect(SentimentService.parseTrend('{"points":[]}'), isEmpty);

    final points = SentimentService.parseTrend(
      '{"points":[{"t":"2026-12-14T10:30:00+08:00","total":10,"tradable":10,'
      '"advance":7,"decline":3,"flat":0,"limitUp":2,"limitDown":0,'
      '"strongUp":2,"strongDown":0,"amount":1000000000,'
      '"mainNet":50000000,"avgChange":1.2}]}',
    );

    expect(points, hasLength(1));
    expect(points.single.reading.advance, 7);
    expect(points.single.temperature, inInclusiveRange(0, 100));
    expect(points.single.time.hour, 10);
  });
}
