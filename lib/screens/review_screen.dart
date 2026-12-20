import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../core/app_theme.dart';
import '../core/format.dart';
import '../core/responsive.dart';
import '../core/ui.dart';
import '../models/models.dart';
import '../services/review_share.dart';
import '../widgets/mini_charts.dart';
import 'trainer_screen.dart';

class ReviewScreen extends StatefulWidget {
  const ReviewScreen({
    super.key,
    required this.result,
    required this.code,
    required this.strategyId,
    this.historical = false,
  });

  final SessionResult result;
  final String code;
  final String strategyId;

  /// 从历史记录进入时，文案与返回行为略有不同
  final bool historical;

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  final GlobalKey _shareCardKey = GlobalKey();
  bool _exporting = false;

  SessionResult get result => widget.result;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 56,
        title: Text(widget.historical ? '历史复盘' : '训练复盘'),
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
      body: ContentWidth(
        maxWidth: 1400,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            context.isCompact ? 20 : context.pageGutter,
            6,
            context.isCompact ? 20 : context.pageGutter,
            32,
          ),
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
          const SizedBox(height: 22),
          _shareButton(context),
          const SizedBox(height: 12),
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
                    child: Text(widget.historical ? '返回记录' : '返回大厅',
                        style: const TextStyle(fontSize: 13.5)),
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
                      builder: (_) => TrainerScreen(
                        code: widget.code,
                        strategyId: widget.strategyId,
                      ),
                    ));
                  },
                ),
              ),
            ],
          ),
          ],
        ),
      ),
    );
  }

  Widget _shareButton(BuildContext context) {
    return SizedBox(
      height: 48,
      child: OutlinedButton.icon(
        onPressed: _exporting ? null : () => _openShareSheet(context),
        icon: const Icon(Icons.ios_share_rounded, size: 17),
        label: const Text('分享复盘', style: TextStyle(fontSize: 13.5)),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.brandBright,
          backgroundColor: AppColors.brand.withValues(alpha: .1),
          side: BorderSide(color: AppColors.brand.withValues(alpha: .4)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
    );
  }

  Future<void> _openShareSheet(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppColors.surface,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('复盘卡片', style: AppText.h2),
                const SizedBox(height: 4),
                const Text('长图会自动适配分数与收益，可直接发送给朋友或留档。',
                    style: TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
                const SizedBox(height: 14),
                Flexible(
                  child: SingleChildScrollView(
                    child: LayoutBuilder(builder: (_, cons) {
                      final w = cons.maxWidth < 340 ? cons.maxWidth : 340.0;
                      return RepaintBoundary(
                        key: _shareCardKey,
                        child: _ReviewShareCard(result: result, width: w),
                      );
                    }),
                  ),
                ),
                const SizedBox(height: 8),
                Text(exportHint,
                    style: const TextStyle(fontSize: 9.5, color: AppColors.textMuted)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextButton.icon(
                        onPressed: () => _copyText(context),
                        icon: const Icon(Icons.copy_rounded, size: 15),
                        label: const Text('复制文字', style: TextStyle(fontSize: 12.5)),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        onPressed: _exporting ? null : () => _saveImage(context),
                        icon: const Icon(Icons.download_rounded, size: 16),
                        label: const Text('保存图片', style: TextStyle(fontSize: 12.5)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _copyText(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: reviewSummaryText(result)));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('复盘摘要已复制到剪贴板'), duration: Duration(seconds: 2)),
    );
  }

  Future<void> _saveImage(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _exporting = true);
    try {
      final boundary =
          _shareCardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) throw StateError('card not ready');
      final image = await boundary.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null) throw StateError('encode failed');
      final saved = await saveReviewImage(
        reviewFileName(result),
        data.buffer.asUint8List(),
      );
      messenger.showSnackBar(SnackBar(
        content: Text(saved == null ? '保存失败，请重试或改用复制文字' : '复盘卡片已保存：$saved'),
        duration: const Duration(seconds: 4),
      ));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
        content: Text('导出失败，可改用「复制文字」分享复盘'),
        duration: Duration(seconds: 3),
      ));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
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

/// 导出用的复盘长图卡片（默认 340 宽，配合 3x 像素比导出 1020px 宽）
class _ReviewShareCard extends StatelessWidget {
  const _ReviewShareCard({required this.result, this.width = 340});

  final SessionResult result;
  final double width;

  @override
  Widget build(BuildContext context) {
    final positive = result.totalReturn >= 0;
    final accent = positive ? AppColors.up : AppColors.down;
    Widget stat(String label, String value, Color color) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 9, color: AppColors.textMuted)),
              const SizedBox(height: 4),
              Text(value,
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: color,
                      fontFeatures: const [FontFeature.tabularFigures()])),
            ],
          ),
        );

    return Container(
      width: width,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF19233A), Color(0xFF0B0F16)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.brand.withValues(alpha: .3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  gradient: AppColors.brandGradient,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.candlestick_chart_rounded, size: 15, color: Colors.white),
              ),
              const SizedBox(width: 8),
              const Text('练K · K线训练营',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              const Spacer(),
              Text(fmtDate(result.finishedAt),
                  style: const TextStyle(fontSize: 9, color: AppColors.textMuted)),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(fmtPct(result.totalReturn),
                          style: TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w700,
                              height: 1,
                              color: accent,
                              fontFeatures: const [FontFeature.tabularFigures()])),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text('本局收益', style: TextStyle(fontSize: 10, color: accent)),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 62,
                height: 62,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.brand.withValues(alpha: .12),
                  border: Border.all(color: AppColors.brand.withValues(alpha: .45), width: 2),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('${result.score}',
                        style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                            height: 1.1,
                            fontFeatures: [FontFeature.tabularFigures()])),
                    const Text('综合评分',
                        style: TextStyle(fontSize: 8, color: AppColors.textMuted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(result.verdict,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text('${result.name} ${result.symbol} · ${result.strategyName}',
              style: const TextStyle(fontSize: 9.5, color: AppColors.textSecondary)),
          const SizedBox(height: 2),
          Text('${fmtDate(result.startTime)} → ${fmtDate(result.endTime)} · ${result.bars} 根 K 线',
              style: const TextStyle(fontSize: 9, color: AppColors.textMuted)),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: .22),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.borderSoft),
            ),
            child: EquityCurveChart(result: result, height: 104),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              stat('同期持有', fmtPct(result.benchmarkReturn),
                  result.benchmarkReturn >= 0 ? AppColors.up : AppColors.down),
              stat('超额', fmtPct(result.excess), result.excess >= 0 ? AppColors.up : AppColors.down),
              stat('胜率', '${(result.winRate * 100).toStringAsFixed(0)}%',
                  result.winRate >= .5 ? AppColors.up : AppColors.textPrimary),
              stat('最大回撤', fmtPct(-result.maxDrawdown, sign: false), AppColors.down),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                  '${result.tradeCount} 笔交易 · 盈亏比 ${result.profitFactor >= 9 ? '—' : result.profitFactor.toStringAsFixed(2)}',
                  style: const TextStyle(fontSize: 9, color: AppColors.textMuted)),
              const Spacer(),
              const Text('复盘记录 · 不构成投资建议',
                  style: TextStyle(fontSize: 8.5, color: AppColors.textMuted)),
            ],
          ),
        ],
      ),
    );
  }
}
