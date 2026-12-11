import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ktrain/main.dart';

Future<void> waitForText(WidgetTester tester, String text) async {
  for (var i = 0; i < 80 && find.text(text).evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('训练 → 买入 → 结束 → 复盘 完整闭环', (tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const KTrainApp());

    await tester.tap(find.text('开始日线训练'));
    await waitForText(tester, '仓位');

    expect(find.textContaining('买入'), findsWidgets);
    expect(find.textContaining('持仓 0 股'), findsOneWidget);

    await tester.tap(find.textContaining('买入 '));
    await tester.pumpAndSettle();
    expect(find.textContaining('持仓 0 股'), findsNothing);

    await tester.tap(find.text('下一根'));
    await tester.pumpAndSettle();
    expect(find.textContaining('已回放 1 /'), findsOneWidget);

    await tester.tap(find.text('结束'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('结束并复盘'));
    await tester.pumpAndSettle();

    expect(find.text('训练复盘'), findsOneWidget);
    expect(find.text('综合评分'), findsOneWidget);
    expect(find.text('权益曲线'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('复盘要点'), 240);
    await tester.pumpAndSettle();
    expect(find.text('复盘要点'), findsOneWidget);
    expect(find.text('交易明细'), findsOneWidget);
    expect(find.text('再来一局'), findsOneWidget);
  });

  testWidgets('分时训练按真实分钟推进并成交', (tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const KTrainApp());
    await tester.tap(find.text('分时'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始分时训练'));
    await tester.pump();
    await waitForText(tester, '下一根');

    expect(find.text('下一根'), findsOneWidget);
    expect(find.textContaining('第 1 天'), findsWidgets);

    await tester.tap(find.text('下一根'));
    await tester.pumpAndSettle();
    expect(find.textContaining('已回放 1 /'), findsOneWidget);

    await tester.tap(find.textContaining('买入 '));
    await tester.pumpAndSettle();
    expect(find.textContaining('持仓 0 股'), findsNothing);

    // 当日买入受 T+1 限制，不可卖出
    await tester.tap(find.text('卖出'));
    await tester.pumpAndSettle();
    expect(find.textContaining('T+1'), findsWidgets);
  });
}
