import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ktrain/models/models.dart';
import 'package:ktrain/services/after_close_training.dart';
import 'package:ktrain/services/live_market_service.dart';
import 'package:ktrain/services/news_analysis_service.dart';
import 'package:ktrain/widgets/today_news_sheet.dart';

/// 把北京墙钟换算成测试用的绝对时刻，验证服务内部按东八区判断。
DateTime _instant(int y, int mo, int d, int h, int mi, [int s = 0]) =>
    DateTime.utc(y, mo, d, h, mi, s).subtract(const Duration(hours: 8));

FlashNewsItem _news({
  required String id,
  required DateTime time,
  required String title,
  bool important = false,
}) {
  return FlashNewsItem(
    id: id,
    time: time,
    title: title,
    content: title,
    source: '测试快讯',
    important: important,
    url: '',
  );
}

List<Candle> _bars() {
  final times = [
    DateTime(2026, 12, 14, 9, 35),
    DateTime(2026, 12, 14, 9, 40),
    DateTime(2026, 12, 14, 9, 45),
    DateTime(2026, 12, 14, 9, 50),
    DateTime(2026, 12, 14, 9, 55),
  ];
  return [
    for (var i = 0; i < times.length; i++)
      Candle(
        time: times[i],
        open: 10 + i * .05,
        high: 10.2 + i * .05,
        low: 9.9 + i * .05,
        close: 10.1 + i * .05,
        volume: 1000 + i * 100,
      ),
  ];
}

void main() {
  group('尾盘开放窗口', () {
    test('交易日 15:05 开放，23:55 关闭', () {
      // 2026-12-14 为周一。
      expect(
        AfterCloseWindow.isOpen(instant: _instant(2026, 12, 14, 15, 4, 59)),
        isFalse,
      );
      expect(
        AfterCloseWindow.isOpen(instant: _instant(2026, 12, 14, 15, 5)),
        isTrue,
      );
      expect(
        AfterCloseWindow.isOpen(instant: _instant(2026, 12, 14, 20, 0)),
        isTrue,
      );
      expect(
        AfterCloseWindow.isOpen(instant: _instant(2026, 12, 14, 23, 54, 59)),
        isTrue,
      );
      expect(
        AfterCloseWindow.isOpen(instant: _instant(2026, 12, 14, 23, 55)),
        isFalse,
      );
    });

    test('周末不开放，并跳过周末给出下次开放时间', () {
      // 2026-12-19 为周六。
      expect(
        AfterCloseWindow.isOpen(instant: _instant(2026, 12, 19, 15, 0)),
        isFalse,
      );
      expect(
        AfterCloseWindow.nextOpenLabel(instant: _instant(2026, 12, 18, 23, 56)),
        '12-21 15:05',
      );
    });

    test('开盘前提示今日 15:05，开放中显示剩余分钟', () {
      final before = AfterCloseWindow.status(
        instant: _instant(2026, 12, 14, 10, 0),
      );
      expect(before.open, isFalse);
      expect(before.hint, contains('今日 15:05'));

      final open = AfterCloseWindow.status(
        instant: _instant(2026, 12, 14, 20, 2),
      );
      expect(open.open, isTrue);
      expect(open.label, '开放中');
      expect(open.hint, contains('剩余'));
    });
  });

  group('当日分时解析', () {
    const body = '''
{"code":0,"msg":"","data":{"sh600519":{"data":{"date":"20261214","data":[
"0930 1502.00 100 150200.00",
"0931 1505.00 200 300000.00",
"0935 1503.00 400 600000.00",
"0940 1508.00 700 1050000.00",
"1455 1500.00 900 1350000.00",
"1500 1501.00 1000 1500000.00"
]},"qt":{"sh600519":["1","贵州茅台","600519","1501.00","1490.00"]}}}}
''';

    test('把逐分钟分时聚合为5分钟K线，并取qt里的前收与名称', () {
      final data = AfterCloseTrainingService.parseIntraday(
        '600519',
        body,
        name: '待定',
        today: DateTime(2026, 12, 14),
      );
      expect(data.isToday, isTrue);
      expect(data.name, '贵州茅台');
      expect(data.bars.length, 4);
      expect(data.bars.first.time, DateTime(2026, 12, 14, 9, 35));
      expect(data.bars.first.open, 1502);
      expect(data.bars.first.high, 1505);
      expect(data.bars.first.low, 1502);
      expect(data.bars.first.close, 1503);
      expect(data.bars.first.volume, 300);
      expect(data.bars[1].time, DateTime(2026, 12, 14, 9, 40));
      expect(data.bars.last.time, DateTime(2026, 12, 14, 15, 0));
      expect(data.prevClose, 1490);
      expect(data.date, DateTime(2026, 12, 14));
    });

    test('目标日没有行情时标记为非当日，避免休市日误开训练', () {
      final data = AfterCloseTrainingService.parseIntraday(
        '600519',
        body,
        today: DateTime(2026, 12, 15),
      );
      expect(data.isToday, isFalse);
      expect(data.bars, isEmpty);
    });
  });

  group('消息时间线', () {
    test('按发布时间映射到分时K线，过滤中性消息并去重', () {
      final events = AfterCloseTrainingService.buildNewsEvents(
        bars: _bars(),
        news: [
          _news(
            id: 'bull',
            time: _instant(2026, 12, 14, 9, 36),
            title: '公司业绩预增并获大额订单',
          ),
          _news(
            id: 'neutral',
            time: _instant(2026, 12, 14, 9, 37),
            title: '公司发布日常公告',
          ),
          _news(
            id: 'important',
            time: _instant(2026, 12, 14, 9, 42),
            title: '公司发布日常公告',
            important: true,
          ),
          _news(
            id: 'bear',
            time: _instant(2026, 12, 14, 9, 41),
            title: '公司遭立案调查，股东大幅减持',
          ),
          _news(
            id: 'late',
            time: _instant(2026, 12, 14, 9, 52),
            title: '公司业绩预亏',
          ),
          _news(
            id: 'otherday',
            time: _instant(2026, 12, 15, 9, 40),
            title: '公司业绩预增',
          ),
        ],
      );

      expect(events, isNotEmpty);
      expect(events.every((e) => e.barIndex >= 1 && e.barIndex <= 3), isTrue);
      expect(events.first.barIndex, 1);
      expect(events.first.analysis.news.id, 'bull');
      expect(events.first.analysis.tone, NewsTone.bullish);

      // 同一根K线只保留优先级最高的一条，重要消息优先于普通利空。
      final second = events.firstWhere((e) => e.barIndex == 2);
      expect(second.analysis.news.id, 'important');
      expect(events.any((e) => e.analysis.news.id == 'neutral'), isFalse);
      expect(events.any((e) => e.analysis.news.id == 'late'), isFalse);
      expect(events.any((e) => e.analysis.news.id == 'otherday'), isFalse);
    });

    test('缺少K线或消息时返回空时间线', () {
      expect(
        AfterCloseTrainingService.buildNewsEvents(
          bars: const [],
          news: [
            _news(
              id: 'x',
              time: _instant(2026, 12, 14, 9, 40),
              title: '公司业绩预增',
            ),
          ],
        ),
        isEmpty,
      );
      expect(
        AfterCloseTrainingService.buildNewsEvents(
          bars: _bars(),
          news: const [],
        ),
        isEmpty,
      );
    });
  });

  testWidgets('消息弹窗展示多空结论并可选择立即交易', (tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final analysis = NewsAnalysisService.analyze(
      _news(
        id: 'sheet',
        time: _instant(2026, 12, 14, 10, 0),
        title: '公司业绩预增并获大额订单',
      ),
      null,
    );
    final event = TodayNewsEvent(
      barIndex: 2,
      time: DateTime(2026, 12, 14, 10, 0),
      analysis: analysis,
    );
    String? choice;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => Center(
              child: TextButton(
                onPressed: () async {
                  choice = await showModalBottomSheet<String>(
                    context: ctx,
                    isScrollControlled: true,
                    builder: (_) =>
                        TodayNewsSheet(event: event, index: 2, total: 5),
                  );
                },
                child: const Text('打开消息'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开消息'));
    await tester.pumpAndSettle();
    expect(find.text('当日消息面'), findsOneWidget);
    expect(find.text('2 / 5'), findsOneWidget);
    expect(find.text('去交易'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('去交易'));
    await tester.pumpAndSettle();
    expect(choice, 'trade');
  });
}
