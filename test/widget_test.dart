import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ktrain/main.dart';
import 'package:ktrain/models/models.dart';
import 'package:ktrain/services/user_store.dart';

SessionResult buildResult() {
  final closed = [
    const ClosedTrade(
      entryIndex: 0,
      exitIndex: 2,
      entryPrice: 10,
      exitPrice: 11,
      qty: 1000,
      pnl: 1000,
      long: true,
    ),
  ];
  return SessionResult(
    symbol: '600519',
    name: '贵州茅台',
    strategyId: 'breakout',
    strategyName: '突破跟随',
    mode: TrainingMode.daily,
    initialCash: 1000000,
    finalEquity: 1080000,
    equityCurve: const [1000000, 1040000, 1010000, 1080000],
    benchmarkCurve: const [100, 101, 100.5, 103],
    closed: closed,
    tradeCount: 2,
    startTime: DateTime(2025, 1, 2),
    endTime: DateTime(2025, 6, 30),
    finishedAt: DateTime(2026, 12, 15, 10, 30),
    bars: 120,
    maxDrawdown: .12,
    winRate: 1,
    profitFactor: 2,
    avgHoldBars: 2,
    longRatio: 1,
    realized: 1000,
  );
}

void main() {
  testWidgets('训练大厅渲染', (tester) async {
    await tester.pumpWidget(const KTrainApp());
    expect(find.text('练K'), findsOneWidget);
    expect(find.text('开始日线训练'), findsOneWidget);
  });

  testWidgets('首页可切换分时模式', (tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const KTrainApp());
    await tester.tap(find.text('分时'));
    await tester.pumpAndSettle();
    expect(find.text('开始分时训练'), findsOneWidget);
    expect(find.text('分时 · 5分钟'), findsOneWidget);
  });

  testWidgets('底部导航可切换行情 / 策略 / 我的', (tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const KTrainApp());

    await tester.tap(find.byIcon(Icons.insights_outlined));
    await tester.pumpAndSettle();
    expect(find.text('全市场行情'), findsOneWidget);
    expect(find.text('重新加载'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.dashboard_customize_outlined));
    await tester.pumpAndSettle();
    expect(find.text('策略库'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('做空特训'), 240);
    expect(find.text('做空特训'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.person_outline_rounded));
    await tester.pumpAndSettle();
    expect(find.text('我的档案'), findsOneWidget);
    expect(find.text('训练成就'), findsOneWidget);
  });

  testWidgets('桌面宽屏切换为左侧导航与双栏布局', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const KTrainApp());
    await tester.pumpAndSettle();

    expect(find.text('v1.1.0'), findsOneWidget);
    expect(find.text('策略'), findsOneWidget);
    expect(find.text('我的'), findsOneWidget);
    expect(find.text('最近复盘'), findsOneWidget);
    expect(find.text('开始日线训练'), findsOneWidget);
  });

  testWidgets('历史汇总页与复盘分享入口', (tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    UserStore.sessions.insert(0, buildResult());
    addTearDown(UserStore.sessions.clear);

    await tester.pumpWidget(const KTrainApp());
    await tester.pumpAndSettle();

    expect(find.text('共 1 局'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('全部').last,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('全部').last);
    await tester.pumpAndSettle();

    expect(find.text('训练记录'), findsOneWidget);
    expect(find.text('历史汇总'), findsOneWidget);
    expect(find.text('平均收益率'), findsOneWidget);
    expect(find.text('最大回撤'), findsOneWidget);
    expect(find.text('贵州茅台'), findsOneWidget);

    await tester.tap(find.text('贵州茅台'));
    await tester.pumpAndSettle();
    expect(find.text('历史复盘'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('分享复盘'), 300);
    await tester.pumpAndSettle();
    await tester.tap(find.text('分享复盘'));
    await tester.pumpAndSettle();

    expect(find.text('复盘卡片'), findsOneWidget);
    expect(find.text('保存图片'), findsOneWidget);
    expect(find.text('复制文字'), findsOneWidget);

    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
  });
}
