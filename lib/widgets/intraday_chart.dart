import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/format.dart';
import '../models/models.dart';

/// 分时一页 = 一个交易日。
/// 固定 240 个分钟槽位铺满整屏，逐根揭示，页内绝不横向位移；
/// 走完当天由上层切换到下一个交易日的“新一页”。
class IntradayChart extends StatefulWidget {
  const IntradayChart({
    super.key,
    required this.slices,
    required this.dayStart,
    required this.cursor,
    required this.prevClose,
    required this.segments,
    this.trades = const [],
  });

  final List<Candle> slices;
  final int dayStart;
  final int cursor;
  final double prevClose;
  final int segments;
  final List<TradeRecord> trades;

  @override
  State<IntradayChart> createState() => _IntradayChartState();
}

class _IntradayChartState extends State<IntradayChart> {
  int? _crossIndex;

  static const _axisW = 52.0;
  static const _left = 4.0;

  void _setCross(Offset pos, Size size) {
    final width = math.max(10.0, size.width - _axisW - _left);
    final revealed = widget.cursor - widget.dayStart + 1;
    if (pos.dx < _left || pos.dx > _left + width) {
      setState(() => _crossIndex = null);
      return;
    }
    final slot = width / widget.segments;
    final idx = ((pos.dx - _left) / slot).floor().clamp(0, revealed - 1).toInt();
    setState(() => _crossIndex = idx);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final size = Size(constraints.maxWidth, constraints.maxHeight);
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPressStart: (d) => _setCross(d.localPosition, size),
        onLongPressMoveUpdate: (d) => _setCross(d.localPosition, size),
        onLongPressEnd: (_) => setState(() => _crossIndex = null),
        child: CustomPaint(
          size: size,
          painter: _PagePainter(
            slices: widget.slices,
            dayStart: widget.dayStart,
            cursor: widget.cursor,
            prevClose: widget.prevClose,
            segments: widget.segments,
            trades: widget.trades,
            crossIndex: _crossIndex,
          ),
        ),
      );
    });
  }
}

class _PagePainter extends CustomPainter {
  _PagePainter({
    required this.slices,
    required this.dayStart,
    required this.cursor,
    required this.prevClose,
    required this.segments,
    required this.trades,
    required this.crossIndex,
  });

  final List<Candle> slices;
  final int dayStart;
  final int cursor;
  final double prevClose;
  final int segments;
  final List<TradeRecord> trades;
  final int? crossIndex;

  @override
  void paint(Canvas canvas, Size size) {
    final revealed = (cursor - dayStart + 1).clamp(1, segments);
    final endIndex = dayStart + revealed - 1;

    const axisW = 52.0;
    const left = 4.0;
    final width = math.max(10.0, size.width - axisW - left);
    final h = size.height;
    final slot = width / segments;

    const priceTop = 10.0;
    final priceH = h * .68;
    final volTop = priceTop + priceH + 16;
    final volH = h * .12;

    // 价格范围：已揭示部分 + 昨收，最小 1% 振幅，避免早盘被单根放大
    var minP = prevClose;
    var maxP = prevClose;
    var maxVol = 1.0;
    for (int i = dayStart; i <= endIndex; i++) {
      minP = math.min(minP, slices[i].low);
      maxP = math.max(maxP, slices[i].high);
      maxVol = math.max(maxVol, slices[i].volume);
    }
    final minSpan = prevClose * .01;
    if (maxP - minP < minSpan) {
      final mid = (maxP + minP) / 2;
      minP = mid - minSpan / 2;
      maxP = mid + minSpan / 2;
    }
    final pad = (maxP - minP) * .08;
    minP -= pad;
    maxP += pad;

    double xOf(int i) => left + (i + .5) * slot;
    double yOf(double p) => priceTop + priceH - (p - minP) / (maxP - minP) * priceH;

    final bgRect = Rect.fromLTRB(0, 0, size.width, volTop + volH + 6);
    canvas.drawRect(
      bgRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0F141D), Color(0xFF090C11)],
        ).createShader(bgRect),
    );

    // 网格 + 右侧价格
    final grid = Paint()
      ..color = Colors.white.withValues(alpha: .05)
      ..strokeWidth = .6;
    for (int i = 0; i <= 4; i++) {
      final y = priceTop + priceH / 4 * i;
      _dash(canvas, Offset(left, y), Offset(left + width, y), grid, 3, 4);
      final p = maxP - (maxP - minP) / 4 * i;
      _text(canvas, fmtPrice(p), Offset(left + width + 6, y - 7),
          size: 10, color: AppColors.textMuted);
    }

    // 昨收虚线
    final prevY = yOf(prevClose);
    _dash(canvas, Offset(left, prevY), Offset(left + width, prevY),
        Paint()..color = AppColors.textMuted.withValues(alpha: .5), 4, 4);

    // 分时线 + 填充
    final lastClose = slices[endIndex].close;
    final accent = lastClose >= prevClose ? AppColors.up : AppColors.down;
    final line = Path();
    for (int i = 0; i < revealed; i++) {
      final x = xOf(i);
      final y = yOf(slices[dayStart + i].close);
      i == 0 ? line.moveTo(x, y) : line.lineTo(x, y);
    }
    final fill = Path.from(line)
      ..lineTo(xOf(revealed - 1), priceTop + priceH)
      ..lineTo(xOf(0), priceTop + priceH)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [accent.withValues(alpha: .22), accent.withValues(alpha: .01)],
        ).createShader(Rect.fromLTWH(left, priceTop, width, priceH)),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    // 均价线（当天成交量加权）
    double pv = 0;
    double vv = 0;
    final avg = Path();
    for (int i = 0; i < revealed; i++) {
      final c = slices[dayStart + i];
      pv += c.close * c.volume;
      vv += c.volume;
      final p = Offset(xOf(i), yOf(vv == 0 ? c.close : pv / vv));
      i == 0 ? avg.moveTo(p.dx, p.dy) : avg.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      avg,
      Paint()
        ..color = AppColors.gold.withValues(alpha: .9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    // 成交量
    final volW = math.max(.7, slot * .62);
    for (int i = 0; i < revealed; i++) {
      final c = slices[dayStart + i];
      final hgt = c.volume / maxVol * volH;
      canvas.drawRect(
        Rect.fromLTWH(xOf(i) - volW / 2, volTop + volH - hgt, volW, hgt),
        Paint()..color = (c.close >= c.open ? AppColors.up : AppColors.down).withValues(alpha: .5),
      );
    }

    // 当前点
    final cx = xOf(revealed - 1);
    final cy = yOf(lastClose);
    canvas.drawCircle(Offset(cx, cy), 6, Paint()..color = accent.withValues(alpha: .18));
    canvas.drawCircle(Offset(cx, cy), 3, Paint()..color = accent);
    _tag(canvas, left + width + 2, cy, accent, Colors.white, fmtPrice(lastClose));

    // 买卖标记（只属于本页）
    for (final t in trades) {
      final local = t.barIndex - dayStart;
      if (local < 0 || local >= revealed) continue;
      final x = xOf(local);
      final isBuy = t.isBuy;
      final color = isBuy ? AppColors.up : AppColors.down;
      final y = isBuy
          ? yOf(slices[dayStart + local].low) + 6
          : yOf(slices[dayStart + local].high) - 6;
      final path = Path();
      if (isBuy) {
        path.moveTo(x, y - 5);
        path.lineTo(x - 5, y + 4);
        path.lineTo(x + 5, y + 4);
      } else {
        path.moveTo(x, y + 5);
        path.lineTo(x - 5, y - 4);
        path.lineTo(x + 5, y - 4);
      }
      path.close();
      canvas.drawPath(path, Paint()..color = color);
      _text(canvas, isBuy ? 'B' : 'S', Offset(x - 3, isBuy ? y + 5 : y - 15),
          size: 9, color: color, bold: true);
    }

    // 固定时间轴：09:30 / 10:30 / 11:30 / 13:30 / 15:00
    final minutePerBar = (240 / segments).round();
    final stops = <int>{0};
    for (final target in const [60, 120, 180, 240]) {
      stops.add((target ~/ minutePerBar - 1).clamp(0, segments - 1));
    }
    for (final i in stops) {
      final labelIndex = dayStart + i;
      if (labelIndex >= slices.length) continue;
      final t = slices[labelIndex].time;
      final text = '${two(t.hour)}:${two(t.minute)}';
      final tp = TextPainter(
        text: TextSpan(
            text: text, style: const TextStyle(fontSize: 9.5, color: AppColors.textMuted)),
        textDirection: TextDirection.ltr,
      )..layout();
      var x = xOf(i) - tp.width / 2;
      x = x.clamp(left, left + width - tp.width);
      tp.paint(canvas, Offset(x, h - 13));
    }

    // 十字光标
    final ci = crossIndex;
    if (ci != null && ci >= 0 && ci < revealed) {
      final x = xOf(ci);
      final c = slices[dayStart + ci];
      final y = yOf(c.close);
      final cross = Paint()
        ..color = AppColors.textSecondary.withValues(alpha: .5)
        ..strokeWidth = .7;
      _dash(canvas, Offset(x, priceTop), Offset(x, volTop + volH), cross, 3, 3);
      _dash(canvas, Offset(left, y), Offset(left + width, y), cross, 3, 3);

      final chg = prevClose == 0 ? 0.0 : (c.close - prevClose) / prevClose;
      final text =
          '${two(c.time.month)}/${two(c.time.day)} ${two(c.time.hour)}:${two(c.time.minute)}   ${fmtPrice(c.close)}   ${fmtPct(chg)}';
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: const TextStyle(
            fontSize: 10,
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w500,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          (x - tp.width / 2 - 8).clamp(left, left + width - tp.width - 16),
          priceTop + 6,
          tp.width + 16,
          24,
        ),
        const Radius.circular(6),
      );
      canvas.drawRRect(rect, Paint()..color = const Color(0xF20B0F16));
      canvas.drawRRect(
        rect,
        Paint()
          ..color = Colors.white.withValues(alpha: .1)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .8,
      );
      tp.paint(canvas, Offset(rect.left + 8, rect.top + 6));
    }
  }

  void _tag(Canvas canvas, double left, double y, Color bg, Color fg, String text) {
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(left, y - 8.5, 48, 17),
      const Radius.circular(3),
    );
    canvas.drawRRect(rect, Paint()..color = bg);
    _text(canvas, text, Offset(left + 4, y - 7.5), size: 10, color: fg, bold: true);
  }

  void _dash(Canvas canvas, Offset a, Offset b, Paint paint, double dash, double gap) {
    final total = (b - a).distance;
    if (total <= 0) return;
    final dir = (b - a) / total;
    double drawn = 0;
    while (drawn < total) {
      final e = math.min(drawn + dash, total);
      canvas.drawLine(a + dir * drawn, a + dir * e, paint);
      drawn = e + gap;
    }
  }

  void _text(Canvas canvas, String text, Offset pos,
      {double size = 10, Color color = Colors.white, bool bold = false}) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: size,
          fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    tp.paint(canvas, pos);
  }

  @override
  bool shouldRepaint(covariant _PagePainter oldDelegate) => true;
}
