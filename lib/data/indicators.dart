import 'dart:math' as math;

import '../models/models.dart';

class MacdPoint {
  const MacdPoint(this.dif, this.dea, this.hist);
  final double dif;
  final double dea;
  final double hist;
}

class KdjPoint {
  const KdjPoint(this.k, this.d, this.j);
  final double k;
  final double d;
  final double j;
}

/// 预计算指标，回放时按索引直接取值
class Indicators {
  Indicators._(this.ma5, this.ma10, this.ma20, this.ma60, this.macd, this.kdj,
      this.rsi, this.bollMid, this.bollUp, this.bollLow);

  final List<double?> ma5;
  final List<double?> ma10;
  final List<double?> ma20;
  final List<double?> ma60;
  final List<MacdPoint> macd;
  final List<KdjPoint> kdj;
  final List<double?> rsi;
  final List<double?> bollMid;
  final List<double?> bollUp;
  final List<double?> bollLow;

  factory Indicators.fromCandles(List<Candle> candles) {
    final closes = candles.map((c) => c.close).toList();
    final ma5 = _sma(closes, 5);
    final ma10 = _sma(closes, 10);
    final ma20 = _sma(closes, 20);
    final ma60 = _sma(closes, 60);

    final ema12 = _ema(closes, 12);
    final ema26 = _ema(closes, 26);
    final dif = List<double>.generate(closes.length, (i) => ema12[i] - ema26[i]);
    final dea = _ema(dif, 9);
    final macd = List<MacdPoint>.generate(
      closes.length,
      (i) => MacdPoint(dif[i], dea[i], (dif[i] - dea[i]) * 2),
    );

    final kdj = <KdjPoint>[];
    double k = 50, d = 50;
    for (int i = 0; i < candles.length; i++) {
      final from = i < 8 ? 0 : i - 8;
      double hi = candles[i].high, lo = candles[i].low;
      for (int j = from; j <= i; j++) {
        hi = hi > candles[j].high ? hi : candles[j].high;
        lo = lo < candles[j].low ? lo : candles[j].low;
      }
      final rsv = hi == lo ? 50.0 : (candles[i].close - lo) / (hi - lo) * 100;
      k = (2 / 3) * k + (1 / 3) * rsv;
      d = (2 / 3) * d + (1 / 3) * k;
      kdj.add(KdjPoint(k, d, 3 * k - 2 * d));
    }

    final bollMid = _sma(closes, 20);
    final bollUp = List<double?>.filled(closes.length, null);
    final bollLow = List<double?>.filled(closes.length, null);
    for (int i = 19; i < closes.length; i++) {
      final mid = bollMid[i];
      if (mid == null) continue;
      double variance = 0;
      for (int j = i - 19; j <= i; j++) {
        final d = closes[j] - mid;
        variance += d * d;
      }
      final sd = math.sqrt(variance / 20);
      bollUp[i] = mid + 2 * sd;
      bollLow[i] = mid - 2 * sd;
    }

    return Indicators._(ma5, ma10, ma20, ma60, macd, kdj, _rsi(closes),
        bollMid, bollUp, bollLow);
  }

  static List<double?> _rsi(List<double> closes, [int period = 14]) {
    final out = List<double?>.filled(closes.length, null);
    if (closes.length <= period) return out;
    double gain = 0, loss = 0;
    for (int i = 1; i <= period; i++) {
      final diff = closes[i] - closes[i - 1];
      if (diff >= 0) {
        gain += diff;
      } else {
        loss -= diff;
      }
    }
    double avgGain = gain / period;
    double avgLoss = loss / period;
    double value(double g, double l) =>
        l == 0 ? 100 : 100 - 100 / (1 + g / l);
    out[period] = value(avgGain, avgLoss);
    for (int i = period + 1; i < closes.length; i++) {
      final diff = closes[i] - closes[i - 1];
      final g = diff > 0 ? diff : 0.0;
      final l = diff < 0 ? -diff : 0.0;
      avgGain = (avgGain * (period - 1) + g) / period;
      avgLoss = (avgLoss * (period - 1) + l) / period;
      out[i] = value(avgGain, avgLoss);
    }
    return out;
  }

  static List<double?> _sma(List<double> src, int period) {
    final out = List<double?>.filled(src.length, null);
    double sum = 0;
    for (int i = 0; i < src.length; i++) {
      sum += src[i];
      if (i >= period) sum -= src[i - period];
      if (i >= period - 1) out[i] = sum / period;
    }
    return out;
  }

  static List<double> _ema(List<double> src, int period) {
    final out = List<double>.filled(src.length, 0);
    final alpha = 2 / (period + 1);
    if (src.isEmpty) return out;
    double prev = src.first;
    for (int i = 0; i < src.length; i++) {
      prev = i == 0 ? src[i] : alpha * src[i] + (1 - alpha) * prev;
      out[i] = prev;
    }
    return out;
  }
}
