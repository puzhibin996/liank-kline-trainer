import 'package:flutter_test/flutter_test.dart';
import 'package:ktrain/data/repository.dart';
import 'package:ktrain/models/models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('训练周期：日线 180 根，分时 180 天 × 本地 5 分钟数据', () async {
    final daily = await MarketRepository.buildSession(mode: TrainingMode.daily);
    expect(daily.candles.length - daily.startIndex, 180);
    expect(daily.displayCandles.length, 1926);
    expect(daily.contextAnchor + 180, lessThanOrEqualTo(daily.displayCandles.length));
    expect(daily.source.contains('本地'), isTrue);

    final intraday = await MarketRepository.buildSession(mode: TrainingMode.intraday);
    expect(intraday.slicesPerDay, 48);
    expect(intraday.intradayMinutes, 5);
    expect(intraday.candles.length, 180 * 48);
    expect(intraday.displayCandles.length, greaterThan(intraday.candles.length));
    expect(intraday.hasDailyContext, isTrue);
    expect(intraday.source.contains('本地'), isTrue);
  });
}
