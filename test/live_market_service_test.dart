import 'package:flutter_test/flutter_test.dart';
import 'package:ktrain/data/mock_market.dart';
import 'package:ktrain/services/live_market_service.dart';

void main() {
  test('解析腾讯最新一日 K 线及前收涨幅', () {
    final instrument = MockMarket.instruments.firstWhere((e) => e.code == '600519');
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
}
