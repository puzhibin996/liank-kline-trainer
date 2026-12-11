import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ktrain/main.dart';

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
    expect(find.text('本地沙盒'), findsOneWidget);
    expect(find.text('涨幅榜'), findsOneWidget);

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
}
