import 'dart:typed_data';

import '../core/format.dart';
import '../models/models.dart';
import 'review_share_stub.dart'
    if (dart.library.io) 'review_share_io.dart'
    if (dart.library.html) 'review_share_web.dart'
    as backend;

export 'review_share_stub.dart'
    if (dart.library.io) 'review_share_io.dart'
    if (dart.library.html) 'review_share_web.dart'
    show exportHint;

/// 保存复盘卡片 PNG：Web 触发下载，桌面 / 移动端写入本地 .ktrain/exports
Future<String?> saveReviewImage(String fileName, Uint8List bytes) =>
    backend.saveReviewImage(fileName, bytes);

String reviewFileName(SessionResult r) =>
    'liank-review-${r.symbol}-${fmtDate(r.finishedAt).replaceAll('-', '')}-${r.score}.png';

/// 纯文字版复盘摘要，便于直接粘贴到聊天 / 社群
String reviewSummaryText(SessionResult r) {
  final b = StringBuffer()
    ..writeln('练K · 训练复盘')
    ..writeln('${r.name} ${r.symbol} · ${r.strategyName}')
    ..writeln(
      '${fmtDate(r.startTime)} → ${fmtDate(r.endTime)}（${r.bars} 根 K 线）',
    )
    ..writeln('综合评分：${r.score}　${r.verdict}')
    ..writeln(
      '本局收益：${fmtPct(r.totalReturn)}　同期持有：${fmtPct(r.benchmarkReturn)}　超额：${fmtPct(r.excess)}',
    )
    ..writeln(
      '胜率：${(r.winRate * 100).toStringAsFixed(0)}%　最大回撤：${fmtPct(r.maxDrawdown, sign: false)}　交易：${r.tradeCount} 笔',
    );
  if (r.insights.isNotEmpty) {
    b.writeln('复盘要点：');
    for (var i = 0; i < r.insights.length; i++) {
      b.writeln('${i + 1}. ${r.insights[i]}');
    }
  }
  b.write('—— 练K K线训练营');
  return b.toString();
}
