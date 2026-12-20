import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ktrain/data/indicators.dart';
import 'package:ktrain/models/models.dart';
import 'package:ktrain/widgets/candle_chart.dart';

void main() {
  testWidgets('分时图按价格线绘制并正常渲染', (tester) async {
    final candles = List.generate(48, (i) {
      final minute = i < 24 ? 575 + i * 5 : 785 + (i - 24) * 5;
      final close = 10 + (i % 7) * .05;
      return Candle(
        time: DateTime(2026, 12, 14, minute ~/ 60, minute % 60),
        open: close - .02,
        high: close + .04,
        low: close - .04,
        close: close,
        volume: 1000 + i * 10,
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 420,
              height: 360,
              child: CandleChart(
                candles: candles,
                indicators: Indicators.fromCandles(candles),
                endIndex: candles.length - 1,
                intraday: true,
                prevClose: 10,
                initialWindow: 48,
                minWindow: 12,
                maxWindow: 480,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(CandleChart), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
