import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../core/format.dart';
import '../data/repository.dart';
import '../models/models.dart';

/// K 线回放 + 模拟交易引擎
class ReplayEngine extends ChangeNotifier {
  ReplayEngine({required this.session, this.initialCash = 1000000})
      : _cash = initialCash,
        _startCash = initialCash {
    cursor = session.startIndex;
    _equityCurve.add(initialCash);
    _benchmarkCurve.add(priceAt(cursor));
  }

  final TrainingSession session;
  final double initialCash;
  final double _startCash;

  double _cash;
  late int cursor;
  double _entryIndex = 0;

  double position = 0; // 正数做多，负数做空
  double availablePosition = 0; // T+1 可卖数量
  double avgPrice = 0;
  double realized = 0;
  double lastFee = 0;

  static const double _commissionRate = .00025;
  static const double _minCommission = 5;
  static const double _stampRate = .0005;
  static const double _transferRate = .00001;

  final List<TradeRecord> trades = [];
  final List<ClosedTrade> closed = [];
  final List<double> _equityCurve = [];
  final List<double> _benchmarkCurve = [];

  bool allowShort = false;
  bool playing = false;
  double speed = 1;
  Timer? _timer;
  VoidCallback? onEnd;
  bool _endNotified = false;

  bool get isPlaying => playing;

  List<Candle> get candles => session.candles;
  Candle get current => candles[cursor];
  int get startIndex => session.startIndex;
  bool get allowTrading => !playing && cursor < candles.length - 1;

  double get cash => _cash;
  double get equity => _cash + position * current.close;
  double get totalAssets => equity;
  double get floatingPnl => position == 0 ? 0 : (current.close - avgPrice) * position;
  double get positionValue => position * current.close;
  double get totalReturn => equity / _startCash - 1;
  bool get hasPosition => position.abs() > 0.001;
  bool get isLong => position > 0;
  double get holdCost => avgPrice * position.abs();

  List<double> get equityCurve => List.unmodifiable(_equityCurve);
  List<double> get benchmarkCurve => List.unmodifiable(_benchmarkCurve);

  int get barsPlayed => cursor - session.startIndex;
  int get barsLeft => candles.length - 1 - cursor;
  bool get isIntraday => session.isIntraday;
  int get dayStartIndex => session.dayStartIndex(cursor);
  int get dayNumber => isIntraday ? dayStartIndex ~/ session.slicesPerDay + 1 : 1;
  int get sliceInDay => isIntraday ? cursor - dayStartIndex + 1 : barsPlayed + 1;
  int get dayIndex => isIntraday ? cursor ~/ session.slicesPerDay : cursor;
  double get prevClose => session.prevCloseFor(cursor);
  double buyFee(double amount) =>
      math.max(_minCommission, amount * _commissionRate) + amount * _transferRate;
  double sellFee(double amount) =>
      math.max(_minCommission, amount * _commissionRate) +
      amount * _transferRate +
      amount * _stampRate;
  double get progress {
    final total = candles.length - 1 - session.startIndex;
    if (total <= 0) return 0;
    return (barsPlayed / total).clamp(0, 1).toDouble();
  }

  double priceAt(int i) => candles[i].close;

  // ---------- 回放 ----------

  void step([int n = 1]) {
    for (int i = 0; i < n; i++) {
      if (cursor >= candles.length - 1) {
        stop();
        break;
      }
      final beforeDay = dayIndex;
      cursor++;
      if (dayIndex != beforeDay) {
        // 新交易日：昨日买入解禁（T+1）
        availablePosition = position > 0 ? position : 0;
      }
      _equityCurve.add(equity);
      _benchmarkCurve.add(current.close);
    }
    if (cursor >= candles.length - 1 && !_endNotified) {
      _endNotified = true;
      stop();
      onEnd?.call();
    }
    notifyListeners();
  }

  void play() {
    if (playing || cursor >= candles.length - 1) return;
    playing = true;
    _startTimer();
    notifyListeners();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    playing = false;
  }

  void togglePlay() {
    if (playing) {
      stop();
      notifyListeners();
    } else {
      play();
    }
  }

  void setSpeed(double v) {
    speed = v;
    if (playing) {
      _timer?.cancel();
      _startTimer();
    }
    notifyListeners();
  }

  void _startTimer() {
    _timer?.cancel();
    // 分时训练：1 分钟一根，严格每根停留 5 秒；日线沿用调速
    final ms = isIntraday ? 5000 : (520 / speed).round();
    _timer = Timer.periodic(Duration(milliseconds: ms), (_) {
      step();
    });
  }

  void reset() {
    stop();
    cursor = session.startIndex;
    _cash = _startCash;
    position = 0;
    availablePosition = 0;
    avgPrice = 0;
    realized = 0;
    lastFee = 0;
    _entryIndex = 0;
    _endNotified = false;
    trades.clear();
    closed.clear();
    _equityCurve
      ..clear()
      ..add(_startCash);
    _benchmarkCurve
      ..clear()
      ..add(current.close);
    notifyListeners();
  }

  // ---------- 交易 ----------

  int maxBuyQty({double ratio = 1}) {
    if (position < -0.001) {
      return ((math.min(position.abs(), _cash / current.close)) / 100).floor() * 100;
    }
    final budget = _cash * ratio;
    var qty = (budget / current.close / 100).floor() * 100;
    while (qty >= 100) {
      final amount = current.close * qty;
      if (amount + buyFee(amount) <= budget + 1e-6) break;
      qty -= 100;
    }
    return math.max(0, qty);
  }

  int maxSellQty({double ratio = 1}) {
    if (position > 0.001) return (availablePosition * ratio / 100).floor() * 100;
    if (!session.strategy.allowShort) return 0;
    if (position < -0.001) return (position.abs() * ratio / 100).floor() * 100;
    final budget = equity * 1.5 * ratio;
    return math.max(0, (budget / current.close / 100).floor() * 100);
  }

  int suggestedQty(TradeAction action, double ratio) {
    final raw = action == TradeAction.buy
        ? maxBuyQty(ratio: ratio)
        : maxSellQty(ratio: ratio);
    if (raw >= 100) return raw;
    return action == TradeAction.buy && maxBuyQty() >= 100 ? 100 : 0;
  }

  bool buy(int qty) => _execute(qty, 1);
  bool sell(int qty) => _execute(qty, -1);

  bool _execute(int qty, int sign) {
    if (qty <= 0 || qty % 100 != 0) return false;
    final price = current.close;
    final amount = price * qty;
    lastFee = 0;

    if (sign > 0) {
      if (position < -0.001) {
        // 平空，不允许一把反手做多
        if (qty > position.abs() + 1e-6) return false;
        final fee = buyFee(amount);
        if (_cash < amount + fee - 1e-6) return false;
        final pnl = (avgPrice - price) * qty;
        realized += pnl - fee;
        closed.add(ClosedTrade(
          entryIndex: _entryIndex.round(),
          exitIndex: cursor,
          entryPrice: avgPrice,
          exitPrice: price,
          qty: qty,
          pnl: pnl,
          long: false,
        ));
        _cash -= amount + fee;
        lastFee = fee;
        position += qty;
        if (position.abs() < .001) {
          position = 0;
          avgPrice = 0;
        }
      } else {
        final fee = buyFee(amount);
        if (_cash < amount + fee - 1e-6) return false;
        final before = position;
        _cash -= amount + fee;
        lastFee = fee;
        if (before == 0) {
          avgPrice = price;
          _entryIndex = cursor.toDouble();
        } else {
          avgPrice = (avgPrice * before + price * qty) / (before + qty);
        }
        position = before + qty;
        // T+1：今日买入不计入可卖数量
      }
    } else {
      if (position > 0.001) {
        // 卖出只允许昨日及以前买入的持仓
        if (qty > availablePosition + 1e-6) return false;
        final fee = sellFee(amount);
        final pnl = (price - avgPrice) * qty;
        realized += pnl - fee;
        closed.add(ClosedTrade(
          entryIndex: _entryIndex.round(),
          exitIndex: cursor,
          entryPrice: avgPrice,
          exitPrice: price,
          qty: qty,
          pnl: pnl,
          long: true,
        ));
        _cash += amount - fee;
        lastFee = fee;
        position -= qty;
        availablePosition = math.max(0, availablePosition - qty);
        if (position.abs() < .001) {
          position = 0;
          avgPrice = 0;
          availablePosition = 0;
        }
      } else {
        if (!session.strategy.allowShort) return false;
        if (amount > equity * 1.5) return false;
        final fee = sellFee(amount);
        _cash += amount - fee;
        lastFee = fee;
        if (position < -0.001) {
          avgPrice =
              (avgPrice * position.abs() + price * qty) / (position.abs() + qty);
          position -= qty;
        } else {
          avgPrice = price;
          position = -qty.toDouble();
          _entryIndex = cursor.toDouble();
        }
      }
    }

    trades.add(TradeRecord(
      barIndex: cursor,
      time: current.time,
      action: sign > 0 ? TradeAction.buy : TradeAction.sell,
      price: price,
      qty: qty,
    ));
    notifyListeners();
    return true;
  }

  // ---------- 结算 ----------

  SessionResult snapshot() {
    final curve = List<double>.from(_equityCurve);
    final bench = List<double>.from(_benchmarkCurve);
    if (curve.isEmpty) curve.add(_startCash);
    if (bench.isEmpty) bench.add(current.close);

    double peak = curve.first;
    double maxDd = 0;
    for (final e in curve) {
      peak = math.max(peak, e);
      maxDd = math.max(maxDd, (peak - e) / peak);
    }

    final wins = closed.where((t) => t.pnl > 0).toList();
    final losses = closed.where((t) => t.pnl <= 0).toList();
    final grossWin = wins.fold<double>(0, (a, b) => a + b.pnl);
    final grossLoss = losses.fold<double>(0, (a, b) => a + b.pnl.abs());

    return SessionResult(
      symbol: session.instrument.code,
      name: session.instrument.name,
      strategyId: session.strategy.id,
      strategyName: session.strategy.name,
      mode: session.mode,
      initialCash: _startCash,
      finalEquity: equity,
      equityCurve: curve,
      benchmarkCurve: bench,
      closed: List.unmodifiable(closed),
      tradeCount: trades.length,
      startTime: candles[session.startIndex].time,
      endTime: current.time,
      finishedAt: DateTime.now(),
      bars: barsPlayed,
      maxDrawdown: maxDd,
      winRate: closed.isEmpty ? 0 : wins.length / closed.length,
      profitFactor: closed.isEmpty ? 0 : (grossLoss == 0 ? (grossWin > 0 ? 9.9 : 0) : grossWin / grossLoss),
      avgHoldBars: closed.isEmpty ? 0 : closed.fold<double>(0, (a, b) => a + b.holdBars) / closed.length,
      longRatio: closed.isEmpty ? 0 : closed.where((t) => t.long).length / closed.length,
      realized: realized,
    );
  }

  /// 复盘页文字版摘要
  String get summaryLine =>
      '${session.instrument.code} ${session.instrument.name} · ${fmtDate(candles[session.startIndex].time)} → ${fmtDate(current.time)}';

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
