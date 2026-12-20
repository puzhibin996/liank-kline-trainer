import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/responsive.dart';
import '../core/ui.dart';
import '../data/strategies.dart';
import '../engine/training_log.dart';
import 'home_screen.dart';
import 'trainer_screen.dart';

class StrategyScreen extends StatelessWidget {
  const StrategyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final practiced = kStrategies
        .where((s) => TrainingLog.countByStrategy(s.name) > 0)
        .length;
    final gutter = context.isCompact ? 20.0 : context.pageGutter;
    return SafeArea(
      bottom: false,
      child: ContentWidth(
        child: ListView(
          padding: EdgeInsets.fromLTRB(gutter, 10, gutter, 32),
          children: [
            const Text(
              '策略库',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            const Text(
              '先有方法，再有交易。每种策略都用同一套回放引擎检验。',
              style: TextStyle(
                fontSize: 11.5,
                color: AppColors.textMuted,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF1B2434), Color(0xFF121620)],
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.borderSoft),
              ),
              child: Row(
                children: [
                  _stat('已练策略', '$practiced/${kStrategies.length}'),
                  _divider(),
                  _stat('累计复盘', '${TrainingLog.count} 局'),
                  _divider(),
                  _stat(
                    '平均评分',
                    TrainingLog.avgScore == 0
                        ? '--'
                        : '${TrainingLog.avgScore}',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            if (context.isCompact)
              ...kStrategies.map(
                (s) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _strategyCard(context, s.id),
                ),
              )
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 1250 ? 3 : 2;
                  const spacing = 14.0;
                  final width =
                      (constraints.maxWidth - spacing * (columns - 1)) /
                      columns;
                  return Wrap(
                    key: const ValueKey('strategy-desktop-grid'),
                    spacing: spacing,
                    runSpacing: spacing,
                    children: kStrategies
                        .map(
                          (s) => SizedBox(
                            width: width,
                            child: _strategyCard(context, s.id),
                          ),
                        )
                        .toList(),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _stat(String label, String value) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w700,
              height: 1.1,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _divider() => Container(
    width: .6,
    height: 30,
    margin: const EdgeInsets.only(right: 16),
    color: AppColors.borderSoft,
  );

  Widget _strategyCard(BuildContext context, String id) {
    final s = strategyById(id);
    final accent = Color(s.accent);
    final count = TrainingLog.countByStrategy(s.name);
    final progress = (count / 10).clamp(0.0, 1.0);
    return Pressable(
      onTap: () => startTraining(context, strategyId: s.id),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [accent.withValues(alpha: .1), AppColors.surface],
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: accent.withValues(alpha: .16)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: .16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    HomeScreen.iconFor(s.id),
                    size: 20,
                    color: accent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            s.name,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 8),
                          TagChip(text: s.levelText, color: accent),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        s.tagline,
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: accent.withValues(alpha: .38)),
                  ),
                  child: Text(
                    '去训练',
                    style: TextStyle(
                      fontSize: 11,
                      color: accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              s.description,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textSecondary,
                height: 1.7,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 0, end: progress),
                      duration: const Duration(milliseconds: 600),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, _) => LinearProgressIndicator(
                        value: v,
                        minHeight: 4,
                        backgroundColor: Colors.white.withValues(alpha: .06),
                        valueColor: AlwaysStoppedAnimation(
                          accent.withValues(alpha: .85),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  count >= 10 ? '已熟练' : '$count / 10 次',
                  style: TextStyle(
                    fontSize: 10,
                    color: count >= 10 ? accent : AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
