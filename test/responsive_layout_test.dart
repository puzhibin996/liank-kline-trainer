import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ktrain/main.dart';

void _setSurface(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _waitForText(WidgetTester tester, String text) async {
  for (var i = 0; i < 80 && find.text(text).evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('手机保留底部导航与单列策略页', (tester) async {
    _setSurface(tester, const Size(430, 900));
    await tester.pumpWidget(const KTrainApp());

    expect(
      find.byKey(const ValueKey('mobile-bottom-navigation')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('desktop-side-navigation')), findsNothing);
    expect(find.text('盘后当日盘面'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('规则'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('规则'));
    await tester.pumpAndSettle();
    expect(find.text('盘后当日训练规则'), findsOneWidget);
    expect(find.textContaining('15:05–23:55'), findsWidgets);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byIcon(Icons.dashboard_customize_outlined));
    await tester.pumpAndSettle();

    expect(find.text('策略库'), findsOneWidget);
    expect(find.byKey(const ValueKey('strategy-desktop-grid')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('桌面使用侧栏、策略网格与档案双栏', (tester) async {
    _setSurface(tester, const Size(1440, 1000));
    await tester.pumpWidget(const KTrainApp());

    expect(
      find.byKey(const ValueKey('desktop-side-navigation')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('mobile-bottom-navigation')),
      findsNothing,
    );
    expect(find.text('盘后当日盘面'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byIcon(Icons.dashboard_customize_outlined));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('strategy-desktop-grid')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byIcon(Icons.person_outline_rounded));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('profile-desktop-columns')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('桌面训练页分设图表区与交易控制台', (tester) async {
    _setSurface(tester, const Size(1440, 900));
    await tester.pumpWidget(const KTrainApp());

    await tester.tap(find.text('开始日线训练'));
    await _waitForText(tester, '交易控制台');

    expect(
      find.byKey(const ValueKey('trainer-desktop-layout')),
      findsOneWidget,
    );
    expect(find.text('交易控制台'), findsOneWidget);
    expect(find.text('仓位'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
