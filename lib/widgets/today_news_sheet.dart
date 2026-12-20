import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/format.dart';
import '../core/ui.dart';
import '../screens/forum_screen.dart';
import '../services/after_close_training.dart';
import '../services/news_analysis_service.dart';

/// 盘后训练中按当日时间线弹出的消息面。
/// 返回值：pass=暂不交易并继续，trade=去交易，detail=查看完整分析。
class TodayNewsSheet extends StatelessWidget {
  const TodayNewsSheet({
    super.key,
    required this.event,
    this.index = 1,
    this.total = 1,
  });

  final TodayNewsEvent event;
  final int index;
  final int total;

  @override
  Widget build(BuildContext context) {
    final analysis = event.analysis;
    final color = switch (analysis.tone) {
      NewsTone.bullish => AppColors.up,
      NewsTone.bearish => AppColors.down,
      NewsTone.neutral => AppColors.textSecondary,
    };
    final news = analysis.news;
    var body = news.content;
    if (news.title.isNotEmpty && body.startsWith('【${news.title}】')) {
      body = body.substring(news.title.length + 2).trim();
    }
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .82,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Icon(
                    Icons.campaign_rounded,
                    size: 18,
                    color: AppColors.gold,
                  ),
                  const SizedBox(width: 7),
                  const Text('当日消息面', style: AppText.h2),
                  const SizedBox(width: 8),
                  TagChip(
                    text: '$index / $total',
                    color: AppColors.textSecondary,
                  ),
                  const Spacer(),
                  ToneBadge(analysis: analysis, large: true),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${fmtTime(event.time)} · ${news.source.isEmpty ? '公开快讯' : news.source}'
                ' · 已暂停回放，等你决定是否交易',
                style: AppText.tiny,
              ),
              const SizedBox(height: 14),
              if (news.title.isNotEmpty)
                Text(
                  news.title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    height: 1.45,
                  ),
                ),
              if (body.isNotEmpty && body != news.title) ...[
                const SizedBox(height: 7),
                Text(
                  body,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                    height: 1.65,
                  ),
                ),
              ],
              if (analysis.hasImpact) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ...analysis.positiveSectors
                        .take(2)
                        .map(
                          (s) => _ImpactChip(
                            label: '利好 ${s.name}',
                            pct: s.changePercent,
                            color: AppColors.up,
                          ),
                        ),
                    ...analysis.negativeSectors
                        .take(2)
                        .map(
                          (s) => _ImpactChip(
                            label: '利空 ${s.name}',
                            pct: s.changePercent,
                            color: AppColors.down,
                          ),
                        ),
                    ...analysis.positiveStocks
                        .take(2)
                        .map(
                          (s) => _ImpactChip(
                            label: '利好 ${s.name}',
                            pct: s.changePercent,
                            color: AppColors.up,
                          ),
                        ),
                    ...analysis.negativeStocks
                        .take(2)
                        .map(
                          (s) => _ImpactChip(
                            label: '利空 ${s.name}',
                            pct: s.changePercent,
                            color: AppColors.down,
                          ),
                        ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .09),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: color.withValues(alpha: .2)),
                ),
                child: Text(
                  analysis.headline,
                  style: TextStyle(fontSize: 11.5, color: color, height: 1.55),
                ),
              ),
              const SizedBox(height: 8),
              Text('规则化多空判断，仅供参考；请结合盘面与你的计划决定是否出手。', style: AppText.tiny),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop('pass'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.textSecondary,
                          side: const BorderSide(color: AppColors.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text(
                          '不交易，继续',
                          style: TextStyle(fontSize: 13),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: PrimaryButton(
                      label: '去交易',
                      icon: null,
                      height: 46,
                      onTap: () => Navigator.of(context).pop('trade'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop('detail'),
                  child: const Text(
                    '查看完整多空分析',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.brandBright,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImpactChip extends StatelessWidget {
  const _ImpactChip({
    required this.label,
    required this.pct,
    required this.color,
  });

  final String label;
  final double pct;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: color.withValues(alpha: .26)),
      ),
      child: Text(
        '$label ${fmtPercent(pct)}',
        style: TextStyle(fontSize: 10, color: color),
      ),
    );
  }
}
