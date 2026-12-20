import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/format.dart';
import '../core/responsive.dart';
import '../core/ui.dart';
import '../services/live_market_service.dart';
import '../services/sentiment_service.dart';

String _signed(double value) =>
    '${value >= 0 ? '+' : ''}${value.toStringAsFixed(1)}';

/// 情绪指标根因与走势：把温度拆到四个因子，并展示当日真实采样曲线。
class SentimentDetailScreen extends StatelessWidget {
  const SentimentDetailScreen({
    super.key,
    required this.sentiment,
    required this.trend,
    this.onSectorTap,
  });

  final MarketSentiment sentiment;
  final List<SentimentSnapshot> trend;
  final ValueChanged<MarketSector>? onSectorTap;

  @override
  Widget build(BuildContext context) {
    final phaseColor = sentimentPhaseColor(sentiment.phase);
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('情绪指标根因'),
            Text(
              '${sentiment.phase} · ${sentiment.driverType}',
              style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
      body: ContentWidth(
        maxWidth: 1500,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            context.pageGutter,
            6,
            context.pageGutter,
            28,
          ),
          children: [
            _headerCard(phaseColor),
            const SizedBox(height: 12),
            if (context.isDesktop) ...[
              Row(
                key: const ValueKey('sentiment-desktop-primary'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 7, child: _trendCard()),
                  const SizedBox(width: 16),
                  Expanded(
                    flex: 5,
                    child: Column(
                      children: [
                        _conclusionCard(),
                        const SizedBox(height: 12),
                        _divergenceCard(),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                key: const ValueKey('sentiment-desktop-secondary'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _attributionCard()),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      children: [
                        _rootCauseCard(),
                        const SizedBox(height: 12),
                        _sectorCard(),
                      ],
                    ),
                  ),
                ],
              ),
            ] else ...[
              _attributionCard(),
              const SizedBox(height: 12),
              _conclusionCard(),
              const SizedBox(height: 12),
              _rootCauseCard(),
              const SizedBox(height: 12),
              _divergenceCard(),
              const SizedBox(height: 12),
              _trendCard(),
              const SizedBox(height: 12),
              _sectorCard(),
            ],
            const SizedBox(height: 12),
            _footnote(),
          ],
        ),
      ),
    );
  }

  Widget _headerCard(Color phaseColor) {
    final s = sentiment;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [phaseColor.withValues(alpha: .20), AppColors.surface],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: phaseColor.withValues(alpha: .26)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                s.temperature.toStringAsFixed(0),
                style: TextStyle(
                  fontSize: 40,
                  fontWeight: FontWeight.w700,
                  height: 1,
                  color: phaseColor,
                ),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('/ 100', style: AppText.tiny),
              ),
              const Spacer(),
              TagChip(text: s.phase, color: phaseColor),
              const SizedBox(width: 6),
              TagChip(text: '主因 · ${s.driver}', color: AppColors.brandBright),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _HeaderStat(
                label: '上涨',
                value: '${s.advance}',
                color: AppColors.up,
              ),
              _HeaderStat(
                label: '下跌',
                value: '${s.decline}',
                color: AppColors.down,
              ),
              _HeaderStat(
                label: '涨停(估)',
                value: '${s.limitUp}',
                color: AppColors.up,
              ),
              _HeaderStat(
                label: '跌停(估)',
                value: '${s.limitDown}',
                color: AppColors.down,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${s.driverType} · 相对中性 ${_signed(s.temperature - 50)} 分 · '
            '可交易 ${s.tradable} / ${s.total} 只',
            style: AppText.tiny,
          ),
        ],
      ),
    );
  }

  Widget _attributionCard() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: AppColors.card(radius: 17),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('温度归因（相对中性 50 分）', style: AppText.title),
          const SizedBox(height: 4),
          const Text('每项先算 0-100 的因子分，再乘权重；四项贡献相加即当前温度。', style: AppText.tiny),
          const SizedBox(height: 14),
          for (final factor in sentiment.factors) _FactorBlock(factor: factor),
          Container(height: .6, color: AppColors.borderSoft),
          const SizedBox(height: 10),
          Row(
            children: [
              Text('加权合计', style: AppText.tiny),
              const Spacer(),
              Text(
                '${sentiment.temperature.toStringAsFixed(1)} 分',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _conclusionCard() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: AppColors.card(radius: 17),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('结论', style: AppText.title),
          const SizedBox(height: 8),
          Text(
            sentiment.conclusion,
            style: const TextStyle(
              fontSize: 11.5,
              color: AppColors.textSecondary,
              height: 1.65,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              TagChip(text: sentiment.driverType, color: AppColors.brandBright),
              const SizedBox(width: 6),
              TagChip(text: '阶段 ${sentiment.phase}', color: AppColors.gold),
            ],
          ),
        ],
      ),
    );
  }

  Widget _rootCauseCard() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: AppColors.card(radius: 17),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('根因清单', style: AppText.title),
          const SizedBox(height: 4),
          const Text('按对温度的影响大小排序，数据来自当日全市场真实行情', style: AppText.tiny),
          const SizedBox(height: 12),
          for (var i = 0; i < sentiment.rootCauses.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 16,
                    height: 16,
                    margin: const EdgeInsets.only(top: 1, right: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceHigh,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(
                        fontSize: 9,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      sentiment.rootCauses[i],
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                        height: 1.55,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _divergenceCard() {
    final items = sentiment.divergences;
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: AppColors.card(radius: 17),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                size: 15,
                color: AppColors.gold,
              ),
              const SizedBox(width: 5),
              const Text('背离与风险', style: AppText.title),
            ],
          ),
          const SizedBox(height: 8),
          if (items.isEmpty)
            const Text(
              '四个因子方向一致，暂未发现明显背离；仍需结合板块与个股结构确认。',
              style: TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary,
                height: 1.55,
              ),
            )
          else
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 5, right: 6),
                      child: Icon(Icons.circle, size: 4, color: AppColors.gold),
                    ),
                    Expanded(
                      child: Text(
                        item,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                          height: 1.55,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Widget _trendCard() {
    final points = trend;
    final empty = points.length < 2;
    final first = empty ? null : points.first;
    final last = empty ? null : points.last;
    final prev = points.length >= 2 ? points[points.length - 2] : null;
    final deltaPrev = (last == null || prev == null)
        ? 0.0
        : last.temperature - prev.temperature;
    final deltaFirst = (last == null || first == null)
        ? 0.0
        : last.temperature - first.temperature;

    final changes = <String>[];
    for (var i = 1; i < points.length; i++) {
      if (points[i].phase != points[i - 1].phase) {
        changes.add(
          '${fmtTime(points[i].time)} ${points[i - 1].phase} → ${points[i].phase}',
        );
      }
    }

    String? moverText;
    if (prev != null && last != null) {
      SentimentFactor? mover;
      var best = 0.0;
      for (final factor in last.factors) {
        final before = prev.factors.firstWhere(
          (item) => item.key == factor.key,
          orElse: () => factor,
        );
        final delta = factor.deviation - before.deviation;
        if (delta.abs() > best.abs()) {
          best = delta;
          mover = factor;
        }
      }
      if (mover != null && best.abs() >= 0.2) {
        moverText = '较上一采样，「${mover.label}」${_signed(best)} 分是最大边际变化';
      }
    }

    double high = 0;
    double low = 0;
    if (!empty) {
      high = points.map((e) => e.temperature).reduce(math.max);
      low = points.map((e) => e.temperature).reduce(math.min);
    }

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: AppColors.card(radius: 17),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('情绪温度走势', style: AppText.title),
              const Spacer(),
              Text(
                points.isEmpty ? '暂无采样' : '${points.length} 个采样点',
                style: AppText.tiny,
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text('服务端按全市场快照逐分钟采样，与本页温度使用同一套算法', style: AppText.tiny),
          const SizedBox(height: 12),
          if (empty)
            Container(
              height: 128,
              width: double.infinity,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.surfaceHigh.withValues(alpha: .35),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  points.isEmpty
                      ? '走势采样尚未开始，交易时段服务端每分钟记录一次全市场情绪温度。'
                      : '已采集 ${points.length} 个点，至少 2 个点后展示温度曲线。',
                  textAlign: TextAlign.center,
                  style: AppText.tiny,
                ),
              ),
            )
          else
            SizedBox(
              height: 172,
              width: double.infinity,
              child: CustomPaint(painter: _TemperatureTrendPainter(points)),
            ),
          if (!empty) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Text('${fmtTime(first!.time)} 起', style: AppText.tiny),
                const Spacer(),
                Text(
                  '高 ${high.toStringAsFixed(0)} · 低 ${low.toStringAsFixed(0)}',
                  style: AppText.tiny,
                ),
                const Spacer(),
                Text('${fmtTime(last!.time)} 止', style: AppText.tiny),
              ],
            ),
            const SizedBox(height: 12),
            Container(height: .6, color: AppColors.borderSoft),
            const SizedBox(height: 10),
            _TrendRow(label: '较上一采样（${fmtTime(prev!.time)}）', value: deltaPrev),
            _TrendRow(
              label: '较首次采样（${fmtTime(first.time)}）',
              value: deltaFirst,
            ),
            if (moverText != null) ...[
              const SizedBox(height: 4),
              Text(
                moverText,
                style: const TextStyle(
                  fontSize: 10.5,
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
              ),
            ],
            if (changes.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: changes
                    .take(6)
                    .map((text) => TagChip(text: text, color: AppColors.gold))
                    .toList(),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _sectorCard() {
    final hot = sentiment.hotSectors.take(4).toList();
    final cold = sentiment.coldSectors.take(3).toList();
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: AppColors.card(radius: 17),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('情绪落点板块', style: AppText.title),
          const SizedBox(height: 4),
          const Text('情绪强弱最终体现在板块与领涨股，点击可进入全部成分股', style: AppText.tiny),
          const SizedBox(height: 10),
          for (final item in [...hot, ...cold])
            Pressable(
              onTap: onSectorTap == null
                  ? null
                  : () => onSectorTap!(item.sector),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  children: [
                    SizedBox(
                      width: 78,
                      child: Text(
                        item.sector.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        '领涨 ${item.sector.leaderName} '
                        '${fmtPercent(item.sector.leaderPercent)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.tiny,
                      ),
                    ),
                    Text(
                      fmtPercent(item.sector.changePercent),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.byChange(item.sector.changePercent),
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 14,
                      color: AppColors.textMuted,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _footnote() {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh.withValues(alpha: .35),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.borderSoft),
      ),
      child: const Text(
        '说明：情绪温度 = 涨跌广度×30% + 涨跌强度×25% + 涨跌停极值×20% + 资金方向×25%，'
        '全部由当日真实行情聚合；走势采样起点为本次服务启动时间，采样点不足时曲线会逐步补全。'
        '因子归因只描述行情结构，不代表因果，也不构成投资建议。',
        style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.6),
      ),
    );
  }
}

class _FactorBlock extends StatelessWidget {
  const _FactorBlock({required this.factor});

  final SentimentFactor factor;

  @override
  Widget build(BuildContext context) {
    final deviation = factor.deviation;
    final color = deviation >= 0 ? AppColors.up : AppColors.down;
    final ratio = (deviation.abs() / 15).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                factor.label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 6),
              TagChip(
                text: '权重 ${(factor.weight * 100).round()}%',
                color: AppColors.textMuted,
              ),
              const Spacer(),
              Text(
                '${factor.score.toStringAsFixed(0)} 分',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                factor.deviationLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: color,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 7,
            child: Row(
              children: [
                Expanded(
                  child: FractionallySizedBox(
                    alignment: Alignment.centerRight,
                    widthFactor: deviation < 0 ? ratio : 0,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.down,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ),
                Container(width: 1, height: 10, color: AppColors.border),
                Expanded(
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: deviation >= 0 ? ratio : 0,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.up,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text('${factor.reading} · ${factor.note}', style: AppText.tiny),
        ],
      ),
    );
  }
}

class _HeaderStat extends StatelessWidget {
  const _HeaderStat({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(label, style: AppText.tiny),
        ],
      ),
    );
  }
}

class _TrendRow extends StatelessWidget {
  const _TrendRow({required this.label, required this.value});

  final String label;
  final double value;

  @override
  Widget build(BuildContext context) {
    final color = value >= 0 ? AppColors.up : AppColors.down;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(child: Text(label, style: AppText.tiny)),
          Text(
            '${value >= 0 ? '升温' : '降温'} ${_signed(value)} 分',
            style: TextStyle(fontSize: 11, color: color),
          ),
        ],
      ),
    );
  }
}

class _TemperatureTrendPainter extends CustomPainter {
  _TemperatureTrendPainter(this.points);

  final List<SentimentSnapshot> points;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    const left = 24.0;
    const right = 6.0;
    const top = 8.0;
    const bottom = 16.0;
    final width = size.width - left - right;
    final height = size.height - top - bottom;
    double xOf(int index) => left + width / (points.length - 1) * index;
    double yOf(double value) =>
        top + height - value.clamp(0.0, 100.0) / 100 * height;

    // 网格与刻度
    final grid = Paint()
      ..color = AppColors.borderSoft
      ..strokeWidth = .6;
    for (final value in const [25.0, 50.0, 75.0]) {
      final y = yOf(value);
      canvas.drawLine(Offset(left, y), Offset(left + width, y), grid);
      _label(canvas, value.toInt().toString(), Offset(2, y - 5));
    }

    // 50 分中性基准
    final neutralY = yOf(50);
    final dash = Paint()
      ..color = AppColors.textMuted.withValues(alpha: .55)
      ..strokeWidth = .8;
    var x = left;
    while (x < left + width) {
      canvas.drawLine(
        Offset(x, neutralY),
        Offset(math.min(x + 3, left + width), neutralY),
        dash,
      );
      x += 6;
    }

    // 面积
    final area = Path()..moveTo(xOf(0), yOf(points.first.temperature));
    for (var i = 1; i < points.length; i++) {
      area.lineTo(xOf(i), yOf(points[i].temperature));
    }
    final fill = Path.from(area)
      ..lineTo(xOf(points.length - 1), top + height)
      ..lineTo(xOf(0), top + height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.brandBright.withValues(alpha: .26),
            AppColors.brandBright.withValues(alpha: .01),
          ],
        ).createShader(Rect.fromLTWH(0, top, size.width, height)),
    );

    // 分段按阶段着色
    for (var i = 1; i < points.length; i++) {
      canvas.drawLine(
        Offset(xOf(i - 1), yOf(points[i - 1].temperature)),
        Offset(xOf(i), yOf(points[i].temperature)),
        Paint()
          ..color = sentimentPhaseColor(points[i].phase)
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round,
      );
    }

    // 阶段切换标记
    for (var i = 1; i < points.length; i++) {
      if (points[i].phase == points[i - 1].phase) continue;
      final x = xOf(i);
      final mark = Paint()
        ..color = sentimentPhaseColor(points[i].phase).withValues(alpha: .45)
        ..strokeWidth = .8;
      canvas.drawLine(Offset(x, top), Offset(x, top + height), mark);
    }

    // 末点
    canvas.drawCircle(
      Offset(xOf(points.length - 1), yOf(points.last.temperature)),
      3,
      Paint()..color = sentimentPhaseColor(points.last.phase),
    );

    _label(canvas, fmtTime(points.first.time), Offset(left, size.height - 12));
    _label(
      canvas,
      fmtTime(points.last.time),
      Offset(size.width - right - 28, size.height - 12),
    );
  }

  void _label(Canvas canvas, String text, Offset position) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(fontSize: 8.5, color: AppColors.textMuted),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, position);
  }

  @override
  bool shouldRepaint(covariant _TemperatureTrendPainter oldDelegate) =>
      oldDelegate.points != points;
}
