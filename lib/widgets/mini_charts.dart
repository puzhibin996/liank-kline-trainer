import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../models/models.dart';

/// 迷你走势线
class Sparkline extends StatelessWidget {
  const Sparkline({
    super.key,
    required this.values,
    required this.color,
    this.width = 74,
    this.height = 30,
    this.filled = false,
  });

  final List<double> values;
  final Color color;
  final double width;
  final double height;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(width, height),
      painter: _SparkPainter(values: values, color: color, filled: filled),
    );
  }
}

class _SparkPainter extends CustomPainter {
  _SparkPainter({required this.values, required this.color, required this.filled});

  final List<double> values;
  final Color color;
  final bool filled;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final minV = values.reduce(math.min);
    final maxV = values.reduce(math.max);
    final range = math.max(0.0001, maxV - minV);
    final path = Path();
    for (int i = 0; i < values.length; i++) {
      final x = size.width / (values.length - 1) * i;
      final y = size.height - (values[i] - minV) / range * (size.height - 4) - 2;
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    if (filled) {
      final fill = Path.from(path)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
      canvas.drawPath(
        fill,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withValues(alpha: .28), color.withValues(alpha: .01)],
          ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
      );
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }

  @override
  bool shouldRepaint(covariant _SparkPainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.color != color;
}

/// 复盘权益曲线（基准 = 同期买入持有）
class EquityCurveChart extends StatelessWidget {
  const EquityCurveChart({super.key, required this.result, this.height = 186});

  final SessionResult result;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (result.equityCurve.length < 2) {
      return SizedBox(
        height: height,
        width: double.infinity,
        child: const Center(
          child: Text('回放至少 1 根K线后展示权益曲线',
              style: TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
        ),
      );
    }
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _EquityPainter(result)),
    );
  }
}

class _EquityPainter extends CustomPainter {
  _EquityPainter(this.result);

  final SessionResult result;

  @override
  void paint(Canvas canvas, Size size) {
    final equity = result.equityCurve;
    final bench = result.benchmarkCurve;
    if (equity.length < 2) return;

    final eqPct = equity.map((e) => (e / result.initialCash - 1) * 100).toList();
    final bnPct = bench.map((e) => (e / bench.first - 1) * 100).toList();
    var minV = math.min(eqPct.reduce(math.min), bnPct.reduce(math.min));
    var maxV = math.max(eqPct.reduce(math.max), bnPct.reduce(math.max));
    if ((maxV - minV).abs() < 1) {
      minV -= 1;
      maxV += 1;
    }
    final pad = (maxV - minV) * .18 + .5;
    minV -= pad;
    maxV += pad;

    const leftPad = 4.0;
    const rightPad = 44.0;
    const topPad = 10.0;
    final chartW = size.width - leftPad - rightPad;
    final chartH = size.height - topPad - 18;
    double xOf(int i, int len) => leftPad + chartW / (len - 1) * i;
    double yOf(double v) => topPad + chartH - (v - minV) / (maxV - minV) * chartH;

    final gridPaint = Paint()
      ..color = AppColors.borderSoft
      ..strokeWidth = .6;
    for (int i = 0; i <= 3; i++) {
      final v = maxV - (maxV - minV) / 3 * i;
      final y = yOf(v);
      canvas.drawLine(Offset(leftPad, y), Offset(leftPad + chartW, y), gridPaint);
      _label(canvas, '${v.toStringAsFixed(1)}%', Offset(leftPad + chartW + 5, y - 6),
          color: AppColors.textMuted, size: 9);
    }

    final zeroY = yOf(0);
    if (zeroY > topPad && zeroY < topPad + chartH) {
      _dash(canvas, Offset(leftPad, zeroY), Offset(leftPad + chartW, zeroY),
          Paint()..color = AppColors.border, 3, 3);
    }

    // 基准
    final benchPath = Path();
    for (int i = 0; i < bnPct.length; i++) {
      final p = Offset(xOf(i, bnPct.length), yOf(bnPct[i]));
      i == 0 ? benchPath.moveTo(p.dx, p.dy) : benchPath.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      benchPath,
      Paint()
        ..color = AppColors.textMuted.withValues(alpha: .75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    // 权益
    final eqPath = Path();
    for (int i = 0; i < eqPct.length; i++) {
      final p = Offset(xOf(i, eqPct.length), yOf(eqPct[i]));
      i == 0 ? eqPath.moveTo(p.dx, p.dy) : eqPath.lineTo(p.dx, p.dy);
    }
    final positive = result.totalReturn >= 0;
    final accent = positive ? AppColors.up : AppColors.down;
    final fill = Path.from(eqPath)
      ..lineTo(leftPad + chartW, topPad + chartH)
      ..lineTo(leftPad, topPad + chartH)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [accent.withValues(alpha: .22), accent.withValues(alpha: .01)],
        ).createShader(Rect.fromLTWH(0, topPad, chartW, chartH)),
    );
    canvas.drawPath(
      eqPath,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );

    final lastY = yOf(eqPct.last);
    canvas.drawCircle(
      Offset(xOf(eqPct.length - 1, eqPct.length), lastY),
      3,
      Paint()..color = accent,
    );

    _label(canvas, fmtDay(result.startTime), Offset(leftPad, size.height - 14),
        color: AppColors.textMuted, size: 9);
    _label(
      canvas,
      fmtDay(result.endTime),
      Offset(leftPad + chartW - 34, size.height - 14),
      color: AppColors.textMuted,
      size: 9,
    );
    _label(canvas, '同期持有', Offset(leftPad + 2, topPad - 2),
        color: AppColors.textMuted, size: 8.5);
  }

  String fmtDay(DateTime d) => '${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';

  void _label(Canvas canvas, String text, Offset pos,
      {Color color = Colors.white, double size = 9}) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: color, fontSize: size),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, pos);
  }

  void _dash(Canvas canvas, Offset a, Offset b, Paint paint, double dash, double gap) {
    final total = (b - a).distance;
    if (total <= 0) return;
    final dir = (b - a) / total;
    double drawn = 0;
    while (drawn < total) {
      final end = math.min(drawn + dash, total);
      canvas.drawLine(a + dir * drawn, a + dir * end, paint);
      drawn = end + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _EquityPainter oldDelegate) => true;
}

/// 评分环
class ScoreRing extends StatelessWidget {
  const ScoreRing({super.key, required this.score, this.size = 116});

  final int score;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _ScorePainter(score),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$score',
                style: const TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.w700,
                  height: 1.1,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const Text('综合评分',
                  style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScorePainter extends CustomPainter {
  _ScorePainter(this.score);

  final int score;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 7;
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = AppColors.surfaceHigh
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8,
    );

    final color = score >= 80
        ? AppColors.up
        : score >= 60
            ? AppColors.gold
            : AppColors.down;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * (score / 100),
      false,
      Paint()
        ..shader = SweepGradient(
          startAngle: -math.pi / 2,
          endAngle: math.pi * 1.5,
          colors: [color.withValues(alpha: .45), color],
          transform: const GradientRotation(-math.pi / 2),
        ).createShader(rect)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 8,
    );
  }

  @override
  bool shouldRepaint(covariant _ScorePainter oldDelegate) => oldDelegate.score != score;
}
