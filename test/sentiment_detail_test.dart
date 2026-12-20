import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ktrain/screens/sentiment_detail_screen.dart';
import 'package:ktrain/services/live_market_service.dart';
import 'package:ktrain/services/sentiment_service.dart';

MarketStock _stock(String code, String name, double pct, {double mainNet = 0}) {
  final price = 10 * (1 + pct / 100);
  return MarketStock(
    symbol: code.startsWith('6') ? 'sh$code' : 'sz$code',
    code: code,
    name: name,
    price: price,
    changePercent: pct,
    amount: 100000000,
    turnoverRate: 1.2,
    mainNet: mainNet,
    mainNetPercent: 1,
    inactive: false,
  );
}

MarketSector _sector(String code, String name, double pct, String leader) =>
    MarketSector(
      code: code,
      name: name,
      count: 20,
      changePercent: pct,
      amount: 5000000000,
      leaderSymbol: 'sh600726',
      leaderCode: '600726',
      leaderPercent: pct + 4,
      leaderPrice: 4.6,
      leaderName: leader,
      netInflow: 100000000,
      netInflowPercent: 2,
    );

SentimentSnapshot _point(int minute, int advance, int decline, double avg) {
  final reading = SentimentReading(
    time: DateTime(2026, 12, 14, 10, minute),
    total: advance + decline,
    tradable: advance + decline,
    advance: advance,
    decline: decline,
    flat: 0,
    limitUp: advance ~/ 20,
    limitDown: decline ~/ 20,
    strongUp: advance ~/ 5,
    strongDown: decline ~/ 5,
    avgChange: avg,
    totalAmount: 1200000000000,
    totalMainNet: 20000000000,
  );
  return SentimentSnapshot.from(reading);
}

void main() {
  testWidgets('情绪根因页展示归因、结论与走势', (tester) async {
    tester.view.physicalSize = const Size(430, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final overview = MarketOverview(
      asOf: DateTime(2026, 12, 14, 15, 0),
      updatedAt: DateTime(2026, 12, 14, 15, 0),
      source: '新浪财经 / 腾讯证券',
      stocks: [
        for (var i = 0; i < 30; i++)
          _stock('60010$i', '上涨$i', 2.4, mainNet: 30000000),
        for (var i = 0; i < 8; i++)
          _stock('00020$i', '下跌$i', -1.8, mainNet: -20000000),
      ],
      sectors: [
        _sector('new_dlhy', '电力行业', 3.1, '华电能源'),
        _sector('new_yh', '银行', -1.2, '平安银行'),
      ],
      stale: false,
    );
    final sentiment = SentimentService.build(overview);
    final trend = [
      _point(5, 1200, 3600, -1.2),
      _point(15, 2600, 2400, 0.3),
      _point(30, 3600, 1600, 0.9),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: SentimentDetailScreen(sentiment: sentiment, trend: trend),
      ),
    );

    expect(find.text('温度归因（相对中性 50 分）'), findsOneWidget);
    expect(find.text('结论'), findsOneWidget);
    expect(find.text('根因清单'), findsOneWidget);
    expect(find.text('背离与风险'), findsOneWidget);
    expect(find.text('情绪温度走势'), findsOneWidget);
    expect(find.textContaining('较上一采样（10:15）'), findsOneWidget);
    expect(find.textContaining('较首次采样（10:05）'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('走势采样不足时提示采样中', (tester) async {
    tester.view.physicalSize = const Size(430, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final overview = MarketOverview(
      asOf: DateTime(2026, 12, 14, 15, 0),
      updatedAt: DateTime(2026, 12, 14, 15, 0),
      source: '新浪财经 / 腾讯证券',
      stocks: [_stock('600100', '测试股份', 1.2)],
      sectors: [_sector('new_dlhy', '电力行业', 1.5, '华电能源')],
      stale: false,
    );
    final sentiment = SentimentService.build(overview);

    await tester.pumpWidget(
      MaterialApp(
        home: SentimentDetailScreen(sentiment: sentiment, trend: const []),
      ),
    );

    expect(find.textContaining('走势采样尚未开始'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('桌面情绪根因页使用双列且完整展示走势', (tester) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final overview = MarketOverview(
      asOf: DateTime(2026, 12, 14, 15, 0),
      updatedAt: DateTime(2026, 12, 14, 15, 0),
      source: '新浪财经 / 腾讯证券',
      stocks: [
        for (var i = 0; i < 30; i++)
          _stock('60010$i', '上涨$i', 2.4, mainNet: 30000000),
        for (var i = 0; i < 8; i++)
          _stock('00020$i', '下跌$i', -1.8, mainNet: -20000000),
      ],
      sectors: [
        _sector('new_dlhy', '电力行业', 3.1, '华电能源'),
        _sector('new_yh', '银行', -1.2, '平安银行'),
      ],
      stale: false,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: SentimentDetailScreen(
          sentiment: SentimentService.build(overview),
          trend: [
            _point(5, 1200, 3600, -1.2),
            _point(15, 2600, 2400, 0.3),
            _point(30, 3600, 1600, 0.9),
          ],
        ),
      ),
    );

    expect(
      find.byKey(const ValueKey('sentiment-desktop-primary')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('sentiment-desktop-secondary')),
      findsOneWidget,
    );
    expect(find.text('情绪温度走势'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
