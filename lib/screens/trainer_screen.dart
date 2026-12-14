import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_theme.dart';
import '../core/format.dart';
import '../core/ui.dart';
import '../data/indicators.dart';
import '../data/repository.dart';
import '../engine/replay_engine.dart';
import '../engine/training_log.dart';
import '../models/models.dart';
import '../services/user_store.dart';
import '../widgets/candle_chart.dart';
import 'review_screen.dart';

Future<void> startTraining(
  BuildContext context, {
  String? code,
  String? strategyId,
  TrainingMode mode = TrainingMode.daily,
}) {
  return Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => TrainerScreen(code: code, strategyId: strategyId, mode: mode),
  ));
}

class TrainerScreen extends StatefulWidget {
  const TrainerScreen({super.key, this.code, this.strategyId, this.mode = TrainingMode.daily});

  final String? code;
  final String? strategyId;
  final TrainingMode mode;

  @override
  State<TrainerScreen> createState() => _TrainerScreenState();
}

class _TrainerScreenState extends State<TrainerScreen> {
  ReplayEngine? _engine;
  Object? _error;
  ChartTool _tool = ChartTool.none;
  IndicatorPane _pane = IndicatorPane.macd;
  final List<ChartShape> _shapes = [];
  bool _immersive = false;
  bool _intradayDailyView = false;
  bool _finishing = false;
  bool _allowPop = false;
  double _ratio = .5;
  late TrainingMode _mode = widget.mode;
  late final String _sessionId =
      'S${DateTime.now().millisecondsSinceEpoch.toRadixString(36).toUpperCase()}';

  String? _flashText;
  Color _flashColor = AppColors.textPrimary;
  Timer? _flashTimer;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final old = _engine;
    setState(() {
      _engine = null;
      _error = null;
    });
    old?.dispose();
    try {
      final session = await MarketRepository.buildSession(
        code: widget.code,
        strategyId: widget.strategyId,
        mode: _mode,
      );
      if (!mounted) return;
      final engine = ReplayEngine(session: session);
      engine.onEnd = () => _scheduleAutoFinish(engine);
      setState(() {
        _engine = engine;
        _intradayDailyView = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    }
  }

  Future<void> _switchMode(TrainingMode mode) async {
    if (mode == _mode) return;
    setState(() {
      _mode = mode;
      _tool = ChartTool.none;
      _pane = IndicatorPane.macd;
      _intradayDailyView = false;
      _shapes.clear();
      _crossFlash();
    });
    await _load();
  }

  void _crossFlash() {
    _flashTimer?.cancel();
    _flashText = null;
  }

  @override
  void dispose() {
    _flashTimer?.cancel();
    _engine?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final engine = _engine;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): () => _engine?.togglePlay(),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () {
          final e = _engine;
          if (e != null && e.barsLeft > 0 && !e.isPlaying) e.step(1);
        },
        const SingleActivator(LogicalKeyboardKey.keyB): () {
          final e = _engine;
          if (e != null && e.allowTrading) _trade(e, TradeAction.buy);
        },
        const SingleActivator(LogicalKeyboardKey.keyS): () {
          final e = _engine;
          if (e != null && e.allowTrading) _trade(e, TradeAction.sell);
        },
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_immersive) setState(() => _immersive = false);
        },
      },
      child: Focus(
        autofocus: true,
        child: PopScope(
          canPop: _allowPop,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;
            final current = _engine;
            if (current != null) _confirmExit(current);
          },
          child: Scaffold(
            body: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, -.9),
                  radius: 1.15,
                  colors: [Color(0xFF16203A), AppColors.bgSoft, AppColors.bg],
                  stops: [0, .55, 1],
                ),
              ),
              child: SafeArea(
                child: engine == null ? _placeholder() : _loadedBody(engine),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _loadedBody(ReplayEngine engine) {
    return AnimatedBuilder(
      animation: engine,
      builder: (context, _) => _content(engine),
    );
  }

  Widget _content(ReplayEngine engine) {
    return LayoutBuilder(builder: (context, c) {
      // 视口偏矮时切换紧凑布局，保证图表仍有足够高度
      final compact = c.maxHeight < 720;
      final wide = c.maxWidth >= 900;
      return Stack(
        children: [
          Column(
            children: [
              if (!_immersive) _topBar(engine, compact: compact),
              if (!_immersive) _toolbar(engine, compact: compact),
              Expanded(child: _chart(engine, compact: compact)),
              _deck(engine, wide: wide),
            ],
          ),
          if (_immersive)
            Positioned(
              top: 10,
              right: 14,
              child: GlassChip(
                label: '退出全屏',
                icon: Icons.fullscreen_exit_rounded,
                onTap: () => setState(() => _immersive = false),
              ),
            ),
        ],
      );
    });
  }

  Widget _placeholder() {
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 36, color: AppColors.textMuted),
            const SizedBox(height: 14),
            const Text('行情加载失败', style: AppText.title),
            const SizedBox(height: 16),
            OutlinedButton(onPressed: _load, child: const Text('重新加载')),
          ],
        ),
      );
    }
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.brand),
          ),
          SizedBox(height: 16),
          Text('正在准备训练行情…', style: AppText.label),
        ],
      ),
    );
  }

  // ---------- 顶部 ----------

  Widget _topBar(ReplayEngine engine, {required bool compact}) {
    final ins = engine.session.instrument;
    return Padding(
      padding: EdgeInsets.fromLTRB(12, compact ? 4 : 6, 16, 2),
      child: Row(
        children: [
          RoundIconButton(
            icon: Icons.arrow_back_ios_new_rounded,
            size: compact ? 34 : 38,
            tooltip: '返回',
            onTap: () => _confirmExit(engine),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(ins.name,
                          style: TextStyle(
                              fontSize: compact ? 15.5 : 17,
                              fontWeight: FontWeight.w700),
                          overflow: TextOverflow.ellipsis),
                    ),
                    const SizedBox(width: 6),
                    Text(ins.code,
                        style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textMuted,
                            fontFeatures: [FontFeature.tabularFigures()])),
                  ],
                ),
                if (!compact) ...[
                  const SizedBox(height: 2),
                  Text(
                    '${ins.sector} · ${engine.session.source} · ${fmtDate(engine.candles[engine.startIndex].time)} 起',
                    style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Pressable(
            onTap: () => _finish(engine),
            child: Container(
              padding: EdgeInsets.symmetric(
                  horizontal: compact ? 11 : 14, vertical: compact ? 6 : 8),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: AppColors.borderSoft),
              ),
              child: const Text('结束',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _toolbar(ReplayEngine engine, {required bool compact}) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, compact ? 2 : 4, 12, compact ? 2 : 4),
      child: Row(
        children: [
          GlassChip(
            label: '日线',
            compact: true,
            selected: !engine.isIntraday,
            onTap: () => _switchMode(TrainingMode.daily),
          ),
          const SizedBox(width: 6),
          GlassChip(
            label: '分时',
            compact: true,
            selected: engine.isIntraday,
            onTap: () => _switchMode(TrainingMode.intraday),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              engine.isIntraday
                  ? '第 ${engine.dayNumber} 天 · 第 ${engine.sliceInDay}/${engine.session.slicesPerDay} 根'
                  : '剩 ${engine.barsLeft} 根',
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 10,
                  color: AppColors.textMuted,
                  fontFeatures: [FontFeature.tabularFigures()]),
            ),
          ),
          const SizedBox(width: 6),
          if (!engine.isIntraday) ...[
            RoundIconButton(
              icon: Icons.tune_rounded,
              size: compact ? 30 : 34,
              tooltip: '指标与画线',
              onTap: () => _openTools(engine),
            ),
            const SizedBox(width: 6),
          ],
          RoundIconButton(
            icon: Icons.fullscreen_rounded,
            size: compact ? 30 : 34,
            tooltip: '沉浸模式',
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _immersive = true);
            },
          ),
        ],
      ),
    );
  }

  // ---------- 图表 ----------

  List<TradeRecord> _displayTrades(ReplayEngine engine) {
    final s = engine.session;
    return engine.trades
        .map((t) => TradeRecord(
              barIndex: s.displayIndexOf(t.barIndex),
              time: t.time,
              action: t.action,
              price: t.price,
              qty: t.qty,
            ))
        .toList();
  }

  List<TradeRecord> _dailyTrades(ReplayEngine engine) {
    final daily = engine.session.dayCandles;
    return engine.trades.map((t) {
      var idx = daily.lastIndexWhere((c) => !c.time.isAfter(t.time));
      if (idx < 0) idx = 0;
      return TradeRecord(
        barIndex: idx,
        time: t.time,
        action: t.action,
        price: t.price,
        qty: t.qty,
      );
    }).toList();
  }

  Widget _buildChart(ReplayEngine engine) {
    final session = engine.session;
    if (!engine.isIntraday) {
      return CandleChart(
        key: const ValueKey('daily-context'),
        candles: session.displayCandles,
        indicators: session.displayIndicators,
        endIndex: session.displayIndexOf(engine.cursor),
        trades: _displayTrades(engine),
        shapes: _shapes,
        tool: _tool,
        pane: _pane,
        avgPrice: engine.avgPrice,
        onShapeDone: (shape) => setState(() => _shapes.add(shape)),
        initialWindow: 242,
        minWindow: 40,
        maxWindow: 2200,
        showZoomControls: true,
      );
    }
    if (_intradayDailyView && session.hasDailyContext) {
      return CandleChart(
        key: const ValueKey('intraday-daily'),
        candles: session.dayCandles,
        indicators: session.dayIndicators,
        endIndex: session.dailyIndexOf(engine.dayIndex),
        trades: _dailyTrades(engine),
        shapes: const [],
        tool: ChartTool.none,
        pane: _pane,
        avgPrice: engine.avgPrice,
        initialWindow: 242,
        minWindow: 12,
        maxWindow: 2200,
        showZoomControls: true,
        onWindowChanged: (window) {
          if (window <= 20) setState(() => _intradayDailyView = false);
        },
      );
    }
    return CandleChart(
      key: const ValueKey('intraday-5m'),
      candles: session.displayCandles,
      indicators: session.displayIndicators,
      endIndex: session.displayIndexOf(engine.cursor),
      trades: _displayTrades(engine),
      shapes: _shapes,
      tool: _tool,
      pane: _pane,
      avgPrice: engine.avgPrice,
      onShapeDone: (shape) => setState(() => _shapes.add(shape)),
      initialWindow: 48,
      minWindow: 12,
      maxWindow: 480,
      intraday: true,
      showZoomControls: true,
      onWindowChanged: (window) {
        if (window >= 240 && session.hasDailyContext && !_intradayDailyView) {
          setState(() => _intradayDailyView = true);
        }
      },
    );
  }

  Widget _timeframeChip() {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _intradayDailyView = !_intradayDailyView);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.surfaceGlass,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _intradayDailyView
                  ? Icons.calendar_today_rounded
                  : Icons.show_chart_rounded,
              size: 12,
              color: AppColors.gold,
            ),
            const SizedBox(width: 4),
            Text(_intradayDailyView ? '日线' : '5分钟',
                style: const TextStyle(
                    fontSize: 10.5, color: AppColors.textSecondary)),
            const SizedBox(width: 3),
            const Icon(Icons.unfold_more_rounded,
                size: 12, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }

  ({Indicators ind, int index}) _indicatorRef(ReplayEngine engine) {
    final useDay = engine.isIntraday && _intradayDailyView;
    final ind = useDay ? engine.session.dayIndicators : engine.session.displayIndicators;
    final raw = engine.isIntraday
        ? (_intradayDailyView
            ? engine.session.dailyIndexOf(engine.dayIndex)
            : engine.session.displayIndexOf(engine.cursor))
        : engine.session.displayIndexOf(engine.cursor);
    return (ind: ind, index: raw.clamp(0, ind.ma5.length - 1));
  }

  Widget _paneChip(String label, IndicatorPane pane, {bool small = false}) {
    final selected = _pane == pane;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _pane = pane);
      },
      child: Container(
        margin: EdgeInsets.only(right: small ? 4 : 6),
        padding: EdgeInsets.symmetric(
            horizontal: small ? 6 : 9, vertical: small ? 2 : 4),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.brand.withValues(alpha: .22)
              : AppColors.surfaceGlass,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: selected ? AppColors.brand : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: small ? 9 : 10.5,
            fontWeight: FontWeight.w600,
            color: selected ? AppColors.brandBright : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _indicatorBar(ReplayEngine engine) {
    final ref = _indicatorRef(engine);
    final bollUp = ref.ind.bollUp[ref.index];
    final bollLow = ref.ind.bollLow[ref.index];
    final bollText = (bollUp == null || bollLow == null)
        ? 'BOLL(20,2)'
        : 'BOLL 上 ${fmtPrice(bollUp)} · 下 ${fmtPrice(bollLow)}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 2, 10, 8),
      child: Row(
        children: [
          _paneChip('MACD', IndicatorPane.macd),
          _paneChip('KDJ', IndicatorPane.kdj),
          _paneChip('RSI', IndicatorPane.rsi),
          const Spacer(),
          Flexible(
            child: Text(
              bollText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 9,
                  color: AppColors.textMuted,
                  fontFeatures: [FontFeature.tabularFigures()]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _compactFooter(ReplayEngine engine) {
    final ref = _indicatorRef(engine);
    final i = ref.index;
    final ind = ref.ind;
    Widget item(String label, double? v, Color color) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 6, height: 2, color: color),
            const SizedBox(width: 3),
            Text(label,
                style: TextStyle(
                    fontSize: 9, color: color, fontWeight: FontWeight.w500)),
            const SizedBox(width: 2),
            Text(v == null ? '--' : fmtPrice(v),
                style: TextStyle(
                    fontSize: 9,
                    color: color.withValues(alpha: .85),
                    fontFeatures: const [FontFeature.tabularFigures()])),
          ],
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 1, 8, 3),
      child: Row(
        children: [
          item('MA5', ind.ma5[i], AppColors.ma5),
          const SizedBox(width: 7),
          item('MA20', ind.ma20[i], AppColors.ma20),
          const SizedBox(width: 7),
          item('MA60', ind.ma60[i], AppColors.ma60),
          const Spacer(),
          _paneChip('MACD', IndicatorPane.macd, small: true),
          _paneChip('KDJ', IndicatorPane.kdj, small: true),
          _paneChip('RSI', IndicatorPane.rsi, small: true),
        ],
      ),
    );
  }

  Widget _chart(ReplayEngine engine, {required bool compact}) {
    return Stack(
      children: [
        Positioned.fill(
          child: Column(
            children: [
              Expanded(child: _buildChart(engine)),
              if (compact)
                _compactFooter(engine)
              else ...[
                _chartLegend(engine),
                _indicatorBar(engine),
              ],
            ],
          ),
        ),
        Positioned(
          top: 8,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: _flashText == null
                    ? const SizedBox(key: ValueKey('empty'))
                    : Container(
                        key: ValueKey('$_flashText${engine.cursor}'),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceGlass,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: _flashColor.withValues(alpha: .45)),
                        ),
                        child: Text(_flashText!,
                            style: TextStyle(
                                fontSize: 11.5,
                                color: _flashColor,
                                fontWeight: FontWeight.w600,
                                fontFeatures: const [FontFeature.tabularFigures()])),
                      ),
              ),
            ),
          ),
        ),
        if (engine.isIntraday && engine.session.hasDailyContext)
          Positioned(
            top: 8,
            left: 10,
            child: _timeframeChip(),
          ),
      ],
    );
  }

  Widget _intradayLegend(ReplayEngine engine) {
    final start = engine.dayStartIndex;
    double pv = 0;
    double vol = 0;
    for (int i = start; i <= engine.cursor; i++) {
      pv += engine.candles[i].close * engine.candles[i].volume;
      vol += engine.candles[i].volume;
    }
    final avg = vol == 0 ? engine.current.close : pv / vol;
    final chg =
        engine.prevClose == 0 ? 0.0 : (engine.current.close - engine.prevClose) / engine.prevClose;
    final color = AppColors.byChange(chg);
    Widget item(String label, String value, Color c) => Expanded(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
              const SizedBox(width: 4),
              Flexible(
                child: Text(value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 10,
                        color: c,
                        fontFeatures: const [FontFeature.tabularFigures()])),
              ),
            ],
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        children: [
          item('昨收', fmtPrice(engine.prevClose), AppColors.textSecondary),
          item('均价', fmtPrice(avg), AppColors.gold),
          item('涨跌', fmtPct(chg), color),
          item('量', fmtCompact(vol), AppColors.textSecondary),
        ],
      ),
    );
  }

  Widget _chartLegend(ReplayEngine engine) {
    final ref = _indicatorRef(engine);
    final ind = ref.ind;
    final i = ref.index;

    Widget item(String label, double? v, Color color, {bool strong = false}) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 8, height: strong ? 3 : 2, color: color),
            const SizedBox(width: 4),
            Text(label,
                style: TextStyle(
                    fontSize: 9.5,
                    color: color,
                    fontWeight: strong ? FontWeight.w700 : FontWeight.w500)),
            const SizedBox(width: 3),
            Flexible(
              child: Text(v == null ? '--' : fmtPrice(v),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 9.5,
                      color: color.withValues(alpha: strong ? 1 : .8),
                      fontWeight: strong ? FontWeight.w600 : FontWeight.w400,
                      fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ],
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (engine.isIntraday) _intradayLegend(engine),
          Row(
            children: [
              Expanded(child: item('MA5', ind.ma5[i], AppColors.ma5)),
              const SizedBox(width: 6),
              Expanded(child: item('MA10', ind.ma10[i], AppColors.ma10)),
              const SizedBox(width: 6),
              Expanded(
                  child: item('MA20', ind.ma20[i], AppColors.ma20, strong: true)),
              const SizedBox(width: 6),
              Expanded(child: item('MA60', ind.ma60[i], AppColors.ma60)),
            ],
          ),
        ],
      ),
    );
  }

  // ---------- 底部控制台 ----------

  Widget _deck(ReplayEngine engine, {bool wide = false}) {
    return Container(
      decoration: BoxDecoration(
        gradient: AppColors.deckGradient,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: Colors.white.withValues(alpha: .08))),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .5),
            blurRadius: 28,
            offset: const Offset(0, -10),
          ),
        ],
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _progressRow(engine),
                const SizedBox(height: 8),
                _ratioRow(engine),
                const SizedBox(height: 7),
                _positionLine(engine),
                const SizedBox(height: 8),
                _actionRow(engine),
                if (wide)
                  const Padding(
                    padding: EdgeInsets.only(top: 7),
                    child: Text(
                      '快捷键：空格 播放/暂停 · → 下一根 · B 买入 · S 卖出 · Esc 退出沉浸',
                      style: TextStyle(fontSize: 9.5, color: AppColors.textMuted),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _positionLine(ReplayEngine engine) {
    final hasPos = engine.hasPosition;
    final pnl = engine.floatingPnl;
    final pnlPct = engine.holdCost == 0 ? 0.0 : pnl / engine.holdCost;
    final pnlColor = pnl >= 0 ? AppColors.up : AppColors.down;
    return Row(
      children: [
        Expanded(
          child: Text(
            hasPos
                ? '持仓 ${engine.position.abs().round()} 股${engine.position < 0 ? '（空）' : ''} · 成本 ${fmtPrice(engine.avgPrice)} · 可卖 ${engine.availablePosition.round()} 股'
                    '${engine.position > 0 && engine.availablePosition + .001 < engine.position ? ' · T+1 明日可卖' : ''}'
                : '持仓 0 股 · 可用 ${fmtCompact(engine.cash)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontSize: 10,
                color: AppColors.textMuted,
                fontFeatures: [FontFeature.tabularFigures()]),
          ),
        ),
        if (hasPos) ...[
          const SizedBox(width: 6),
          Text(
            '${pnl >= 0 ? '+' : ''}${fmtMoney(pnl)} ${fmtPct(pnlPct, digits: 1)}',
            style: TextStyle(
                fontSize: 10,
                color: pnlColor,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ],
      ],
    );
  }

  Widget _progressRow(ReplayEngine engine) {
    final total = engine.barsPlayed + engine.barsLeft + 1;
    final playing = engine.isPlaying;
    return Row(
      children: [
        Pressable(
          onTap: engine.togglePlay,
          scale: .92,
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              gradient: AppColors.brandGradient,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: AppColors.brand.withValues(alpha: .35),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                color: Colors.white, size: 22),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0, end: engine.progress),
                  duration: const Duration(milliseconds: 220),
                  builder: (_, v, _) => LinearProgressIndicator(
                    value: v,
                    minHeight: 4,
                    backgroundColor: Colors.white.withValues(alpha: .06),
                    valueColor: const AlwaysStoppedAnimation(AppColors.brand),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                engine.barsLeft == 0
                    ? '已回放到最新'
                    : engine.isIntraday
                        ? '已回放 ${engine.barsPlayed} / $total 根 · 第 ${engine.dayNumber} 天'
                        : '已回放 ${engine.barsPlayed} / $total 根',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 9.5, color: AppColors.textMuted),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        if (engine.isIntraday)
          Container(
            width: 40,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.surface.withValues(alpha: .7),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: AppColors.borderSoft),
            ),
            child: const Text('5 秒',
                style: TextStyle(fontSize: 10, color: AppColors.textSecondary)),
          )
        else
          PopupMenuButton<double>(
            initialValue: engine.speed,
            onSelected: engine.setSpeed,
            color: AppColors.surfaceHigh,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 1, child: Text('1x 慢速', style: TextStyle(fontSize: 12.5))),
              PopupMenuItem(value: 2, child: Text('2x 标准', style: TextStyle(fontSize: 12.5))),
              PopupMenuItem(value: 4, child: Text('4x 快速', style: TextStyle(fontSize: 12.5))),
            ],
            child: Container(
              width: 40,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.surface.withValues(alpha: .7),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: AppColors.borderSoft),
              ),
              child: Text('${engine.speed.toStringAsFixed(0)}x',
                  style: const TextStyle(fontSize: 10.5, color: AppColors.textSecondary)),
            ),
          ),
        const SizedBox(width: 6),
        Pressable(
          onTap: engine.barsLeft <= 0
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  if (playing) {
                    engine.stop();
                    setState(() {});
                  } else {
                    engine.step(1);
                  }
                },
          child: AnimatedOpacity(
            opacity: engine.barsLeft <= 0 ? .35 : 1,
            duration: const Duration(milliseconds: 150),
            child: Container(
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 9),
              decoration: BoxDecoration(
                color: AppColors.brand.withValues(alpha: .14),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: AppColors.brand.withValues(alpha: .35)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(playing ? Icons.pause_rounded : Icons.skip_next_rounded,
                      size: 14, color: AppColors.brandBright),
                  const SizedBox(width: 2),
                  Text(playing ? '暂停' : '下一根',
                      style: const TextStyle(
                          fontSize: 10, color: AppColors.brandBright)),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _ratioRow(ReplayEngine engine) {
    const options = [(.25, '1/4'), (.33, '1/3'), (.5, '1/2')];
    const accent = AppColors.gold;
    final qty = engine.maxBuyQty(ratio: _ratio);
    return Row(
      children: [
        const Text('仓位', style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
        const SizedBox(width: 6),
        ...options.map((o) {
          final selected = (_ratio - o.$1).abs() < .02;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Pressable(
                onTap: () => setState(() => _ratio = o.$1),
                child: Container(
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected
                        ? accent.withValues(alpha: .15)
                        : AppColors.surface.withValues(alpha: .65),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                        color: selected
                            ? accent.withValues(alpha: .5)
                            : AppColors.borderSoft),
                  ),
                  child: Text(o.$2,
                      style: TextStyle(
                          fontSize: 10,
                          color: selected ? accent : AppColors.textSecondary,
                          fontWeight: selected ? FontWeight.w600 : FontWeight.w400)),
                ),
              ),
            ),
          );
        }),
        const SizedBox(width: 2),
        Expanded(
          flex: 2,
          child: Text(
            '数量 $qty 股',
            textAlign: TextAlign.right,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontSize: 9.5,
                color: AppColors.textSecondary,
                fontFeatures: [FontFeature.tabularFigures()]),
          ),
        ),
      ],
    );
  }

  Widget _actionRow(ReplayEngine engine) {
    final canTrade = engine.allowTrading;
    final buyQty = engine.suggestedQty(TradeAction.buy, _ratio);
    final sellQty = engine.suggestedQty(TradeAction.sell, _ratio);
    final openingShort =
        engine.position.abs() < 1 && engine.session.strategy.allowShort;
    return Row(
      children: [
        Expanded(
          flex: 3,
          child: _actionButton(
            label: buyQty >= 100 ? '买入 $buyQty 股' : '买入',
            color: AppColors.up,
            gradient: AppColors.buyGradient,
            enabled: canTrade && buyQty >= 100,
            onTap: () => _trade(engine, TradeAction.buy),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 3,
          child: _actionButton(
            label: sellQty >= 100
                ? '${openingShort ? '开空' : '卖出'} $sellQty 股'
                : (openingShort ? '开空' : '卖出'),
            color: AppColors.down,
            gradient: AppColors.sellGradient,
            enabled: canTrade && sellQty >= 100,
            onTap: () => _trade(engine, TradeAction.sell),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: _actionButton(
            label: '结算',
            color: AppColors.gold,
            enabled: canTrade && engine.hasPosition,
            plain: true,
            onTap: () => _settle(engine),
          ),
        ),
      ],
    );
  }

  Widget _actionButton({
    required String label,
    required Color color,
    required bool enabled,
    required VoidCallback onTap,
    Gradient? gradient,
    bool plain = false,
  }) {
    return Pressable(
      onTap: enabled ? onTap : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: enabled ? gradient : null,
          color: enabled
              ? (plain ? color.withValues(alpha: .14) : null)
              : AppColors.surfaceHigh.withValues(alpha: .7),
          borderRadius: BorderRadius.circular(13),
          border: plain
              ? Border.all(
                  color: enabled
                      ? color.withValues(alpha: .45)
                      : AppColors.borderSoft)
              : null,
          boxShadow: enabled && gradient != null
              ? [
                  BoxShadow(
                    color: color.withValues(alpha: .28),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: enabled
                  ? (plain ? color : Colors.white)
                  : AppColors.textMuted),
        ),
      ),
    );
  }

  // ---------- 交易 ----------

  void _trade(ReplayEngine engine, TradeAction action) {
    engine.stop();
    final isBuy = action == TradeAction.buy;
    final qty = engine.suggestedQty(action, _ratio);
    if (qty < 100) {
      final msg = isBuy
          ? '可用资金不足'
          : (engine.position > 0 ? 'T+1：今日买入的股份明日才可卖' : '没有可卖持仓');
      _flash(msg, AppColors.textMuted);
      return;
    }
    _executeTrade(engine, action, qty);
  }

  /// 结算：一次性平掉全部可结算持仓
  void _settle(ReplayEngine engine) {
    engine.stop();
    final pos = engine.position;
    if (pos.abs() < .001) {
      _flash('当前无持仓，无需结算', AppColors.textMuted);
      return;
    }
    if (pos > 0) {
      final qty = (engine.availablePosition / 100).floor() * 100;
      if (qty < 100) {
        _flash('T+1：今日买入的股份明日才可卖', AppColors.textMuted);
        return;
      }
      _executeTrade(engine, TradeAction.sell, qty);
    } else {
      final qty = (pos.abs() / 100).floor() * 100;
      if (qty < 100) {
        _flash('暂无可结算持仓', AppColors.textMuted);
        return;
      }
      _executeTrade(engine, TradeAction.buy, qty);
    }
  }

  void _executeTrade(ReplayEngine engine, TradeAction action, int qty) {
    final isBuy = action == TradeAction.buy;
    final openingShort =
        !isBuy && engine.position.abs() < 1 && engine.session.strategy.allowShort;
    final price = engine.current.close;
    final ok = isBuy ? engine.buy(qty) : engine.sell(qty);
    if (ok) {
      HapticFeedback.mediumImpact();
      UserStore.addTrade(TradeJournalEntry(
        userId: UserStore.userId,
        sessionId: _sessionId,
        symbol: engine.session.instrument.code,
        name: engine.session.instrument.name,
        mode: engine.isIntraday ? 'intraday' : 'daily',
        side: isBuy ? 'buy' : 'sell',
        qty: qty,
        price: price,
        fee: engine.lastFee,
        barTime: engine.current.time,
        placedAt: DateTime.now(),
      ));
    }
    _flash(
      ok
          ? '${isBuy ? '买入' : (openingShort ? '开空' : '卖出')} $qty 股 @ ${fmtPrice(price)}'
          : '下单失败，请检查资金或持仓',
      ok ? (isBuy ? AppColors.up : AppColors.down) : AppColors.textMuted,
    );
    setState(() {});
  }

  void _flash(String text, Color color) {
    _flashTimer?.cancel();
    setState(() {
      _flashText = text;
      _flashColor = color;
    });
    _flashTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _flashText = null);
    });
  }

  // ---------- 返回 ----------

  Future<void> _confirmExit(ReplayEngine engine) async {
    if (_finishing) return;
    engine.stop();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('退出本次训练？', style: TextStyle(fontSize: 17)),
        content: const Text(
          '当前进度不会保存到复盘记录，退出后可从大厅重新开始。',
          style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.7),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('继续训练', style: TextStyle(fontSize: 13)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('退出', style: TextStyle(fontSize: 13, color: AppColors.up)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  // ---------- 工具面板 ----------

  Future<void> _openTools(ReplayEngine engine) async {
    engine.stop();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return StatefulBuilder(builder: (context, setSheet) {
          Widget option({
            required IconData icon,
            required String label,
            required bool selected,
            required VoidCallback onTap,
            bool enabled = true,
            Color? accent,
          }) {
            final color = accent ?? AppColors.brand;
            return Pressable(
              onTap: enabled ? onTap : null,
              child: Container(
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: selected
                      ? color.withValues(alpha: .14)
                      : AppColors.surfaceHigh.withValues(alpha: .5),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: selected ? color.withValues(alpha: .55) : AppColors.borderSoft),
                ),
                child: Row(
                  children: [
                    Icon(icon,
                        size: 16,
                        color: enabled
                            ? (selected ? color : AppColors.textSecondary)
                            : AppColors.textMuted),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(label,
                          style: TextStyle(
                              fontSize: 12.5,
                              color: enabled
                                  ? (selected ? color : AppColors.textSecondary)
                                  : AppColors.textMuted)),
                    ),
                    if (selected) Icon(Icons.check_rounded, size: 15, color: color),
                  ],
                ),
              ),
            );
          }

          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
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
                        borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    const Text('图表工具', style: AppText.h2),
                    const Spacer(),
                    TextButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      child: const Text('完成', style: TextStyle(fontSize: 13)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text('副图指标', style: AppText.label),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: option(
                        icon: Icons.bar_chart_rounded,
                        label: 'MACD',
                        selected: _pane == IndicatorPane.macd,
                        onTap: () {
                          setState(() => _pane = IndicatorPane.macd);
                          setSheet(() {});
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: option(
                        icon: Icons.show_chart_rounded,
                        label: 'KDJ',
                        selected: _pane == IndicatorPane.kdj,
                        onTap: () {
                          setState(() => _pane = IndicatorPane.kdj);
                          setSheet(() {});
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: option(
                        icon: Icons.timeline_rounded,
                        label: 'RSI',
                        selected: _pane == IndicatorPane.rsi,
                        onTap: () {
                          setState(() => _pane = IndicatorPane.rsi);
                          setSheet(() {});
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text('画线工具', style: AppText.label),
                const SizedBox(height: 8),
                option(
                  icon: Icons.timeline_rounded,
                  label: '趋势线（点两次确定起止）',
                  selected: _tool == ChartTool.trend,
                  onTap: () {
                    setState(
                        () => _tool = _tool == ChartTool.trend ? ChartTool.none : ChartTool.trend);
                    setSheet(() {});
                  },
                ),
                const SizedBox(height: 8),
                option(
                  icon: Icons.format_line_spacing_rounded,
                  label: '黄金分割（点两次确定区间）',
                  selected: _tool == ChartTool.fib,
                  onTap: () {
                    setState(() => _tool = _tool == ChartTool.fib ? ChartTool.none : ChartTool.fib);
                    setSheet(() {});
                  },
                ),
                const SizedBox(height: 8),
                option(
                  icon: Icons.layers_clear_rounded,
                  label: _shapes.isEmpty ? '暂无画线' : '清除全部画线（${_shapes.length}）',
                  selected: false,
                  enabled: _shapes.isNotEmpty,
                  accent: AppColors.up,
                  onTap: () {
                    setState(_shapes.clear);
                    setSheet(() {});
                  },
                ),
                const SizedBox(height: 10),
                const Text('提示：画线时在图上点两次确定起止点；长按图表可查看单根 K 线数据。',
                    style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.5)),
              ],
            ),
          );
        });
      },
    );
    setState(() {});
  }

  // ---------- 结束 ----------

  void _scheduleAutoFinish(ReplayEngine engine) {
    if (_finishing) return;
    engine.stop();
    _flash('本段行情已回放完毕，正在生成本局复盘…', AppColors.brandBright);
    Future.delayed(const Duration(milliseconds: 700), () {
      if (!mounted || _finishing) return;
      _finish(engine, confirm: false);
    });
  }

  Future<void> _finish(ReplayEngine engine, {bool confirm = true}) async {
    if (_finishing) return;
    engine.stop();
    if (confirm) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('结束本局训练？', style: TextStyle(fontSize: 17)),
          content: Text(
            engine.barsLeft > 0
                ? '还剩 ${engine.barsLeft} 根 K 线未回放，结束后将生成本局复盘。'
                : '已回放到最新，结束后生成本局复盘。',
            style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.7),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('继续训练', style: TextStyle(fontSize: 13)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('结束并复盘',
                  style: TextStyle(fontSize: 13, color: AppColors.brand)),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    _finishing = true;
    _allowPop = true;
    final result = engine.snapshot();
    await TrainingLog.add(result);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => ReviewScreen(
        result: result,
        code: engine.session.instrument.code,
        strategyId: engine.session.strategy.id,
      ),
    ));
  }
}
