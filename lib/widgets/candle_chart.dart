import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/format.dart';
import '../data/indicators.dart';
import '../models/models.dart';

enum ChartTool { none, trend, fib }

enum IndicatorPane { none, macd, kdj, rsi }

/// 用户在图上画出的线（趋势线 / 黄金分割）
class ChartShape {
  const ChartShape({
    required this.startIndex,
    required this.startPrice,
    required this.endIndex,
    required this.endPrice,
    required this.fib,
  });

  final int startIndex;
  final double startPrice;
  final int endIndex;
  final double endPrice;
  final bool fib;
}

class CandleChart extends StatefulWidget {
  const CandleChart({
    super.key,
    required this.candles,
    required this.indicators,
    required this.endIndex,
    this.trades = const [],
    this.shapes = const [],
    this.tool = ChartTool.none,
    this.pane = IndicatorPane.none,
    this.avgPrice = 0,
    this.onShapeDone,
    this.height,
    this.initialWindow = 72,
    this.minWindow = 26,
    this.maxWindow = 140,
    this.onWindowChanged,
    this.intraday = false,
    this.prevClose = 0,
    this.showZoomControls = false,
  });

  final List<Candle> candles;
  final Indicators indicators;
  final int endIndex;
  final List<TradeRecord> trades;
  final List<ChartShape> shapes;
  final ChartTool tool;
  final IndicatorPane pane;
  final double avgPrice;
  final ValueChanged<ChartShape>? onShapeDone;
  final double? height;
  final int initialWindow;
  final int minWindow;
  final int maxWindow;
  final ValueChanged<int>? onWindowChanged;
  final bool intraday;

  /// 分时图的昨收基准，用于居中价格区间并显示涨跌幅。
  final double prevClose;
  final bool showZoomControls;

  @override
  State<CandleChart> createState() => _CandleChartState();
}

class _CandleChartState extends State<CandleChart>
    with SingleTickerProviderStateMixin {
  late int _window;
  int _scrollBack = 0;
  double _dragAcc = 0;
  double _scaleBase = 0;
  int? _crossIndex;
  double? _crossY;
  Offset? _pendingAnchor;

  late final AnimationController _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    value: 1,
  );

  @override
  void initState() {
    super.initState();
    _window = widget.initialWindow
        .clamp(widget.minWindow, widget.maxWindow)
        .toInt();
  }

  void _setWindow(int value) {
    final next = value.clamp(widget.minWindow, widget.maxWindow).toInt();
    if (next == _window) return;
    setState(() => _window = next);
    widget.onWindowChanged?.call(_window);
  }

  @override
  void dispose() {
    _reveal.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant CandleChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.candles, widget.candles)) {
      _scrollBack = 0;
      _window = widget.initialWindow
          .clamp(widget.minWindow, widget.maxWindow)
          .toInt();
    }
    _window = _window.clamp(widget.minWindow, widget.maxWindow).toInt();
    if (oldWidget.tool != widget.tool) {
      _pendingAnchor = null;
      _crossIndex = null;
      _crossY = null;
    }
    final delta = widget.endIndex - oldWidget.endIndex;
    if (delta > 0 && delta <= 2 && _scrollBack == 0) {
      _reveal.forward(from: 0);
    } else if (delta < 0) {
      _reveal.value = 1;
    }
    if (oldWidget.endIndex > widget.endIndex) {
      _scrollBack = 0;
    } else if (widget.endIndex > oldWidget.endIndex && _scrollBack > 0) {
      // 用户正在回看历史时，保持视窗位置不随回放前移
      _scrollBack += widget.endIndex - oldWidget.endIndex;
    }
  }

  void _updateCrosshair(Offset pos, _Geom g) {
    if (!g.priceRect.contains(pos)) {
      setState(() {
        _crossIndex = null;
        _crossY = null;
      });
      return;
    }
    final step = g.slot;
    final idx = (g.start + (pos.dx - g.priceRect.left) / step).floor();
    setState(() {
      _crossIndex = idx.clamp(g.start, g.end).toInt();
      _crossY = pos.dy.clamp(g.priceRect.top, g.priceRect.bottom).toDouble();
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(
          constraints.maxWidth,
          widget.height ?? constraints.maxHeight,
        );
        final g = _Geom.build(
          size: size,
          candles: widget.candles,
          indicators: widget.indicators,
          endIndex: widget.endIndex,
          scrollBack: _scrollBack,
          window: _window,
          showIndicator: widget.pane != IndicatorPane.none,
          intraday: widget.intraday,
          prevClose: widget.prevClose,
        );

        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onScaleStart: (_) {
                  _dragAcc = 0;
                  _scaleBase = _window.toDouble();
                },
                onScaleUpdate: (d) {
                  if (widget.tool != ChartTool.none) return;
                  if (d.pointerCount >= 2) {
                    // 以手势开始时的窗口为基准做阻尼缩放，避免累计 scale 叠加导致过度灵敏
                    if ((d.scale - 1).abs() < .03) return;
                    final damped = math.pow(d.scale, .45).toDouble();
                    final base = _scaleBase > 0
                        ? _scaleBase
                        : _window.toDouble();
                    final next = base / damped;
                    if ((next - _window).abs() >= 1.5) {
                      _setWindow(next.round());
                    }
                    return;
                  }
                  final step = math.max(1.0, g.slot);
                  _dragAcc += d.focalPointDelta.dx;
                  final bars = (_dragAcc / step).truncate();
                  if (bars != 0) {
                    _dragAcc -= bars * step;
                    final maxBack = math.max(0, widget.endIndex - 8);
                    setState(
                      () => _scrollBack = (_scrollBack + bars)
                          .clamp(0, maxBack)
                          .toInt(),
                    );
                  }
                },
                onLongPressStart: (d) => _updateCrosshair(d.localPosition, g),
                onLongPressMoveUpdate: (d) =>
                    _updateCrosshair(d.localPosition, g),
                onLongPressEnd: (_) => setState(() {
                  _crossIndex = null;
                  _crossY = null;
                }),
                onTapUp: (d) {
                  if (widget.tool == ChartTool.none) return;
                  if (!g.priceRect.contains(d.localPosition)) return;
                  final step = g.slot;
                  final idx =
                      (g.start + (d.localPosition.dx - g.priceRect.left) / step)
                          .round();
                  final price = g.priceAt(d.localPosition.dy);
                  final anchor = _pendingAnchor;
                  if (anchor == null) {
                    setState(
                      () => _pendingAnchor = Offset(idx.toDouble(), price),
                    );
                  } else {
                    final startIdx = anchor.dx.round();
                    final startPrice = anchor.dy;
                    if (startIdx == idx) return;
                    widget.onShapeDone?.call(
                      ChartShape(
                        startIndex: startIdx,
                        startPrice: startPrice,
                        endIndex: idx,
                        endPrice: price,
                        fib: widget.tool == ChartTool.fib,
                      ),
                    );
                    setState(() => _pendingAnchor = null);
                  }
                },
                child: AnimatedBuilder(
                  animation: _reveal,
                  builder: (context, _) => CustomPaint(
                    size: size,
                    painter: _CandlePainter(
                      g: g,
                      candles: widget.candles,
                      indicators: widget.indicators,
                      trades: widget.trades,
                      shapes: widget.shapes,
                      pane: widget.pane,
                      avgPrice: widget.avgPrice,
                      crossIndex: _crossIndex,
                      crossY: _crossY,
                      pendingAnchor: _pendingAnchor,
                      reveal: _reveal.value,
                      intraday: widget.intraday,
                      prevClose: widget.prevClose,
                    ),
                  ),
                ),
              ),
            ),
            if (widget.showZoomControls)
              Positioned(
                right: 54,
                top: 6,
                child: Column(
                  children: [
                    _zoomButton(
                      Icons.add_rounded,
                      '放大',
                      () => _setWindow((_window / 1.35).round()),
                    ),
                    const SizedBox(height: 5),
                    _zoomButton(
                      Icons.remove_rounded,
                      '缩小',
                      () => _setWindow((_window * 1.35).round()),
                    ),
                    const SizedBox(height: 5),
                    _zoomButton(
                      Icons.fit_screen_rounded,
                      '全览',
                      () => _setWindow(widget.endIndex + 1),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _zoomButton(IconData icon, String tooltip, VoidCallback onTap) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: AppColors.surfaceGlass,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: AppColors.border),
          ),
          child: Icon(icon, size: 14, color: AppColors.textSecondary),
        ),
      ),
    );
  }
}

class _Geom {
  _Geom({
    required this.priceRect,
    required this.volRect,
    required this.indRect,
    required this.start,
    required this.end,
    required this.minPrice,
    required this.maxPrice,
    required this.maxVolume,
  });

  final Rect priceRect;
  final Rect volRect;
  final Rect indRect;
  final int start;
  final int end;
  final double minPrice;
  final double maxPrice;
  final double maxVolume;

  double get slot => priceRect.width / math.max(1, end - start + 1);

  double xOf(int index) => priceRect.left + (index - start + .5) * slot;

  double yOf(double price) =>
      priceRect.bottom -
      (price - minPrice) /
          math.max(0.0001, maxPrice - minPrice) *
          priceRect.height;

  double priceAt(double y) {
    final ratio = (priceRect.bottom - y) / math.max(1, priceRect.height);
    return minPrice + ratio * (maxPrice - minPrice);
  }

  static _Geom build({
    required Size size,
    required List<Candle> candles,
    required Indicators indicators,
    required int endIndex,
    required int scrollBack,
    required int window,
    required bool showIndicator,
    required bool intraday,
    required double prevClose,
  }) {
    final axisW = intraday ? 62.0 : 50.0;
    final left = 4.0;
    final width = math.max(10.0, size.width - axisW - left);
    final h = size.height;

    final end = (endIndex - scrollBack).clamp(0, candles.length - 1).toInt();
    final start = math.max(0, end - window + 1);

    double minP = double.infinity, maxP = -double.infinity, maxVol = 0;
    for (int i = start; i <= end; i++) {
      final c = candles[i];
      minP = math.min(minP, c.low);
      maxP = math.max(maxP, c.high);
      maxVol = math.max(maxVol, c.volume);
    }
    for (int i = start; i <= end; i++) {
      for (final v in [
        indicators.ma5[i],
        indicators.ma10[i],
        indicators.ma20[i],
        indicators.ma60[i],
        indicators.bollUp[i],
        indicators.bollLow[i],
      ]) {
        if (v != null && v.isFinite) {
          minP = math.min(minP, v);
          maxP = math.max(maxP, v);
        }
      }
    }
    if (!minP.isFinite) {
      minP = 0;
      maxP = 1;
    }
    final pad = (maxP - minP) * .06 + .01;
    minP -= pad;
    maxP += pad;

    final dense = h < 280;
    final bottomBand = dense ? 14.0 : 18.0;
    final usable = math.max(0.0, h - bottomBand);
    final priceTop = dense ? 6.0 : 10.0;
    final gap = dense ? 8.0 : 14.0;

    if (intraday) {
      // 分时图：没有量柱和指标副图，整块高度都给价格线，并以昨收居中。
      if (prevClose > 0) {
        final deviation =
            math.max((maxP - prevClose).abs(), (prevClose - minP).abs()) *
                1.08 +
            .01;
        minP = prevClose - deviation;
        maxP = prevClose + deviation;
      }
      final priceH = math.max(10.0, h - bottomBand - priceTop);
      final bottom = priceTop + priceH;
      return _Geom(
        priceRect: Rect.fromLTWH(left, priceTop, width, priceH),
        volRect: Rect.fromLTWH(left, bottom, width, 0),
        indRect: Rect.fromLTWH(left, bottom, width, 0),
        start: start,
        end: end,
        minPrice: minP,
        maxPrice: maxP,
        maxVolume: 1,
      );
    }

    final priceH = showIndicator ? usable * .50 : usable * .74;
    final volTop = priceTop + priceH + gap;
    final volH = usable * .12;
    final indTop = volTop + volH + gap;
    final indH = showIndicator ? math.max(0.0, usable - indTop) : 0.0;

    return _Geom(
      priceRect: Rect.fromLTWH(left, priceTop, width, priceH),
      volRect: Rect.fromLTWH(left, volTop, width, volH),
      indRect: Rect.fromLTWH(left, indTop, width, showIndicator ? indH : 0),
      start: start,
      end: end,
      minPrice: minP,
      maxPrice: maxP,
      maxVolume: maxVol == 0 ? 1 : maxVol,
    );
  }
}

class _CandlePainter extends CustomPainter {
  _CandlePainter({
    required this.g,
    required this.candles,
    required this.indicators,
    required this.trades,
    required this.shapes,
    required this.pane,
    required this.avgPrice,
    required this.crossIndex,
    required this.crossY,
    required this.pendingAnchor,
    required this.reveal,
    required this.intraday,
    required this.prevClose,
  });

  final _Geom g;
  final List<Candle> candles;
  final Indicators indicators;
  final List<TradeRecord> trades;
  final List<ChartShape> shapes;
  final IndicatorPane pane;
  final double avgPrice;
  final int? crossIndex;
  final double? crossY;
  final Offset? pendingAnchor;
  final double reveal;
  final bool intraday;
  final double prevClose;

  @override
  void paint(Canvas canvas, Size size) {
    if (g.end < g.start) return;
    _paintBackground(canvas, size);
    _paintGrid(canvas);

    final contentBottom = intraday
        ? g.priceRect.bottom
        : (g.indRect.height > 0 ? g.indRect.bottom : g.volRect.bottom);
    final slide = (1 - reveal) * g.slot;
    canvas.save();
    canvas.clipRect(
      Rect.fromLTRB(
        g.priceRect.left,
        g.priceRect.top,
        g.priceRect.right,
        contentBottom,
      ),
    );
    if (slide > .01) canvas.translate(slide, 0);
    _paintCurrentBand(canvas);
    if (intraday) {
      _paintIntraday(canvas);
    } else {
      _paintVolume(canvas);
      _paintCandles(canvas);
      _paintMa(canvas);
    }
    _paintShapes(canvas);
    _paintTrades(canvas);
    _paintAvgPrice(canvas);
    if (!intraday) {
      if (pane == IndicatorPane.macd) _paintMacd(canvas);
      if (pane == IndicatorPane.kdj) _paintKdj(canvas);
      if (pane == IndicatorPane.rsi) _paintRsi(canvas);
    }
    canvas.restore();

    _paintLastPrice(canvas);
    _paintDates(canvas, size);
    _paintPending(canvas);
    _paintCrosshair(canvas);
  }

  void _paintCurrentBand(Canvas canvas) {
    final x = g.xOf(g.end);
    final bottom = intraday ? g.priceRect.bottom : g.volRect.bottom;
    canvas.drawRect(
      Rect.fromLTRB(x - g.slot / 2, g.priceRect.top, x + g.slot / 2, bottom),
      Paint()..color = AppColors.brand.withValues(alpha: .055),
    );
    if (reveal < .999) {
      canvas.drawRect(
        Rect.fromLTRB(x - g.slot / 2, g.priceRect.top, x + g.slot / 2, bottom),
        Paint()..color = AppColors.brand.withValues(alpha: (1 - reveal) * .22),
      );
    }
  }

  void _paintBackground(Canvas canvas, Size size) {
    final bottom = intraday ? g.priceRect.bottom : g.volRect.bottom;
    final rect = Rect.fromLTRB(
      0,
      0,
      size.width,
      math.min(size.height, bottom + 26),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0F141D), Color(0xFF090C11)],
        ).createShader(rect),
    );
  }

  void _paintDates(Canvas canvas, Size size) {
    if (intraday) {
      _paintIntradayDates(canvas, size);
      return;
    }
    final y = size.height - 13;
    final showTime = intraday && (g.end - g.start) <= 360;
    for (final idx in [g.start, (g.start + g.end) ~/ 2, g.end]) {
      final text = showTime
          ? fmtTime(candles[idx].time)
          : fmtDateShort(candles[idx].time);
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: const TextStyle(fontSize: 9.5, color: AppColors.textMuted),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      var x = g.xOf(idx) - tp.width / 2;
      x = x.clamp(g.priceRect.left, g.priceRect.right - tp.width);
      tp.paint(canvas, Offset(x, y));
    }
  }

  void _paintGrid(Canvas canvas) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: .05)
      ..strokeWidth = .6;
    // 图表较矮时减少横向网格，避免价格标签互相重叠
    final rows = g.priceRect.height < 140 ? 2 : 4;
    for (int i = 0; i <= rows; i++) {
      final y = g.priceRect.top + g.priceRect.height / rows * i;
      _dashLine(
        canvas,
        Offset(g.priceRect.left, y),
        Offset(g.priceRect.right, y),
        paint,
        3,
        4,
      );
      final price = g.maxPrice - (g.maxPrice - g.minPrice) / rows * i;
      final label = intraday && prevClose > 0
          ? '${fmtPrice(price)} ${fmtPct((price - prevClose) / prevClose, digits: 1)}'
          : fmtPrice(price);
      _text(
        canvas,
        label,
        Offset(g.priceRect.right + 6, y - 6),
        size: intraday ? 8.5 : 10,
        color: AppColors.textMuted,
      );
    }
    // 当前回放位置高亮由 _paintCurrentBand 绘制
    final bottom = intraday ? g.priceRect.bottom : g.volRect.bottom;
    for (int i = 0; i <= 2; i++) {
      final gx = g.priceRect.left + g.priceRect.width / 6 * (i * 2 + 1);
      _dashLine(
        canvas,
        Offset(gx, g.priceRect.top),
        Offset(gx, bottom),
        paint,
        2,
        6,
      );
    }
  }

  /// 分时图横轴固定展示交易时点，而不是首/中/尾三根K线时间。
  void _paintIntradayDates(Canvas canvas, Size size) {
    const targets = [
      (570, '09:30'),
      (630, '10:30'),
      (690, '11:30'),
      (840, '14:00'),
      (900, '15:00'),
    ];
    final y = size.height - 13;
    for (final (minute, label) in targets) {
      var best = g.start;
      var bestGap = 1 << 30;
      for (int i = g.start; i <= g.end; i++) {
        final candle = candles[i];
        final current = candle.time.hour * 60 + candle.time.minute;
        final gap = (current - minute).abs();
        if (gap < bestGap) {
          bestGap = gap;
          best = i;
        }
      }
      final painter = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(fontSize: 9, color: AppColors.textMuted),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      var x = g.xOf(best) - painter.width / 2;
      x = x.clamp(g.priceRect.left, g.priceRect.right - painter.width);
      painter.paint(canvas, Offset(x, y));
    }
  }

  void _paintCandles(Canvas canvas) {
    final body = math.max(1.4, g.slot * .7);
    for (int i = g.start; i <= g.end; i++) {
      final c = candles[i];
      final color = c.isUp ? AppColors.up : AppColors.down;
      final x = g.xOf(i);
      final yHigh = g.yOf(c.high);
      final yLow = g.yOf(c.low);
      final yOpen = g.yOf(c.open);
      final yClose = g.yOf(c.close);

      final wick = Paint()
        ..color = color.withValues(alpha: .85)
        ..strokeWidth = math.max(1, g.slot * .08);
      canvas.drawLine(Offset(x, yHigh), Offset(x, yLow), wick);

      final top = math.min(yOpen, yClose);
      final height = math.max(1.2, (yClose - yOpen).abs());
      final rect = Rect.fromLTWH(x - body / 2, top, body, height);
      final bodyPaint = Paint()..color = color;
      if (c.isUp) {
        canvas.drawRect(rect, bodyPaint);
      } else {
        canvas.drawRect(rect, bodyPaint..color = color.withValues(alpha: .92));
      }
    }
  }

  void _paintVolume(Canvas canvas) {
    final w = math.max(1.2, g.slot * .64);
    for (int i = g.start; i <= g.end; i++) {
      final c = candles[i];
      final h = c.volume / g.maxVolume * g.volRect.height;
      final rect = Rect.fromLTWH(g.xOf(i) - w / 2, g.volRect.bottom - h, w, h);
      canvas.drawRect(
        rect,
        Paint()
          ..color = (c.isUp ? AppColors.up : AppColors.down).withValues(
            alpha: .42,
          ),
      );
    }
  }

  /// 标准分时形态：价格线 + 日内均价线 + 昨收基准，不绘制量柱和均线。
  void _paintIntraday(Canvas canvas) {
    final line = Path();
    var started = false;
    for (int i = g.start; i <= g.end; i++) {
      final point = Offset(g.xOf(i), g.yOf(candles[i].close));
      if (!started) {
        line.moveTo(point.dx, point.dy);
        started = true;
      } else {
        line.lineTo(point.dx, point.dy);
      }
    }
    if (!started) return;

    final fill = Path.from(line);
    fill.lineTo(g.xOf(g.end), g.priceRect.bottom);
    fill.lineTo(g.xOf(g.start), g.priceRect.bottom);
    fill.close();
    final rect = Rect.fromLTRB(
      g.priceRect.left,
      g.priceRect.top,
      g.priceRect.right,
      g.priceRect.bottom,
    );
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.brand.withValues(alpha: .20),
            AppColors.brand.withValues(alpha: .015),
          ],
        ).createShader(rect),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = const Color(0xFFE6F0FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.35
        ..strokeJoin = StrokeJoin.round,
    );
    _paintIntradayAvg(canvas);
    _paintPrevClose(canvas);
  }

  void _paintIntradayAvg(Canvas canvas) {
    // 日内均价按当日累计成交额 / 成交量计算，最多回溯 48 根（A股一个交易日）。
    final dayStart = math.max(0, g.end - 47);
    final averages = <double>[];
    var amount = 0.0;
    var volume = 0.0;
    for (int i = dayStart; i <= g.end; i++) {
      final candle = candles[i];
      final v = math.max(0.0, candle.volume);
      amount += candle.close * v;
      volume += v;
      averages.add(volume > 0 ? amount / volume : candle.close);
    }
    final path = Path();
    var started = false;
    for (int i = math.max(g.start, dayStart); i <= g.end; i++) {
      final average = averages[i - dayStart];
      final point = Offset(g.xOf(i), g.yOf(average));
      if (!started) {
        path.moveTo(point.dx, point.dy);
        started = true;
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    if (!started) return;
    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.gold.withValues(alpha: .9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  void _paintPrevClose(Canvas canvas) {
    if (prevClose <= 0) return;
    if (prevClose < g.minPrice || prevClose > g.maxPrice) return;
    final y = g.yOf(prevClose);
    _dashLine(
      canvas,
      Offset(g.priceRect.left, y),
      Offset(g.priceRect.right, y),
      Paint()
        ..color = AppColors.textMuted.withValues(alpha: .55)
        ..strokeWidth = .8,
      4,
      4,
    );
  }

  void _paintMa(Canvas canvas) {
    _paintBollBand(canvas);
    _maPath(canvas, indicators.ma60, AppColors.ma60, width: .9, alpha: .7);
    _maPath(canvas, indicators.ma5, AppColors.ma5);
    _maPath(canvas, indicators.ma10, AppColors.ma10);
    // MA20 作为策略线：加粗高亮
    _maPath(canvas, indicators.ma20, AppColors.ma20, width: 1.9, alpha: 1);
  }

  /// BOLL(20,2) 上下轨 + 通道填充
  void _paintBollBand(Canvas canvas) {
    final up = Path();
    final low = Path();
    bool started = false;
    final band = Path();
    final lows = <Offset>[];
    for (int i = g.start; i <= g.end; i++) {
      final u = indicators.bollUp[i];
      final l = indicators.bollLow[i];
      if (u == null || l == null) continue;
      final pu = Offset(g.xOf(i), g.yOf(u));
      final pl = Offset(g.xOf(i), g.yOf(l));
      if (!started) {
        up.moveTo(pu.dx, pu.dy);
        low.moveTo(pl.dx, pl.dy);
        band.moveTo(pu.dx, pu.dy);
        started = true;
      } else {
        up.lineTo(pu.dx, pu.dy);
        low.lineTo(pl.dx, pl.dy);
        band.lineTo(pu.dx, pu.dy);
      }
      lows.add(pl);
    }
    if (!started) return;
    for (int i = lows.length - 1; i >= 0; i--) {
      band.lineTo(lows[i].dx, lows[i].dy);
    }
    band.close();
    canvas.drawPath(
      band,
      Paint()..color = AppColors.bollLine.withValues(alpha: .05),
    );
    final stroke = Paint()
      ..color = AppColors.bollLine.withValues(alpha: .34)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;
    canvas.drawPath(up, stroke);
    canvas.drawPath(
      low,
      stroke..color = AppColors.bollLine.withValues(alpha: .24),
    );
  }

  void _maPath(
    Canvas canvas,
    List<double?> values,
    Color color, {
    double width = 1.1,
    double alpha = .9,
  }) {
    final path = Path();
    bool started = false;
    for (int i = g.start; i <= g.end; i++) {
      final v = values[i];
      if (v == null) continue;
      final p = Offset(g.xOf(i), g.yOf(v));
      if (!started) {
        path.moveTo(p.dx, p.dy);
        started = true;
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    if (started) {
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = width,
      );
    }
  }

  void _paintAvgPrice(Canvas canvas) {
    if (avgPrice <= 0) return;
    if (avgPrice < g.minPrice || avgPrice > g.maxPrice) return;
    final y = g.yOf(avgPrice);
    final color = intraday ? AppColors.brandBright : AppColors.gold;
    final paint = Paint()
      ..color = color.withValues(alpha: .8)
      ..strokeWidth = .9;
    _dashLine(
      canvas,
      Offset(g.priceRect.left, y),
      Offset(g.priceRect.right, y),
      paint,
      4,
      4,
    );
    _text(
      canvas,
      '成本 ${fmtPrice(avgPrice)}',
      Offset(g.priceRect.left + 3, y - 13),
      size: 9.5,
      color: color,
    );
  }

  void _paintLastPrice(Canvas canvas) {
    final c = candles[g.end];
    final reference = intraday && prevClose > 0
        ? prevClose
        : (g.end > 0 ? candles[g.end - 1].close : c.close);
    final color = c.close >= reference ? AppColors.up : AppColors.down;
    final y = g
        .yOf(c.close)
        .clamp(g.priceRect.top, g.priceRect.bottom)
        .toDouble();
    final paint = Paint()
      ..color = color.withValues(alpha: .55)
      ..strokeWidth = .8;
    _dashLine(
      canvas,
      Offset(g.priceRect.left, y),
      Offset(g.priceRect.right, y),
      paint,
      2,
      3,
    );

    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(g.priceRect.right + 2, y - 8.5, 48, 17),
      const Radius.circular(3),
    );
    canvas.drawRRect(rect, Paint()..color = color);
    _text(
      canvas,
      fmtPrice(c.close),
      Offset(g.priceRect.right + 6, y - 7.5),
      size: 10,
      color: Colors.white,
      bold: true,
    );
  }

  void _paintShapes(Canvas canvas) {
    canvas.save();
    canvas.clipRect(g.priceRect);
    for (final shape in shapes) {
      if (shape.fib) {
        _paintFib(canvas, shape);
      } else {
        _paintTrend(canvas, shape);
      }
    }
    canvas.restore();
  }

  void _paintTrend(Canvas canvas, ChartShape shape) {
    final p1 = Offset(g.xOf(shape.startIndex), g.yOf(shape.startPrice));
    final p2 = Offset(g.xOf(shape.endIndex), g.yOf(shape.endPrice));
    final dx = p2.dx - p1.dx;
    final dy = p2.dy - p1.dy;
    if (dx.abs() < .001) return;
    final k = dy / dx;
    final x1 = g.priceRect.left - 4;
    final x2 = g.priceRect.right + 4;
    final y1 = p1.dy + (x1 - p1.dx) * k;
    final y2 = p1.dy + (x2 - p1.dx) * k;
    canvas.drawLine(
      Offset(x1, y1),
      Offset(x2, y2),
      Paint()
        ..color = AppColors.brand.withValues(alpha: .9)
        ..strokeWidth = 1.2,
    );
    canvas.drawCircle(p1, 2.6, Paint()..color = AppColors.brand);
    canvas.drawCircle(p2, 2.6, Paint()..color = AppColors.brand);
  }

  void _paintFib(Canvas canvas, ChartShape shape) {
    final levels = const [0.0, .382, .5, .618, 1.0];
    final high = math.max(shape.startPrice, shape.endPrice);
    final low = math.min(shape.startPrice, shape.endPrice);
    final paint = Paint()
      ..color = AppColors.brand.withValues(alpha: .75)
      ..strokeWidth = .8;
    for (final lv in levels) {
      final price = low + (high - low) * lv;
      final y = g.yOf(price);
      _dashLine(
        canvas,
        Offset(g.priceRect.left, y),
        Offset(g.priceRect.right, y),
        paint,
        4,
        4,
      );
      _text(
        canvas,
        '${(lv * 100).toStringAsFixed(1)}%  ${fmtPrice(price)}',
        Offset(g.priceRect.left + 4, y - 12),
        size: 9.5,
        color: AppColors.brand.withValues(alpha: .95),
      );
    }
  }

  void _paintTrades(Canvas canvas) {
    for (final t in trades) {
      if (t.barIndex < g.start || t.barIndex > g.end) continue;
      final c = candles[t.barIndex];
      final isBuy = t.isBuy;
      final color = isBuy ? AppColors.up : AppColors.down;
      final x = g.xOf(t.barIndex);
      final y = isBuy ? g.yOf(c.low) + 7 : g.yOf(c.high) - 7;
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
      _text(
        canvas,
        isBuy ? 'B' : 'S',
        Offset(x - 2.8, isBuy ? y + 5 : y - 15),
        size: 9,
        color: color,
        bold: true,
      );
    }
  }

  void _paintMacd(Canvas canvas) {
    final rect = g.indRect;
    if (rect.height <= 4) return;
    double maxV = 0.0001, minV = -0.0001;
    for (int i = g.start; i <= g.end; i++) {
      final m = indicators.macd[i];
      maxV = math.max(maxV, math.max(m.dif, math.max(m.dea, m.hist)));
      minV = math.min(minV, math.min(m.dif, math.min(m.dea, m.hist)));
    }
    final pad = (maxV - minV) * .12 + .001;
    maxV += pad;
    minV -= pad;
    double yOf(double v) =>
        rect.bottom - (v - minV) / (maxV - minV) * rect.height;

    final zeroY = yOf(0);
    _dashLine(
      canvas,
      Offset(rect.left, zeroY),
      Offset(rect.right, zeroY),
      Paint()..color = AppColors.border,
      3,
      3,
    );

    final w = math.max(1.0, g.slot * .5);
    for (int i = g.start; i <= g.end; i++) {
      final h = indicators.macd[i].hist;
      final y = yOf(h);
      canvas.drawRect(
        Rect.fromLTRB(
          g.xOf(i) - w / 2,
          math.min(y, zeroY),
          g.xOf(i) + w / 2,
          math.max(y, zeroY),
        ),
        Paint()
          ..color = (h >= 0 ? AppColors.up : AppColors.down).withValues(
            alpha: .65,
          ),
      );
    }
    _line(
      canvas,
      g.start,
      g.end,
      (i) => yOf(indicators.macd[i].dif),
      AppColors.ma5,
    );
    _line(
      canvas,
      g.start,
      g.end,
      (i) => yOf(indicators.macd[i].dea),
      AppColors.ma10,
    );
    _text(
      canvas,
      'MACD(12,26,9)',
      Offset(rect.left + 2, rect.top - 12),
      size: 10,
      color: AppColors.textMuted,
    );
  }

  void _paintKdj(Canvas canvas) {
    final rect = g.indRect;
    if (rect.height <= 4) return;
    double minV = 0, maxV = 100;
    for (int i = g.start; i <= g.end; i++) {
      final k = indicators.kdj[i];
      minV = math.min(minV, math.min(k.k, math.min(k.d, k.j)));
      maxV = math.max(maxV, math.max(k.k, math.max(k.d, k.j)));
    }
    double yOf(double v) =>
        rect.bottom - (v - minV) / math.max(1, maxV - minV) * rect.height;

    for (final lv in [20.0, 80.0]) {
      final y = yOf(lv);
      _dashLine(
        canvas,
        Offset(rect.left, y),
        Offset(rect.right, y),
        Paint()..color = AppColors.borderSoft,
        3,
        3,
      );
    }
    _line(
      canvas,
      g.start,
      g.end,
      (i) => yOf(indicators.kdj[i].k),
      AppColors.ma5,
    );
    _line(
      canvas,
      g.start,
      g.end,
      (i) => yOf(indicators.kdj[i].d),
      AppColors.ma10,
    );
    _line(
      canvas,
      g.start,
      g.end,
      (i) => yOf(indicators.kdj[i].j.clamp(minV, maxV).toDouble()),
      AppColors.ma20,
    );
    final last = indicators.kdj[g.end];
    _text(
      canvas,
      'KDJ  K${last.k.toStringAsFixed(1)}  D${last.d.toStringAsFixed(1)}',
      Offset(rect.left + 2, rect.top - 12),
      size: 10,
      color: AppColors.textMuted,
    );
  }

  void _paintRsi(Canvas canvas) {
    final rect = g.indRect;
    if (rect.height <= 4) return;
    double yOf(double v) => rect.bottom - (v.clamp(0, 100) / 100) * rect.height;
    for (final lv in [30.0, 70.0]) {
      final y = yOf(lv);
      _dashLine(
        canvas,
        Offset(rect.left, y),
        Offset(rect.right, y),
        Paint()..color = AppColors.borderSoft,
        3,
        3,
      );
    }
    _line(
      canvas,
      g.start,
      g.end,
      (i) => yOf(indicators.rsi[i] ?? 50),
      AppColors.ma5,
    );
    double last = 50;
    for (int i = g.end; i >= g.start; i--) {
      final v = indicators.rsi[i];
      if (v != null) {
        last = v;
        break;
      }
    }
    _text(
      canvas,
      'RSI(14)  ${last.toStringAsFixed(1)}',
      Offset(rect.left + 2, rect.top - 12),
      size: 10,
      color: AppColors.textMuted,
    );
  }

  void _line(
    Canvas canvas,
    int from,
    int to,
    double Function(int) yOf,
    Color color,
  ) {
    final path = Path();
    for (int i = from; i <= to; i++) {
      final p = Offset(g.xOf(i), yOf(i));
      i == from ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  void _paintPending(Canvas canvas) {
    final anchor = pendingAnchor;
    if (anchor == null) return;
    final p = Offset(g.xOf(anchor.dx.round()), g.yOf(anchor.dy));
    canvas.drawCircle(
      p,
      4,
      Paint()..color = AppColors.brand.withValues(alpha: .25),
    );
    canvas.drawCircle(p, 2, Paint()..color = AppColors.brand);
    _dashLine(
      canvas,
      Offset(g.priceRect.left, p.dy),
      Offset(g.priceRect.right, p.dy),
      Paint()..color = AppColors.brand.withValues(alpha: .5),
      3,
      4,
    );
  }

  void _paintCrosshair(Canvas canvas) {
    final idx = crossIndex;
    if (idx == null || idx < g.start || idx > g.end) return;
    final x = g.xOf(idx);
    final bottom = g.indRect.height > 0 ? g.indRect.bottom : g.volRect.bottom;
    final paint = Paint()
      ..color = AppColors.textSecondary.withValues(alpha: .5)
      ..strokeWidth = .7;
    _dashLine(
      canvas,
      Offset(x, g.priceRect.top),
      Offset(x, bottom),
      paint,
      3,
      3,
    );

    final y = crossY;
    if (y != null) {
      _dashLine(
        canvas,
        Offset(g.priceRect.left, y),
        Offset(g.priceRect.right, y),
        paint,
        3,
        3,
      );
      final price = g.priceAt(y);
      final tag = RRect.fromRectAndRadius(
        Rect.fromLTWH(g.priceRect.right + 2, y - 8.5, 47, 17),
        const Radius.circular(3),
      );
      canvas.drawRRect(tag, Paint()..color = AppColors.surfaceHigh);
      _text(
        canvas,
        fmtPrice(price),
        Offset(g.priceRect.right + 6, y - 7.5),
        size: 10,
        color: AppColors.textPrimary,
      );
    }

    final c = candles[idx];
    final prevClose = idx > 0 ? candles[idx - 1].close : c.open;
    final chg = prevClose == 0 ? 0.0 : (c.close - prevClose) / prevClose;
    final color = AppColors.byChange(chg);

    const boxW = 178.0;
    const boxH = 102.0;
    var left = x + 12;
    if (left + boxW > g.priceRect.right) left = x - boxW - 12;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(left, g.priceRect.top + 8, boxW, boxH),
      const Radius.circular(10),
    );
    canvas.drawRRect(rect, Paint()..color = const Color(0xF20B0F16));
    canvas.drawRRect(
      rect,
      Paint()
        ..color = Colors.white.withValues(alpha: .09)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8,
    );

    final rows = <(String, String, Color)>[
      (
        intraday ? '时间' : '日期',
        intraday ? '${fmtDate(c.time)} ${fmtTime(c.time)}' : fmtDate(c.time),
        AppColors.textSecondary,
      ),
      ('开盘', fmtPrice(c.open), AppColors.textPrimary),
      ('收盘', fmtPrice(c.close), color),
      (
        '最高/最低',
        '${fmtPrice(c.high)} / ${fmtPrice(c.low)}',
        AppColors.textPrimary,
      ),
      ('涨跌', fmtPct(chg), color),
      ('成交量', fmtCompact(c.volume), AppColors.textSecondary),
    ];
    for (int i = 0; i < rows.length; i++) {
      final ty = rect.top + 9 + i * 14.2;
      _text(
        canvas,
        rows[i].$1,
        Offset(rect.left + 10, ty),
        size: 9.5,
        color: AppColors.textMuted,
      );
      _text(
        canvas,
        rows[i].$2,
        Offset(rect.left + 58, ty),
        size: 9.5,
        color: rows[i].$3,
      );
    }
  }

  void _dashLine(
    Canvas canvas,
    Offset a,
    Offset b,
    Paint paint,
    double dash,
    double gap,
  ) {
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

  void _text(
    Canvas canvas,
    String text,
    Offset pos, {
    double size = 10,
    Color color = Colors.white,
    bool bold = false,
  }) {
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
  bool shouldRepaint(covariant _CandlePainter oldDelegate) => true;
}
