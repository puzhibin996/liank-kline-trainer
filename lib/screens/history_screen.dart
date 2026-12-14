import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/format.dart';
import '../core/ui.dart';
import '../engine/training_log.dart';
import '../models/models.dart';
import '../services/user_store.dart';
import 'review_screen.dart';

/// 历史训练记录 + 汇总统计
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

enum _Filter { all, daily, intraday }

class _HistoryScreenState extends State<HistoryScreen> {
  _Filter _filter = _Filter.all;

  List<SessionResult> get _visible => TrainingLog.sessions.where((s) {
    if (_filter == _Filter.daily) return s.mode == TrainingMode.daily;
    if (_filter == _Filter.intraday) return s.mode == TrainingMode.intraday;
    return true;
  }).toList();

  @override
  Widget build(BuildContext context) {
    final summary = TrainingLog.summary;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 56,
        title: const Text('训练记录'),
        actions: [
          if (TrainingLog.count > 0)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton(
                onPressed: _confirmClear,
                child: const Text(
                  '清空',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                ),
              ),
            ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth >= 900;
          return ListView(
            padding: EdgeInsets.fromLTRB(wide ? 28 : 20, 6, wide ? 28 : 20, 32),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: wide ? 980 : 720),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _summaryCard(summary),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Text('复盘明细', style: AppText.h2),
                          const SizedBox(width: 8),
                          Text(
                            '共 ${TrainingLog.count} 局，最近 ${UserStore.sessionLimit} 局本地保留',
                            style: AppText.tiny,
                          ),
                          const Spacer(),
                          Text('本机保存', style: AppText.tiny),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          _filterChip('全部', _Filter.all),
                          const SizedBox(width: 8),
                          _filterChip('日线', _Filter.daily),
                          const SizedBox(width: 8),
                          _filterChip('分时', _Filter.intraday),
                        ],
                      ),
                      const SizedBox(height: 14),
                      if (_visible.isEmpty)
                        const EmptyHint(
                          text: '完成一局训练后，复盘结果会保存在这里，并计入胜率、平均收益与回撤统计。',
                        )
                      else
                        ..._visible.map(
                          (r) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _sessionCard(r),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _filterChip(String label, _Filter f) {
    return GlassChip(
      label: label,
      selected: _filter == f,
      compact: true,
      onTap: () => setState(() => _filter = f),
    );
  }

  Widget _summaryCard(TrainingSummary s) {
    Widget cell(
      String label,
      String value, {
      Color color = AppColors.textPrimary,
    }) {
      return Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                height: 1.1,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1A2438), Color(0xFF111620)],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.insights_rounded,
                size: 17,
                color: AppColors.brand,
              ),
              const SizedBox(width: 8),
              const Text('历史汇总', style: AppText.title),
              const Spacer(),
              if (s.lastFinishedAt != null)
                Text(
                  '最近 ${fmtDateTime(s.lastFinishedAt!)}',
                  style: const TextStyle(
                    fontSize: 9.5,
                    color: AppColors.textMuted,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              cell('训练次数', '${s.count} 局'),
              cell(
                '胜率',
                s.hasTrades ? '${(s.winRate * 100).toStringAsFixed(1)}%' : '--',
                color: s.hasTrades
                    ? (s.winRate >= .5 ? AppColors.up : AppColors.down)
                    : AppColors.textMuted,
              ),
              cell(
                '平均收益率',
                s.count == 0 ? '--' : fmtPct(s.avgReturn),
                color: s.avgReturn >= 0 ? AppColors.up : AppColors.down,
              ),
              cell(
                '最大回撤',
                s.count == 0 ? '--' : fmtPct(-s.maxDrawdown, sign: false),
                color: AppColors.down,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: Colors.white.withValues(alpha: .06)),
          const SizedBox(height: 14),
          Row(
            children: [
              cell('平均评分', s.count == 0 ? '--' : s.avgScore.toStringAsFixed(0)),
              cell('盈利局数', '${s.profitableSessions}/${s.count}'),
              cell('累计交易', '${s.totalTrades} 笔'),
              cell(
                '平均超额',
                s.count == 0 ? '--' : fmtPct(s.avgExcess),
                color: s.avgExcess >= 0 ? AppColors.up : AppColors.down,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _sessionCard(SessionResult r) {
    final color = r.totalReturn >= 0 ? AppColors.up : AppColors.down;
    final modeText = r.mode == TrainingMode.intraday ? '分时' : '日线';
    return Pressable(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ReviewScreen(
            result: r,
            code: r.symbol,
            strategyId: r.strategyId,
            historical: true,
          ),
        ),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: AppColors.card(radius: 18),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: r.score >= 70
                      ? [
                          AppColors.brand.withValues(alpha: .35),
                          AppColors.brand.withValues(alpha: .12),
                        ]
                      : [AppColors.surfaceHigh, AppColors.surface],
                ),
                shape: BoxShape.circle,
                border: Border.all(
                  color: r.score >= 70
                      ? AppColors.brand.withValues(alpha: .45)
                      : AppColors.borderSoft,
                ),
              ),
              child: Text(
                '${r.score}',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          r.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      TagChip(
                        text: modeText,
                        color: AppColors.textMuted,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${r.strategyName} · ${fmtDateTime(r.finishedAt)} · ${r.bars} 根 · ${r.tradeCount} 笔',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  fmtPct(r.totalReturn),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: color,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '回撤 ${fmtPct(-r.maxDrawdown, sign: false)} · 超额 ${fmtPct(r.excess, digits: 1)}',
                  style: const TextStyle(
                    fontSize: 9.5,
                    color: AppColors.textMuted,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.chevron_right_rounded,
              size: 17,
              color: AppColors.textMuted,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmClear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('清空训练记录？', style: TextStyle(fontSize: 17)),
        content: const Text(
          '将删除本机保存的全部复盘记录与汇总统计，交易流水不受影响。',
          style: TextStyle(
            fontSize: 12.5,
            color: AppColors.textSecondary,
            height: 1.7,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('清空', style: TextStyle(color: AppColors.up)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await TrainingLog.clear();
    if (mounted) setState(() {});
  }
}
