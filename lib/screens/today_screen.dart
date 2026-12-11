import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/format.dart';
import '../core/ui.dart';
import '../data/mock_market.dart';
import '../services/live_market_service.dart';

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  final Map<String, LiveDailyQuote> _quotes = {};
  Timer? _timer;
  bool _loading = true;
  bool _refreshing = false;
  String? _error;
  DateTime? _lastLoaded;
  String? _lastAutoDay;

  @override
  void initState() {
    super.initState();
    if (_afterScheduledTime(DateTime.now())) {
      _lastAutoDay = fmtDate(DateTime.now());
    }
    _load();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _maybeAutoUpdate());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  DateTime? get _latestDate {
    DateTime? result;
    for (final quote in _quotes.values) {
      if (result == null || quote.latest.date.isAfter(result)) {
        result = quote.latest.date;
      }
    }
    return result;
  }

  Future<void> _load({bool notify = false}) async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    final previousDate = _latestDate;
    final results = <String, LiveDailyQuote>{};
    var failed = 0;
    await Future.wait(MockMarket.instruments.map((instrument) async {
      try {
        results[instrument.code] = await LiveMarketService.fetchDaily(instrument);
      } catch (_) {
        failed++;
      }
    }));
    if (!mounted) return;
    setState(() {
      _loading = false;
      _refreshing = false;
      if (results.isNotEmpty) _quotes.addAll(results);
      _error = failed == 0
          ? null
          : results.isEmpty
              ? '行情暂时不可用，请稍后重试'
              : '$failed 个标的更新失败';
      _lastLoaded = DateTime.now();
    });
    final latest = _latestDate;
    if (notify && latest != null && latest != previousDate) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('最新一日 K 线已更新 · ${fmtDate(latest)}'),
        duration: const Duration(seconds: 3),
      ));
    }
  }

  void _maybeAutoUpdate() {
    final now = DateTime.now();
    if (!_afterScheduledTime(now) || now.weekday > DateTime.friday) return;
    final key = fmtDate(now);
    if (_lastAutoDay == key) return;
    _lastAutoDay = key;
    _load(notify: true);
  }

  bool _afterScheduledTime(DateTime time) =>
      time.hour > 15 || (time.hour == 15 && time.minute >= 30);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -1),
          radius: 1.2,
          colors: [Color(0xFF14213A), AppColors.bg],
          stops: [0, .6],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _header(),
            Expanded(
              child: RefreshIndicator(
                color: AppColors.brand,
                backgroundColor: AppColors.surfaceHigh,
                onRefresh: () => _load(),
                child: _loading ? _loadingView() : _list(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 12, 10),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('今日 K 线', style: AppText.h1),
                SizedBox(height: 3),
                Text('最新一日 · 腾讯公开行情', style: AppText.label),
              ],
            ),
          ),
          if (_refreshing)
            const Padding(
              padding: EdgeInsets.all(12),
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.brand),
              ),
            )
          else
            RoundIconButton(
              icon: Icons.refresh_rounded,
              tooltip: '刷新',
              onTap: () => _load(),
            ),
        ],
      ),
    );
  }

  Widget _loadingView() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: const [
        SizedBox(height: 180),
        Center(
          child: SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.brand),
          ),
        ),
        SizedBox(height: 14),
        Center(child: Text('正在获取最新一日行情…', style: AppText.label)),
      ],
    );
  }

  Widget _list() {
    final instruments = MockMarket.instruments;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
      children: [
        _statusCard(),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(_error!,
                      style: const TextStyle(fontSize: 10.5, color: AppColors.gold)),
                ),
                GestureDetector(
                  onTap: () => _load(),
                  child: const Text('重试',
                      style: TextStyle(fontSize: 10.5, color: AppColors.brandBright)),
                ),
              ],
            ),
          ),
        const SizedBox(height: 14),
        ...instruments.map((instrument) {
          final quote = _quotes[instrument.code];
          return quote == null ? _failedCard(instrument.name) : _quoteCard(quote);
        }),
      ],
    );
  }

  Widget _statusCard() {
    final latest = _latestDate;
    final now = DateTime.now();
    final isToday = latest != null && fmtDate(latest) == fmtDate(now);
    final marketText = isToday
        ? (now.hour >= 15 ? '今日已收盘' : '盘中动态日 K')
        : '最近交易日';
    final beforeSchedule = now.weekday <= DateTime.friday && !_afterScheduledTime(now);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.brand.withValues(alpha: .18), AppColors.surface],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.brand.withValues(alpha: .24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: const BoxDecoration(
                  color: AppColors.down,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 7),
              Text(marketText,
                  style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
              const Spacer(),
              Text(latest == null ? '--' : fmtDate(latest),
                  style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textPrimary,
                      fontFeatures: [FontFeature.tabularFigures()])),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            beforeSchedule ? '今天 15:30 自动更新' : '下一工作日 15:30 自动更新',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 5),
          Text(
            'App 打开时生效 · 重新打开自动补拉最新数据'
            '${_lastLoaded == null ? '' : ' · 上次 ${fmtTime(_lastLoaded!)}'}',
            style: const TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _quoteCard(LiveDailyQuote quote) {
    final latest = quote.latest;
    final previousClose = quote.bars.length > 1
        ? quote.bars[quote.bars.length - 2].close
        : latest.open;
    final change = latest.close - previousClose;
    final color = AppColors.byChange(change);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: AppColors.card(radius: 18),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(quote.instrument.name,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 3),
                    Text('${quote.instrument.code} · ${fmtDateShort(latest.date)}',
                        style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
                  ],
                ),
              ),
              SizedBox(
                width: 78,
                height: 44,
                child: CustomPaint(painter: _MiniCandlesPainter(quote.bars)),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(fmtPrice(latest.close),
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: color,
                          fontFeatures: const [FontFeature.tabularFigures()])),
                  const SizedBox(height: 3),
                  Text(
                    '${change >= 0 ? '+' : ''}${fmtPrice(change)}  ${fmtPct(quote.changePct ?? 0)}',
                    style: TextStyle(
                        fontSize: 10.5,
                        color: color,
                        fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 13),
          Container(height: .6, color: AppColors.borderSoft),
          const SizedBox(height: 11),
          Row(
            children: [
              _value('今开', fmtPrice(latest.open)),
              _value('最高', fmtPrice(latest.high)),
              _value('最低', fmtPrice(latest.low)),
              _value('成交量', fmtCompact(latest.volume)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _value(String label, String value) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 9.5, color: AppColors.textMuted)),
          const SizedBox(height: 4),
          Text(value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  fontFeatures: [FontFeature.tabularFigures()])),
        ],
      ),
    );
  }

  Widget _failedCard(String name) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: AppColors.card(radius: 18),
      child: Row(
        children: [
          Text(name, style: AppText.title),
          const Spacer(),
          const Text('暂未获取', style: AppText.label),
        ],
      ),
    );
  }
}

class _MiniCandlesPainter extends CustomPainter {
  const _MiniCandlesPainter(this.bars);

  final List<LiveDailyBar> bars;

  @override
  void paint(Canvas canvas, Size size) {
    if (bars.isEmpty) return;
    var high = bars.first.high;
    var low = bars.first.low;
    for (final bar in bars) {
      high = math.max(high, bar.high);
      low = math.min(low, bar.low);
    }
    final range = math.max(.001, high - low);
    final slot = size.width / bars.length;
    for (var i = 0; i < bars.length; i++) {
      final bar = bars[i];
      final x = slot * (i + .5);
      final color = bar.close >= bar.open ? AppColors.up : AppColors.down;
      final paint = Paint()..color = color.withValues(alpha: .85);
      double y(double price) => size.height - (price - low) / range * size.height;
      canvas.drawLine(Offset(x, y(bar.high)), Offset(x, y(bar.low)), paint);
      final top = y(math.max(bar.open, bar.close));
      final bottom = y(math.min(bar.open, bar.close));
      canvas.drawRect(
        Rect.fromLTRB(x - slot * .28, top, x + slot * .28, math.max(top + 1.5, bottom)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MiniCandlesPainter oldDelegate) =>
      oldDelegate.bars != bars;
}
