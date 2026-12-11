import '../models/models.dart';

/// 本地训练记录（用于大厅统计，演示版仅内存保留）
class TrainingLog {
  static final List<SessionResult> sessions = [];

  static void add(SessionResult result) {
    sessions.insert(0, result);
    if (sessions.length > 30) sessions.removeLast();
  }

  static int get count => sessions.length;

  static int get avgScore {
    if (sessions.isEmpty) return 0;
    return (sessions.fold<int>(0, (a, b) => a + b.score) / sessions.length).round();
  }

  static int get bestScore =>
      sessions.isEmpty ? 0 : sessions.map((e) => e.score).reduce((a, b) => a > b ? a : b);

  static int get todayCount {
    final now = DateTime.now();
    return sessions
        .where((e) =>
            e.finishedAt.year == now.year &&
            e.finishedAt.month == now.month &&
            e.finishedAt.day == now.day)
        .length;
  }

  static int get todayScore {
    final now = DateTime.now();
    final today = sessions.where((e) =>
        e.finishedAt.year == now.year &&
        e.finishedAt.month == now.month &&
        e.finishedAt.day == now.day);
    if (today.isEmpty) return 0;
    return (today.fold<int>(0, (a, b) => a + b.score) / today.length).round();
  }

  static int countByStrategy(String name) => sessions.where((e) => e.strategyName == name).length;

  static List<SessionResult> get recent => sessions.take(3).toList();
}
