import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/format.dart';
import '../core/ui.dart';
import '../models/models.dart';
import '../widgets/mini_charts.dart';
import 'trainer_screen.dart';

class ReviewScreen extends StatelessWidget {
  const ReviewScreen({
    super.key,
    required this.result,
    required this.code,
    required this.strategyId,
  });

  final SessionResult result;
  final String code;
  final String strategyId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 56,
        title: const Text('训练复盘'),
        leading: IconButton(
          icon: const Icon(Icons.close_rounded, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 18),
            child: Center(child: TagChip(text: '${result.bars} 根 K 线')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 32),
        children: [
          _heroCard(),
          const SizedBox(height: 16),
          _curveCard(),
          const SizedBox(height: 16),
          _statsGrid(),
          const SizedBox(height: 16),
          _insightCard(),
          const SizedBox(height: 16),
          _tradesCard(),
          const SizedBox(height: 26),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 50,
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textSecondary,
                      side: const BorderSide(color: AppColors.border),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    child: const Text('返回大厅', style: TextStyle(fontSize: 13.5)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: PrimaryButton(
                  label: '再来一局',
                  icon: Icons.replay_rounded,
                  height: 50,
                  onTap: () {
                    Navigator.of(context).pushReplacement(MaterialPageRoute(
                      builder: (_) => TrainerScreen(code: code, strategyId: strategyId),
                    ));
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _heroCard() {
    final positive = result.totalReturn >= 0;
    final color = positive ? AppColors.up : AppColors.down;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1B2436), Color(0xFF111620)],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.borderSoft),
      ),
      child: Column(
        children: [
          Row(
            children: [
              ScoreRing(score: result.score, size: 118),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(result.verdict,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    Text('${result.name} ${result.symbol}',
                        style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                            fontFeatures: [FontFeature.tabularFigures()])),
                    const SizedBox(height: 2),
                    Text('${result.strategyName} · ${fmtDate(result.startTime)} → ${fmtDate(result.endTime)}',
                        style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
                    const SizedBox(height: 12),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(fmtPct(result.totalReturn),
                          style: TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w700,
                              height: 1,
                              color: color,
                              fontFeatures: const [FontFeature.tabularFigures()])),
                    ),
                    const SizedBox(height: 4),
                    const Text('本局收益',
                        style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _heroStat('同期持有', fmtPct(result.benchmarkReturn),
                    result.benchmarkReturn >= 0 ? AppColors.up : AppColors.down),
              ),
              Expanded(
                child: _heroStat('超额收益', fmtPct(result.excess),
                    result.excess >= 0 ? AppColors.up : AppColors.down),
              ),
              Expanded(
                child: _heroStat('已实现盈亏', fmtMoney(result.realized),
                    result.realized >= 0 ? AppColors.up : AppColors.down),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _heroStat(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
        const SizedBox(height: 5),
        Text(value,
            style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()])),
      ],
    );
  }

  Widget _curveCard() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
      decoration: AppColors.card(radius: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('权益曲线', style: AppText.title),
              const Spacer(),
              _legendDot(AppColors.up, '本局'),
              const SizedBox(width: 12),
              _legendDot(AppColors.textMuted, '同期持有'),
            ],
          ),
          const SizedBox(height: 10),
          EquityCurveChart(result: result, height: 196),
        ],
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      children: [
        Container(width: 12, height: 2.5, color: color),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
      ],
    );
  }

  Widget _statsGrid() {
    final items = <(String, String, Color)>[
      ('总收益', fmtPct(result.totalReturn),
          result.totalReturn >= 0 ? AppColors.up : AppColors.down),
      ('最大回撤', fmtPct(-result.maxDrawdown, sign: false), AppColors.down),
      ('交易笔数', '${result.tradeCount} 笔', AppColors.textPrimary),
      ('胜率', '${(result.winRate * 100).toStringAsFixed(0)}%',
          result.winRate >= .5 ? AppColors.up : AppColors.textPrimary),
      ('盈亏比', result.profitFactor >= 9 ? '—' : result.profitFactor.toStringAsFixed(2),
          result.profitFactor >= 1 ? AppColors.up : AppColors.down),
      ('平均持仓', '${result.avgHoldBars.toStringAsFixed(0)} 根', AppColors.textPrimary),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 16),
      decoration: AppColors.card(radius: 20),
      child: Column(
        children: [
          Row(children: items.sublist(0, 3).map(_statCell).toList()),
          const SizedBox(height: 14),
          Divider(height: 1, color: Colors.white.withValues(alpha: .06)),
          const SizedBox(height: 14),
          Row(children: items.sublist(3, 6).map(_statCell).toList()),
        ],
      ),
    );
  }

  Widget _statCell((String, String, Color) item) {
    return Expanded(
      child: Column(
        children: [
          Text(item.$2,
              style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: item.$3,
                  height: 1.1,
                  fontFeatures: const [FontFeature.tabularFigures()])),
          const SizedBox(height: 5),
          Text(item.$1, style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
        ],
      ),
    );
  }

  Widget _insightCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppColors.card(radius: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.tips_and_updates_outlined, size: 18, color: AppColors.gold),
              SizedBox(width: 8),
              Text('复盘要点', style: AppText.title),
            ],
          ),
          const SizedBox(height: 14),
          ...result.insights.asMap().entries.map((e) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 20,
                      height: 20,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.brand.withValues(alpha: .14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text('${e.key + 1}',
                          style: const TextStyle(
                              fontSize: 10,
                              color: AppColors.brandBright,
                              fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(e.value,
                          style: const TextStyle(
                              fontSize: 12.5, color: AppColors.textSecondary, height: 1.65)),
                    ),
                  ],
                ),
              )),
        ],
      ),
    );
  }

  Widget _tradesCard() {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
      decoration: AppColors.card(radius: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('交易明细', style: AppText.title),
              const Spacer(),
              if (result.closed.isNotEmpty)
                Text('已平仓 ${result.closed.length} 笔',
                    style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
            ],
          ),
          const SizedBox(height: 10),
          if (result.closed.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('本局没有已平仓交易，未平仓部分计入浮动盈亏。',
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
            )
          else
            ...result.closed.asMap().entries.map((entry) {
              final t = entry.value;
              final color = t.pnl >= 0 ? AppColors.up : AppColors.down;
              return Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  border: entry.key == 0
                      ? null
                      : const Border(top: BorderSide(color: AppColors.borderSoft, width: .5)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: (t.long ? AppColors.up : AppColors.down).withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(t.long ? '多' : '空',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: t.long ? AppColors.up : AppColors.down)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${fmtPrice(t.entryPrice)} → ${fmtPrice(t.exitPrice)}',
                              style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  fontFeatures: [FontFeature.tabularFigures()])),
                          const SizedBox(height: 3),
                          Text('${t.qty} 股 · 持仓 ${t.holdBars} 根',
                              style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('${t.pnl >= 0 ? '+' : ''}${fmtMoney(t.pnl)}',
                            style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: color,
                                fontFeatures: const [FontFeature.tabularFigures()])),
                        const SizedBox(height: 3),
                        Text(fmtPct(t.returnPct),
                            style: TextStyle(
                                fontSize: 10,
                                color: color.withValues(alpha: .8),
                                fontFeatures: const [FontFeature.tabularFigures()])),
                      ],
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}
