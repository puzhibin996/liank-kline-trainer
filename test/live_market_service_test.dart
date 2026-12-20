import 'package:flutter_test/flutter_test.dart';
import 'package:ktrain/data/mock_market.dart';
import 'package:ktrain/models/models.dart';
import 'package:ktrain/services/live_market_service.dart';

void main() {
  test('解析腾讯最新一日 K 线及前收涨幅', () {
    final instrument = MockMarket.instruments.firstWhere(
      (e) => e.code == '600519',
    );
    final quote = LiveMarketService.parseDaily(instrument, '''
      {"code":0,"data":{"sh600519":{"qfqday":[
        ["2026-12-10","1520.00","1525.52","1533.00","1510.80","28976"],
        ["2026-12-11","1538.68","1542.00","1550.00","1510.60","49685"]
      ]}}}
    ''');

    expect(quote.bars, hasLength(2));
    expect(quote.latest.date, DateTime(2026, 12, 11));
    expect(quote.latest.open, 1538.68);
    expect(quote.latest.high, 1550);
    expect(quote.latest.low, 1510.6);
    expect(quote.latest.close, 1542);
    expect(quote.latest.volume, 49685);
    expect(quote.changePct, closeTo(1542 / 1525.52 - 1, 0.000001));
  });

  test('解析金十快讯、提取标题并清洗网页标签', () {
    final items = LiveMarketService.parseFlash('''
      var newest = [{
        "id":"20261211152906003800",
        "time":"2026-12-11 15:29:06",
        "important":1,
        "data":{
          "title":"",
          "source":"测试来源",
          "content":"【央行开展公开市场操作】今日开展逆回购操作。<br/>维护流动性合理充裕。",
          "source_link":""
        }
      }];
    ''');

    expect(items, hasLength(1));
    expect(items.single.title, '央行开展公开市场操作');
    expect(items.single.content, '【央行开展公开市场操作】今日开展逆回购操作。\n维护流动性合理充裕。');
    expect(items.single.source, '测试来源');
    expect(items.single.important, isTrue);
    expect(items.single.time, DateTime(2026, 12, 11, 15, 29, 6));
  });

  test('解析聚合代理返回的规范化快讯', () {
    final items = LiveMarketService.parseFlashPayload('''
      {"updatedAt":"2026-12-11T16:10:00+08:00","stale":false,
       "sources":[{"id":"jin10","ok":true,"count":1}],
       "items":[{"id":"jin10-1","time":"2026-12-11T16:09:00+08:00",
         "title":"两市成交额突破万亿","content":"沪深两市成交额突破1万亿元。",
         "source":"金十数据","important":true,"url":""}]}
    ''');

    expect(items, hasLength(1));
    expect(items.single.id, 'jin10-1');
    expect(items.single.title, '两市成交额突破万亿');
    expect(items.single.source, '金十数据');
    expect(items.single.important, isTrue);
    expect(items.single.time.toUtc(), DateTime.utc(2026, 12, 11, 8, 9));
  });

  test('解析全市场个股、行业龙头和主力资金快照', () {
    final market = LiveMarketService.parseMarketOverview('''
      {"asOf":"2026-12-14T12:05:00+08:00",
       "updatedAt":"2026-12-14T04:05:01Z","source":"新浪财经 / 腾讯证券",
       "stocks":[{"symbol":"sz002594","code":"002594","name":"比亚迪",
         "price":77.67,"changePercent":5.88,"amount":4739580000,
         "turnoverRate":1.7594,"mainNet":1313699047.2,"mainNetPercent":27.7176,
         "inactive":false}],
       "sectors":[{"code":"new_qczz","name":"汽车制造","count":100,
         "changePercent":2.9874,"amount":13000000000,"leaderSymbol":"sz002594",
         "leaderCode":"002594","leaderPercent":5.88,"leaderPrice":77.67,
         "leaderName":"比亚迪","netInflow":3312381538.35,"netInflowPercent":11.2762}]}
    ''');

    expect(market.stocks, hasLength(1));
    expect(market.sectors, hasLength(1));
    expect(market.stocks.single.mainNet, 1313699047.2);
    expect(market.stocks.single.changePercent, 5.88);
    expect(market.sectors.single.leaderName, '比亚迪');
    expect(market.sectors.single.netInflow, 3312381538.35);
    expect(market.asOf?.toUtc(), DateTime.utc(2026, 12, 14, 4, 5));
  });

  test('解析板块全量成分股及当日 OHLC 数据', () {
    final result = LiveMarketService.parseSectorStocks('''
      {"asOf":"2026-12-14T12:05:00+08:00","source":"新浪财经 / 腾讯证券",
       "sector":{"code":"new_blhy","name":"玻璃行业","count":19,
         "changePercent":-0.0942,"amount":3390638848,"leaderSymbol":"sz002623",
         "leaderCode":"002623","leaderPercent":6.588,"leaderPrice":21.68,
         "leaderName":"亚玛顿","netInflow":null,"netInflowPercent":null},
       "stocks":[{"symbol":"sz002623","code":"002623","name":"亚玛顿",
         "price":21.68,"changePercent":6.588,"change":1.34,"previousClose":20.34,
         "open":20.1,"high":22.37,"low":20.03,"volume":22685267,
         "amount":490146920,"turnoverRate":11.7762,"marketCap":4185595281.84,
         "floatMarketCap":4176351471.84,"tickTime":"11:30:00",
         "mainNet":56143559.88,"mainNetPercent":11.4544,"inactive":false}]}
    ''');

    expect(result.total, 1);
    expect(result.sector.count, 19);
    expect(result.stocks.single.open, 20.1);
    expect(result.stocks.single.high, 22.37);
    expect(result.stocks.single.mainNet, 56143559.88);
    expect(result.stocks.single.tickTime, '11:30:00');
  });

  test('北交所标的日 K 使用 bj 代码前缀', () {
    const instrument = Instrument(
      code: '920906',
      name: '测试北交所标的',
      sector: '测试板块',
      basePrice: 15.11,
    );
    final quote = LiveMarketService.parseDaily(instrument, '''
      {"code":0,"data":{"bj920906":{"day":[
        ["2026-12-11","12.60","12.59","12.80","12.40","10000"],
        ["2026-12-14","12.69","15.11","15.11","12.59","3985669"]
      ]}}}
    ''');

    expect(quote.latest.close, 15.11);
    expect(quote.changePct, closeTo(15.11 / 12.59 - 1, 0.000001));
  });
}
