import 'package:flutter_test/flutter_test.dart';
import 'package:ktrain/engine/training_log.dart';
import 'package:ktrain/models/models.dart';

SessionResult buildSession({
  double finalEquity = 1100000,
  double maxDrawdown = .08,
  int winTrades = 1,
  int lossTrades = 0,
  TrainingMode mode = TrainingMode.daily,
  DateTime? finishedAt,
}) {
  final closed = <ClosedTrade>[
    for (var i = 0; i < winTrades; i++)
      ClosedTrade(
        entryIndex: i,
        exitIndex: i + 2,
        entryPrice: 10,
        exitPrice: 11,
        qty: 1000,
        pnl: 1000,
        long: true,
      ),
    for (var i = 0; i < lossTrades; i++)
      ClosedTrade(
        entryIndex: 3 + i,
        exitIndex: 5 + i,
        entryPrice: 10,
        exitPrice: 9.5,
        qty: 1000,
        pnl: -500,
        long: true,
      ),
  ];
  final at = finishedAt ?? DateTime(2026, 12, 15, 10, 30);
  return SessionResult(
    symbol: '600519',
    name: '贵州茅台',
    strategyId: 'breakout',
    strategyName: '突破跟随',
    mode: mode,
    initialCash: 1000000,
    finalEquity: finalEquity,
    equityCurve: const [1000000, 1040000, 1010000, 1060000],
    benchmarkCurve: const [100, 101, 100.5, 103],
    closed: closed,
    tradeCount: closed.length * 2,
    startTime: DateTime(2025, 1, 2),
    endTime: DateTime(2025, 6, 30),
    finishedAt: at,
    bars: 120,
    maxDrawdown: maxDrawdown,
    winRate: closed.isEmpty ? 0 : winTrades / closed.length,
    profitFactor: 2,
    avgHoldBars: 2,
    longRatio: 1,
    realized: 500,
  );
}

void main() {
  test('汇总统计：训练次数 / 胜率 / 平均收益率 / 最大回撤', () {
    final list = [
      buildSession(finalEquity: 1100000, maxDrawdown: .08, winTrades: 1, lossTrades: 1),
      buildSession(finalEquity: 900000, maxDrawdown: .22),
      buildSession(finalEquity: 1000000, maxDrawdown: .12, mode: TrainingMode.intraday),
    ];
    final s = TrainingSummary.from(list);

    expect(s.count, 3);
    expect(s.closedTrades, 4);
    expect(s.winRate, .75);
    expect(s.avgReturn, closeTo((.1 - .1 + 0) / 3, 1e-9));
    expect(s.maxDrawdown, .22);
    expect(s.avgDrawdown, closeTo((.08 + .22 + .12) / 3, 1e-9));
    expect(s.profitableSessions, 1);
    expect(s.beatBenchmarkSessions, 1);
    expect(s.bestReturn, closeTo(.1, 1e-9));
    expect(s.totalTrades, 8);
  });

  test('空记录返回零值汇总', () {
    const s = TrainingSummary.empty;
    expect(s.count, 0);
    expect(s.winRate, 0);
    expect(s.avgReturn, 0);
    expect(s.maxDrawdown, 0);
    expect(s.hasTrades, isFalse);
    expect(s.lastFinishedAt, isNull);
  });

  test('复盘记录 JSON 往返保留关键字段', () {
    final source = buildSession(finalEquity: 1080000, maxDrawdown: .15, winTrades: 2);
    final restored = SessionResult.fromJson(source.toJson());

    expect(restored.symbol, source.symbol);
    expect(restored.name, source.name);
    expect(restored.strategyId, source.strategyId);
    expect(restored.strategyName, source.strategyName);
    expect(restored.mode, source.mode);
    expect(restored.finalEquity, source.finalEquity);
    expect(restored.equityCurve, source.equityCurve);
    expect(restored.benchmarkCurve, source.benchmarkCurve);
    expect(restored.closed.length, 2);
    expect(restored.closed.first.pnl, 1000);
    expect(restored.finishedAt, source.finishedAt);
    expect(restored.maxDrawdown, .15);
    expect(restored.score, source.score);
  });
}
