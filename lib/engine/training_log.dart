import 'package:flutter/foundation.dart';

import '../models/models.dart';
import '../services/user_store.dart';

/// 训练记录：复盘结果持久化到本地数据库，并提供历史列表与汇总统计
class TrainingLog {
  static List<SessionResult> get sessions => UserStore.sessions;

  /// 记录变化通知，供大厅 / 档案 / 策略页刷新
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static Future<void> add(SessionResult result) async {
    await UserStore.saveSession(result);
    revision.value++;
  }

  static Future<void> clear() async {
    await UserStore.clearSessions();
    revision.value++;
  }

  static int get count => sessions.length;

  static TrainingSummary get summary => TrainingSummary.from(sessions);

  static int get avgScore => summary.avgScore.round();

  static int get bestScore => summary.bestScore;

  static int get todayCount => summary.todayCount;

  static int get todayScore => summary.todayScore.round();

  static int countByStrategy(String name) =>
      sessions.where((e) => e.strategyName == name).length;

  static List<SessionResult> get recent => sessions.take(3).toList();
}

/// 历史复盘汇总：训练次数、胜率、平均收益率、最大回撤等
class TrainingSummary {
  const TrainingSummary({
    required this.count,
    required this.closedTrades,
    required this.totalTrades,
    required this.winRate,
    required this.avgReturn,
    required this.bestReturn,
    required this.avgDrawdown,
    required this.maxDrawdown,
    required this.avgScore,
    required this.bestScore,
    required this.avgExcess,
    required this.profitableSessions,
    required this.beatBenchmarkSessions,
    required this.todayCount,
    required this.todayScore,
    required this.lastFinishedAt,
  });

  static const empty = TrainingSummary(
    count: 0,
    closedTrades: 0,
    totalTrades: 0,
    winRate: 0,
    avgReturn: 0,
    bestReturn: 0,
    avgDrawdown: 0,
    maxDrawdown: 0,
    avgScore: 0,
    bestScore: 0,
    avgExcess: 0,
    profitableSessions: 0,
    beatBenchmarkSessions: 0,
    todayCount: 0,
    todayScore: 0,
    lastFinishedAt: null,
  );

  final int count;

  /// 已平仓交易笔数（胜率分母）
  final int closedTrades;

  /// 下单笔数
  final int totalTrades;
  final double winRate;
  final double avgReturn;
  final double bestReturn;
  final double avgDrawdown;

  /// 单局最大回撤中的最差值
  final double maxDrawdown;
  final double avgScore;
  final int bestScore;
  final double avgExcess;
  final int profitableSessions;
  final int beatBenchmarkSessions;
  final int todayCount;
  final double todayScore;
  final DateTime? lastFinishedAt;

  bool get hasTrades => closedTrades > 0;

  factory TrainingSummary.from(List<SessionResult> list) {
    if (list.isEmpty) return empty;
    final now = DateTime.now();
    var closedTrades = 0;
    var wins = 0;
    var totalTrades = 0;
    var profitable = 0;
    var beat = 0;
    var todayCount = 0;
    var todayScoreSum = 0.0;
    var returnSum = 0.0;
    var excessSum = 0.0;
    var ddSum = 0.0;
    var scoreSum = 0.0;
    var bestReturn = double.negativeInfinity;
    var maxDd = 0.0;
    var bestScore = 0;

    for (final s in list) {
      closedTrades += s.closed.length;
      wins += s.closed.where((t) => t.pnl > 0).length;
      totalTrades += s.tradeCount;
      if (s.totalReturn > 0) profitable++;
      if (s.excess > 0) beat++;
      if (s.maxDrawdown > maxDd) maxDd = s.maxDrawdown;
      ddSum += s.maxDrawdown;
      returnSum += s.totalReturn;
      excessSum += s.excess;
      scoreSum += s.score;
      if (s.totalReturn > bestReturn) bestReturn = s.totalReturn;
      if (s.score > bestScore) bestScore = s.score;
      if (s.finishedAt.year == now.year &&
          s.finishedAt.month == now.month &&
          s.finishedAt.day == now.day) {
        todayCount++;
        todayScoreSum += s.score;
      }
    }

    return TrainingSummary(
      count: list.length,
      closedTrades: closedTrades,
      totalTrades: totalTrades,
      winRate: closedTrades == 0 ? 0 : wins / closedTrades,
      avgReturn: returnSum / list.length,
      bestReturn: bestReturn == double.negativeInfinity ? 0 : bestReturn,
      avgDrawdown: ddSum / list.length,
      maxDrawdown: maxDd,
      avgScore: scoreSum / list.length,
      bestScore: bestScore,
      avgExcess: excessSum / list.length,
      profitableSessions: profitable,
      beatBenchmarkSessions: beat,
      todayCount: todayCount,
      todayScore: todayCount == 0 ? 0 : todayScoreSum / todayCount,
      lastFinishedAt: list.first.finishedAt,
    );
  }
}
