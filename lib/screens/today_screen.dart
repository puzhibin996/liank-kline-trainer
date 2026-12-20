import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/format.dart';
import '../core/responsive.dart';
import '../core/ui.dart';
import '../models/models.dart';
import '../services/live_market_service.dart';
import '../services/sentiment_service.dart';
import '../widgets/mini_charts.dart';
import 'sentiment_detail_screen.dart';

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  final TextEditingController _search = TextEditingController();
  MarketOverview? _overview;
  MarketSentiment? _sentiment;
  List<FlashNewsItem> _news = const [];
  List<NewsLink> _links = const [];
  List<SectorEmotion> _heat = const [];
  List<SentimentSnapshot> _trend = const [];
  Timer? _timer;
  bool _loading = true;
  bool _refreshing = false;
  String? _error;
  DateTime? _lastLoaded;
  String? _lastAutoDay;
  int _sort = 0;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    if (_afterScheduledTime(DateTime.now())) {
      _lastAutoDay = fmtDate(DateTime.now());
    }
    _load();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      _maybeAutoUpdate();
      if (_isTradingTime(DateTime.now())) _load();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _search.dispose();
    super.dispose();
  }

  DateTime? get _latestDate => _overview?.asOf;

  Future<void> _load({bool notify = false, bool force = false}) async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    final previousDate = _latestDate;
    try {
      // 新闻与行情并行拉取；快讯失败不影响行情与情绪指标。
      final newsFuture = LiveMarketService.fetchFlash(limit: 60)
          .catchError((Object _) => <FlashNewsItem>[]);
      // 情绪走势采样由服务端逐分钟累计，失败时不影响主指标。
      final trendFuture = SentimentService.fetchTrend().catchError(
        (Object _) => <SentimentSnapshot>[],
      );
      final result = await LiveMarketService.fetchMarketOverview(force: force);
      final news = await newsFuture;
      final trend = await trendFuture;
      if (!mounted) return;
      final sentiment = SentimentService.build(result);
      setState(() {
        _overview = result;
        _sentiment = sentiment;
        _news = news;
        _trend = trend;
        _links = SentimentService.linkNews(result, news);
        _heat = SentimentService.sectorHeat(result, news);
        _loading = false;
        _refreshing = false;
        _error = result.stale ? '上游暂时不可用，当前展示最近成功快照' : null;
        _lastLoaded = DateTime.now();
      });
      final latest = _latestDate;
      if (notify &&
          latest != null &&
          (previousDate == null || fmtDate(latest) != fmtDate(previousDate))) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('最新一日 K 线已更新 · ${fmtDate(latest)}'),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _refreshing = false;
        _error = '行情更新失败：${error.toString().replaceFirst('Exception: ', '')}';
      });
    }
  }

  void _maybeAutoUpdate() {
    final now = DateTime.now();
    if (!_afterScheduledTime(now) || now.weekday > DateTime.friday) return;
    final key = fmtDate(now);
    if (_lastAutoDay == key) return;
    _lastAutoDay = key;
    _load(notify: true, force: true);
  }

  bool _afterScheduledTime(DateTime time) =>
      time.hour > 15 || (time.hour == 15 && time.minute >= 30);

  bool _isTradingTime(DateTime time) {
    if (time.weekday > DateTime.friday) return false;
    final minute = time.hour * 60 + time.minute;
    return (minute >= 570 && minute <= 690) || (minute >= 780 && minute <= 900);
  }

  List<MarketSector> get _visibleSectors {
    final data = _overview;
    if (data == null) return const [];
    final keyword = _search.text.trim().toLowerCase();
    final rows = data.sectors.where((sector) {
      return keyword.isEmpty ||
          sector.name.toLowerCase().contains(keyword) ||
          sector.code.toLowerCase().contains(keyword) ||
          sector.leaderName.toLowerCase().contains(keyword);
    }).toList();
    switch (_sort) {
      case 1:
        rows.sort(
          (a, b) => (b.netInflow ?? double.negativeInfinity).compareTo(
            a.netInflow ?? double.negativeInfinity,
          ),
        );
      case 2:
        rows.sort((a, b) => a.changePercent.compareTo(b.changePercent));
      default:
        rows.sort((a, b) => b.changePercent.compareTo(a.changePercent));
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final wide = !context.isCompact;
    final body = _loading ? _loadingView() : _center();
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
            ContentWidth(child: _header()),
            // 宽屏同屏分栏，不再需要手机式标签切换
            if (_overview != null && !wide) _tabBar(),
            Expanded(
              child: wide
                  ? body
                  : RefreshIndicator(
                      color: AppColors.brand,
                      backgroundColor: AppColors.surfaceHigh,
                      onRefresh: () => _load(force: true),
                      child: body,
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
                Text('情绪温度 · 板块层级 · 新闻联动', style: AppText.label),
              ],
            ),
          ),
          if (_refreshing)
            const Padding(
              padding: EdgeInsets.all(12),
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.brand,
                ),
              ),
            )
          else
            RoundIconButton(
              icon: Icons.refresh_rounded,
              tooltip: '刷新全市场行情',
              onTap: () => _load(force: true),
            ),
        ],
      ),
    );
  }

  Widget _loadingView() => const _MarketLoadingView(text: '正在加载全市场板块…');

  Widget _tabBar() {
    const tabs = ['情绪温度', '行业板块', '新闻联动'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Row(
        children: List.generate(tabs.length, (index) {
          final selected = _tab == index;
          return Expanded(
            child: Padding(
              padding: EdgeInsets.only(left: index == 0 ? 0 : 6),
              child: Pressable(
                onTap: () => setState(() => _tab = index),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.brand.withValues(alpha: .18)
                        : AppColors.surface,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: selected
                          ? AppColors.brand.withValues(alpha: .5)
                          : AppColors.borderSoft,
                    ),
                  ),
                  child: Text(
                    tabs[index],
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: selected
                          ? AppColors.brandBright
                          : AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _center() {
    final data = _overview;
    if (data == null) {
      return _MarketErrorView(
        message: _error ?? '行情暂时不可用',
        onRetry: () => _load(force: true),
      );
    }
    if (!context.isCompact) return _wideBody(data);
    return switch (_tab) {
      1 => _sectorTab(data),
      2 => _newsTab(data),
      _ => _sentimentTab(data),
    };
  }

  /// 宽屏：板块、情绪、新闻同屏分栏；超宽屏三列，其余桌面双列。
  Widget _wideBody(MarketOverview data) {
    final threeColumns = MediaQuery.sizeOf(context).width >= 1500;
    final gutter = context.pageGutter;
    Widget column(List<Widget> children) => ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 28),
      children: children,
    );
    return ContentWidth(
      child: Padding(
        padding: EdgeInsets.fromLTRB(gutter, 2, gutter, 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: threeColumns
              ? [
                  Expanded(flex: 6, child: column(_sectorChildren(data))),
                  const SizedBox(width: 20),
                  Expanded(flex: 5, child: column(_sentimentChildren(data))),
                  const SizedBox(width: 20),
                  Expanded(flex: 5, child: column(_newsChildren(data))),
                ]
              : [
                  Expanded(flex: 7, child: column(_sectorChildren(data))),
                  const SizedBox(width: 20),
                  Expanded(
                    flex: 6,
                    child: column([
                      ..._sentimentChildren(data),
                      const SizedBox(height: 18),
                      ..._newsChildren(data),
                    ]),
                  ),
                ],
        ),
      ),
    );
  }

  void _openSector(MarketSector sector) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => TodaySectorScreen(sector: sector)),
    );
  }

  void _openSentiment(MarketSentiment sentiment) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SentimentDetailScreen(
          sentiment: sentiment,
          trend: _trend,
          onSectorTap: _openSector,
        ),
      ),
    );
  }

  static String _signed(double value) =>
      '${value >= 0 ? '+' : ''}${value.toStringAsFixed(1)}';

  Color _phaseColor(String phase) => sentimentPhaseColor(phase);

  Widget _sectionHeader(String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(title, style: AppText.title),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              subtitle,
              overflow: TextOverflow.ellipsis,
              style: AppText.tiny,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sentimentTab(MarketOverview data) {
    if (_sentiment == null) {
      return const _MarketLoadingView(text: '正在计算情绪指标…');
    }
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
      children: _sentimentChildren(data),
    );
  }

  List<Widget> _sentimentChildren(MarketOverview data) {
    final sentiment = _sentiment;
    if (sentiment == null) {
      return [const _MarketLoadingView(text: '正在计算情绪指标…')];
    }
    return [
      _temperatureCard(sentiment, data),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            _error!,
            style: const TextStyle(fontSize: 10.5, color: AppColors.gold),
          ),
        ),
      const SizedBox(height: 12),
      _emotionGrid(sentiment),
      const SizedBox(height: 12),
      _scoreCard(sentiment),
      const SizedBox(height: 18),
      _sectionHeader('情绪主线板块', '涨幅 + 资金占比 + 领涨股合成强度'),
      ...sentiment.hotSectors.map(
        (item) => LiveSectorTile(
          sector: item.sector,
          onTap: () => _openSector(item.sector),
        ),
      ),
      const SizedBox(height: 8),
      _sectionHeader('情绪退潮板块', '情绪强度靠后的方向，注意回落风险'),
      ...sentiment.coldSectors.map(
        (item) => LiveSectorTile(
          sector: item.sector,
          onTap: () => _openSector(item.sector),
        ),
      ),
      const SizedBox(height: 10),
      Text('涨停/跌停按交易所涨跌幅规则与前收估算 · ${data.source}', style: AppText.tiny),
    ];
  }

  Widget _temperatureCard(MarketSentiment s, MarketOverview data) {
    final phaseColor = _phaseColor(s.phase);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [phaseColor.withValues(alpha: .20), AppColors.surface],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: phaseColor.withValues(alpha: .26)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 118,
                height: 72,
                child: _TempGauge(value: s.temperature, color: phaseColor),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          s.phase,
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            color: phaseColor,
                          ),
                        ),
                        const SizedBox(width: 7),
                        TagChip(text: '情绪阶段', color: phaseColor),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.phaseHint,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.textSecondary,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _TodayMetric(
                label: '上涨家数',
                value: '${s.advance}',
                color: AppColors.up,
              ),
              _TodayMetric(
                label: '下跌家数',
                value: '${s.decline}',
                color: AppColors.down,
              ),
              _TodayMetric(
                label: '涨停(估)',
                value: '${s.limitUp}',
                color: AppColors.up,
              ),
              _TodayMetric(
                label: '跌停(估)',
                value: '${s.limitDown}',
                color: AppColors.down,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TagChip(text: '主因 · ${s.driver}', color: phaseColor),
              TagChip(text: s.driverType, color: AppColors.brandBright),
              Text('相对中性 ${_signed(s.temperature - 50)}', style: AppText.tiny),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            s.conclusion,
            maxLines: 5,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10.5,
              color: AppColors.textSecondary,
              height: 1.55,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '${data.asOf == null ? '时间未返回' : fmtDateTime(data.asOf!)} · 可交易 ${s.tradable} / 全部 ${s.total} 只',
            style: AppText.tiny,
          ),
        ],
      ),
    );
  }

  Widget _emotionGrid(MarketSentiment s) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: AppColors.card(radius: 17),
      child: Column(
        children: [
          Row(
            children: [
              _EmotionStat(
                label: '涨超 5%',
                value: '${s.strongUp} 家',
                color: AppColors.up,
              ),
              _EmotionStat(
                label: '跌超 5%',
                value: '${s.strongDown} 家',
                color: AppColors.down,
              ),
              _EmotionStat(
                label: '平均涨幅',
                value: fmtPercent(s.avgChange),
                color: AppColors.byChange(s.avgChange),
              ),
              _EmotionStat(label: '平盘/无成交', value: '${s.flat} 家'),
            ],
          ),
          const SizedBox(height: 12),
          Container(height: .6, color: AppColors.borderSoft),
          const SizedBox(height: 12),
          Row(
            children: [
              _EmotionStat(label: '全市场成交额', value: fmtCompact(s.totalAmount)),
              _EmotionStat(
                label: '主力净流入',
                value: fmtCompact(s.totalMainNet),
                color: AppColors.byChange(s.totalMainNet),
              ),
              _EmotionStat(
                label: '上涨占比',
                value: '${s.breadth.toStringAsFixed(1)}%',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _scoreCard(MarketSentiment s) {
    final trendValues = _trend.map((item) => item.temperature).toList();
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: AppColors.card(radius: 17),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('情绪温度归因', style: AppText.title),
              const SizedBox(width: 8),
              TagChip(text: s.driverType, color: AppColors.brandBright),
              const Spacer(),
              Text(
                '${s.temperature.toStringAsFixed(0)} / 100',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            '权重：广度 30% · 强度 25% · 极值 20% · 资金 25%，按相对中性 50 分拆解',
            style: AppText.tiny,
          ),
          const SizedBox(height: 12),
          for (final factor in s.factors) _ScoreRow(factor: factor),
          const SizedBox(height: 2),
          Row(
            children: [
              Text(
                '合计 ${s.temperature.toStringAsFixed(0)} 分（相对中性 ${_signed(s.temperature - 50)}）',
                style: AppText.tiny,
              ),
              const Spacer(),
              if (trendValues.length >= 2)
                Sparkline(
                  values: trendValues,
                  color: _phaseColor(s.phase),
                  width: 64,
                  height: 20,
                  filled: true,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Container(height: .6, color: AppColors.borderSoft),
          const SizedBox(height: 12),
          const Text('结论', style: AppText.label),
          const SizedBox(height: 5),
          Text(
            s.conclusion,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.textSecondary,
              height: 1.55,
            ),
          ),
          const SizedBox(height: 12),
          Pressable(
            onTap: () => _openSentiment(s),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.brand.withValues(alpha: .14),
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: AppColors.brand.withValues(alpha: .32),
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.account_tree_rounded,
                    size: 14,
                    color: AppColors.brandBright,
                  ),
                  SizedBox(width: 6),
                  Text(
                    '查看情绪根因与走势',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.brandBright,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 15,
                    color: AppColors.brandBright,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _newsTab(MarketOverview data) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
      children: _newsChildren(data),
    );
  }

  List<Widget> _newsChildren(MarketOverview data) {
    final links = _links;
    final latest = _news.take(8).toList();
    return [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [AppColors.brand.withValues(alpha: .16), AppColors.surface],
          ),
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: AppColors.brand.withValues(alpha: .22)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.bolt_rounded, size: 15, color: AppColors.gold),
                const SizedBox(width: 5),
                const Text(
                  '新闻 → 情绪 → 板块 / 个股',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                Text('${_news.length} 条快讯', style: AppText.tiny),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              '按快讯文本匹配行业板块与个股名称，并列出当日真实涨跌，用于观察情绪如何传导；匹配不代表涨跌由该新闻造成。',
              style: TextStyle(
                fontSize: 10.5,
                color: AppColors.textMuted,
                height: 1.55,
              ),
            ),
          ],
        ),
      ),
      if (_heat.isNotEmpty) ...[
        const SizedBox(height: 16),
        _sectionHeader('新闻聚焦板块', '按快讯提及次数排序'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _heat
              .take(10)
              .map(
                (item) => _LinkChip(
                  title: item.sector.name,
                  subtitle:
                      '${item.newsCount} 条 · ${fmtPercent(item.sector.changePercent)}',
                  color: AppColors.byChange(item.sector.changePercent),
                  onTap: () => _openSector(item.sector),
                ),
              )
              .toList(),
        ),
      ],
      const SizedBox(height: 16),
      _sectionHeader(
        '联动快讯',
        links.isEmpty ? '暂未匹配到板块或个股' : '共 ${links.length} 条形成联动',
      ),
      if (links.isEmpty)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: AppColors.card(radius: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('本批快讯未出现可匹配的板块或个股名称，先展示最新快讯：', style: AppText.tiny),
              const SizedBox(height: 10),
              ...latest.map(
                (item) => Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: Text(
                    '${fmtTime(item.time)}  ${item.title.isEmpty ? item.content : item.title}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                      height: 1.45,
                    ),
                  ),
                ),
              ),
            ],
          ),
        )
      else
        ...links.map(
          (link) => _NewsLinkCard(
            link: link,
            onSectorTap: _openSector,
            onStockTap: (stock) => openTodayStock(context, stock, '沪深北 A 股'),
          ),
        ),
      const SizedBox(height: 10),
      Text('快讯来源：金十 / 东方财富 / 新浪 · 行情：${data.source}', style: AppText.tiny),
    ];
  }

  Widget _sectorTab(MarketOverview data) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
      children: _sectorChildren(data),
    );
  }

  List<Widget> _sectorChildren(MarketOverview data) {
    final sectors = _visibleSectors;
    return [
      _statusCard(data),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            _error!,
            style: const TextStyle(fontSize: 10.5, color: AppColors.gold),
          ),
        ),
      const SizedBox(height: 14),
      _SectorSearchField(controller: _search, onChanged: () => setState(() {})),
      const SizedBox(height: 10),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _MarketSortChip(
              label: '板块涨幅',
              selected: _sort == 0,
              onTap: () => setState(() => _sort = 0),
            ),
            _MarketSortChip(
              label: '资金净流入',
              selected: _sort == 1,
              onTap: () => setState(() => _sort = 1),
            ),
            _MarketSortChip(
              label: '板块跌幅',
              selected: _sort == 2,
              onTap: () => setState(() => _sort = 2),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Text(
                '${sectors.length}/${data.sectors.length} 个板块',
                style: AppText.tiny,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (sectors.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 40),
          child: Center(child: Text('没有匹配的板块', style: AppText.label)),
        )
      else if (context.isCompact)
        ...sectors.map((sector) => _sectorTile(sector))
      else
        // 宽屏板块两列并排，避免一行一张卡片的长单列
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 620 ? 2 : 1;
            final tileWidth =
                (constraints.maxWidth - 12 * (columns - 1)) / columns;
            return Wrap(
              spacing: 12,
              children: sectors
                  .map(
                    (sector) =>
                        SizedBox(width: tileWidth, child: _sectorTile(sector)),
                  )
                  .toList(),
            );
          },
        ),
    ];
  }

  Widget _sectorTile(MarketSector sector) {
    return LiveSectorTile(
      sector: sector,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => TodaySectorScreen(sector: sector)),
      ),
    );
  }

  Widget _statusCard(MarketOverview data) {
    final latest = data.asOf;
    final now = DateTime.now();
    final isToday = latest != null && fmtDate(latest) == fmtDate(now);
    final up = data.sectors.where((item) => item.changePercent > 0).length;
    final down = data.sectors.where((item) => item.changePercent < 0).length;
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
                decoration: BoxDecoration(
                  color: data.stale ? AppColors.gold : AppColors.down,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 7),
              Text(
                data.stale ? '最近成功快照' : (isToday ? '全市场当日行情' : '最近交易日'),
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
              const Spacer(),
              Text(
                latest == null
                    ? '时间未返回'
                    : '${fmtDateShort(latest)} ${fmtTime(latest)}',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _TodayMetric(label: '沪深北 A 股', value: '${data.stocks.length}'),
              _TodayMetric(label: '行业板块', value: '${data.sectors.length}'),
              _TodayMetric(label: '上涨 / 下跌板块', value: '$up / $down'),
            ],
          ),
          const SizedBox(height: 13),
          Text(
            '交易日 15:30 自动更新 · ${_lastLoaded == null ? '尚未拉取' : '上次拉取 ${fmtTime(_lastLoaded!)}'}',
            style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
          ),
          const SizedBox(height: 3),
          Text('数据源 ${data.source} · 含停牌/无成交证券', style: AppText.tiny),
        ],
      ),
    );
  }
}

class _TodayMetric extends StatelessWidget {
  const _TodayMetric({required this.label, required this.value, this.color});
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
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          const SizedBox(height: 3),
          Text(label, style: AppText.tiny),
        ],
      ),
    );
  }
}

class TodaySectorScreen extends StatefulWidget {
  const TodaySectorScreen({super.key, required this.sector});

  final MarketSector sector;

  @override
  State<TodaySectorScreen> createState() => _TodaySectorScreenState();
}

class _TodaySectorScreenState extends State<TodaySectorScreen> {
  final TextEditingController _search = TextEditingController();
  SectorStocks? _data;
  bool _loading = true;
  String? _error;
  int _sort = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _data == null;
      _error = null;
    });
    try {
      final result = await LiveMarketService.fetchSectorStocks(
        widget.sector.code,
      );
      if (!mounted) return;
      setState(() {
        _data = result;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  List<MarketStock> get _visibleStocks {
    final rows = (_data?.stocks ?? const <MarketStock>[]).where((stock) {
      final keyword = _search.text.trim().toLowerCase();
      return keyword.isEmpty ||
          stock.name.toLowerCase().contains(keyword) ||
          stock.code.contains(keyword);
    }).toList();
    switch (_sort) {
      case 1:
        rows.sort(
          (a, b) => (b.mainNet ?? double.negativeInfinity).compareTo(
            a.mainNet ?? double.negativeInfinity,
          ),
        );
      case 2:
        rows.sort((a, b) => b.amount.compareTo(a.amount));
      case 3:
        rows.sort((a, b) => a.changePercent.compareTo(b.changePercent));
      default:
        rows.sort((a, b) => b.changePercent.compareTo(a.changePercent));
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final stocks = _visibleStocks;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.sector.name),
            Text(
              '${_data?.total ?? widget.sector.count} 只成分股 · 全量展示',
              style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
            ),
          ],
        ),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
          const SizedBox(width: 6),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        color: AppColors.brand,
        child: _loading
            ? const _MarketLoadingView(text: '正在加载板块全部成分股…')
            : _data == null
            ? _MarketErrorView(message: _error ?? '板块行情暂时不可用', onRetry: _load)
            : context.isCompact
            ? ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                itemCount: stocks.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) return _sectorHeader();
                  final stock = stocks[index - 1];
                  return LiveStockTile(
                    stock: stock,
                    onTap: () =>
                        openTodayStock(context, stock, widget.sector.name),
                  );
                },
              )
            : ContentWidth(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    context.pageGutter,
                    4,
                    context.pageGutter,
                    28,
                  ),
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      SliverToBoxAdapter(child: _sectorHeader()),
                      SliverGrid(
                        key: const ValueKey('sector-stock-desktop-grid'),
                        delegate: SliverChildBuilderDelegate((context, index) {
                          final stock = stocks[index];
                          return LiveStockTile(
                            stock: stock,
                            onTap: () => openTodayStock(
                              context,
                              stock,
                              widget.sector.name,
                            ),
                          );
                        }, childCount: stocks.length),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: context.screenWidth >= 1700 ? 3 : 2,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 2,
                          mainAxisExtent: 112,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _sectorHeader() {
    final data = _data!;
    final stocks = data.stocks;
    final up = stocks.where((item) => item.changePercent > 0).length;
    final down = stocks.where((item) => item.changePercent < 0).length;
    final knownFlows = stocks.where((item) => item.mainNet != null);
    final flow = knownFlows.fold<double>(0, (sum, item) => sum + item.mainNet!);
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(15),
          decoration: AppColors.card(radius: 18),
          child: Column(
            children: [
              Row(
                children: [
                  _TodayMetric(label: '上涨', value: '$up'),
                  _TodayMetric(label: '下跌', value: '$down'),
                  _TodayMetric(
                    label: '平盘/无成交',
                    value: '${stocks.length - up - down}',
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Text('成分股主力净流入合计', style: AppText.label),
                  const Spacer(),
                  Text(
                    knownFlows.isEmpty ? '--' : fmtCompact(flow),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.byChange(flow),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '${data.source} · ${data.asOf == null ? '时间未返回' : fmtDateTime(data.asOf!)}',
                  style: AppText.tiny,
                ),
              ),
            ],
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              style: const TextStyle(fontSize: 10.5, color: AppColors.gold),
            ),
          ),
        const SizedBox(height: 12),
        _SectorSearchField(
          controller: _search,
          onChanged: () => setState(() {}),
          stock: true,
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _MarketSortChip(
                label: '涨幅',
                selected: _sort == 0,
                onTap: () => setState(() => _sort = 0),
              ),
              _MarketSortChip(
                label: '主力净流入',
                selected: _sort == 1,
                onTap: () => setState(() => _sort = 1),
              ),
              _MarketSortChip(
                label: '成交额',
                selected: _sort == 2,
                onTap: () => setState(() => _sort = 2),
              ),
              _MarketSortChip(
                label: '跌幅',
                selected: _sort == 3,
                onTap: () => setState(() => _sort = 3),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Text('${stocks.length} 只', style: AppText.tiny),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

void openTodayStock(
  BuildContext context,
  MarketStock stock,
  String sectorName,
) {
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => TodayStockScreen(stock: stock, sectorName: sectorName),
    ),
  );
}

class TodayStockScreen extends StatefulWidget {
  const TodayStockScreen({
    super.key,
    required this.stock,
    required this.sectorName,
  });

  final MarketStock stock;
  final String sectorName;

  @override
  State<TodayStockScreen> createState() => _TodayStockScreenState();
}

class _TodayStockScreenState extends State<TodayStockScreen> {
  LiveDailyQuote? _quote;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    final stock = widget.stock;
    final instrument = Instrument(
      code: stock.code,
      name: stock.name,
      sector: widget.sectorName,
      basePrice: stock.price,
    );
    try {
      final result = await LiveMarketService.fetchDaily(instrument);
      if (!mounted) return;
      setState(() => _quote = result);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    final stock = widget.stock;
    final quote = _quote;
    final latest = quote?.latest;
    final previousClose = quote != null && quote.bars.length > 1
        ? quote.bars[quote.bars.length - 2].close
        : stock.previousClose;
    final change = latest != null && previousClose != null
        ? latest.close - previousClose
        : null;
    final pct = quote?.changePct;
    final color = AppColors.byChange(change ?? stock.changePercent);
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(stock.name),
            Text(
              '${stock.code} · ${widget.sectorName}',
              style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
            ),
          ],
        ),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: ContentWidth(
        maxWidth: 1300,
        child: RefreshIndicator(
          onRefresh: _load,
          color: AppColors.brand,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              context.pageGutter,
              6,
              context.pageGutter,
              30,
            ),
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: AppColors.card(radius: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      latest == null
                          ? (stock.inactive ? '停牌 / 无成交' : '正在获取日 K…')
                          : '${fmtDate(latest.date)} · 最新一日',
                      style: AppText.label,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          latest == null
                              ? (stock.price > 0 ? fmtPrice(stock.price) : '--')
                              : fmtPrice(latest.close),
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w700,
                            color: color,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(width: 12),
                        if (change != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '${change >= 0 ? '+' : ''}${fmtPrice(change)}  ${pct == null ? '' : fmtPct(pct)}',
                              style: TextStyle(fontSize: 12, color: color),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    if (quote != null)
                      SizedBox(
                        width: double.infinity,
                        height: 132,
                        child: CustomPaint(
                          painter: _MiniCandlesPainter(quote.bars),
                        ),
                      )
                    else
                      const SizedBox(
                        height: 100,
                        child: Center(
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                  ],
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    '日 K 获取失败：$_error',
                    style: const TextStyle(color: AppColors.gold, fontSize: 11),
                  ),
                ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: AppColors.card(radius: 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('当日与资金数据', style: AppText.title),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 20,
                      runSpacing: 16,
                      children: [
                        _StockMetric(
                          label: '今开',
                          value: _number(latest?.open ?? stock.open),
                        ),
                        _StockMetric(
                          label: '最高',
                          value: _number(latest?.high ?? stock.high),
                        ),
                        _StockMetric(
                          label: '最低',
                          value: _number(latest?.low ?? stock.low),
                        ),
                        _StockMetric(
                          label: '前收',
                          value: _number(previousClose),
                        ),
                        _StockMetric(
                          label: '成交量',
                          value: latest?.volume == null && stock.volume == null
                              ? '--'
                              : fmtCompact(latest?.volume ?? stock.volume!),
                        ),
                        _StockMetric(
                          label: '成交额',
                          value: stock.amount > 0
                              ? fmtCompact(stock.amount)
                              : '--',
                        ),
                        _StockMetric(
                          label: '换手率',
                          value: '${stock.turnoverRate.toStringAsFixed(2)}%',
                        ),
                        _StockMetric(
                          label: '主力净流入',
                          value: stock.mainNet == null
                              ? '--'
                              : fmtCompact(stock.mainNet!),
                          color: stock.mainNet == null
                              ? null
                              : AppColors.byChange(stock.mainNet!),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '日 K：腾讯证券（前复权） · 资金：新浪大单口径\n个股资金快照时间 ${stock.tickTime.isEmpty ? '以行情页时间为准' : stock.tickTime}',
                style: AppText.tiny,
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _number(double? value) =>
      value == null || value <= 0 ? '--' : fmtPrice(value);
}

class _StockMetric extends StatelessWidget {
  const _StockMetric({required this.label, required this.value, this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 72,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.tiny),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class LiveSectorTile extends StatelessWidget {
  const LiveSectorTile({super.key, required this.sector, required this.onTap});

  final MarketSector sector;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = AppColors.byChange(sector.changePercent);
    return Pressable(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: AppColors.card(radius: 17),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sector.name,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${sector.count} 家 · 成交 ${fmtCompact(sector.amount)}',
                        style: AppText.tiny,
                      ),
                    ],
                  ),
                ),
                Text(
                  fmtPercent(sector.changePercent),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
                const SizedBox(width: 5),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: AppColors.textMuted,
                ),
              ],
            ),
            const SizedBox(height: 11),
            Container(height: .6, color: AppColors.borderSoft),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      text: '领涨 ',
                      style: AppText.tiny,
                      children: [
                        TextSpan(
                          text: sector.leaderName,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                          ),
                        ),
                        TextSpan(
                          text: '  ${fmtPercent(sector.leaderPercent)}',
                          style: TextStyle(
                            color: AppColors.byChange(sector.leaderPercent),
                          ),
                        ),
                      ],
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '资金 ${sector.netInflow == null ? '--' : fmtCompact(sector.netInflow!)}',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: sector.netInflow == null
                        ? AppColors.textMuted
                        : AppColors.byChange(sector.netInflow!),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class LiveStockTile extends StatelessWidget {
  const LiveStockTile({
    super.key,
    required this.stock,
    required this.onTap,
    this.rank,
  });

  final MarketStock stock;
  final VoidCallback onTap;
  final int? rank;

  @override
  Widget build(BuildContext context) {
    final color = AppColors.byChange(stock.changePercent);
    final flowColor = stock.mainNet == null
        ? AppColors.textMuted
        : AppColors.byChange(stock.mainNet!);
    return Pressable(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 9),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: AppColors.card(radius: 15),
        child: Row(
          children: [
            if (rank != null) ...[
              SizedBox(
                width: 25,
                child: Text(
                  '$rank',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: rank! <= 3 ? AppColors.gold : AppColors.textMuted,
                  ),
                ),
              ),
              const SizedBox(width: 7),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          stock.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (stock.inactive) ...[
                        const SizedBox(width: 5),
                        const TagChip(
                          text: '无成交',
                          padding: EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 2,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(stock.code, style: AppText.tiny),
                  const SizedBox(height: 7),
                  Text(
                    '额 ${fmtCompact(stock.amount)} · 换手 ${stock.turnoverRate.toStringAsFixed(2)}%',
                    style: AppText.tiny,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '主力 ${stock.mainNet == null ? '--' : fmtCompact(stock.mainNet!)}'
                    '${stock.mainNetPercent == null ? '' : ' · ${stock.mainNetPercent!.toStringAsFixed(2)}%'}',
                    style: TextStyle(fontSize: 10.5, color: flowColor),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  stock.price > 0 ? fmtPrice(stock.price) : '--',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
                const SizedBox(height: 5),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    fmtPercent(stock.changePercent),
                    style: TextStyle(fontSize: 10.5, color: color),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SectorSearchField extends StatelessWidget {
  const _SectorSearchField({
    required this.controller,
    required this.onChanged,
    this.stock = false,
  });
  final TextEditingController controller;
  final VoidCallback onChanged;
  final bool stock;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: (_) => onChanged(),
      style: const TextStyle(fontSize: 13),
      decoration: InputDecoration(
        hintText: stock ? '搜索板块内代码 / 名称' : '搜索板块 / 领涨股',
        hintStyle: const TextStyle(fontSize: 12, color: AppColors.textMuted),
        prefixIcon: const Icon(
          Icons.search_rounded,
          size: 19,
          color: AppColors.textMuted,
        ),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        filled: true,
        fillColor: AppColors.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.borderSoft),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.borderSoft),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: AppColors.brand.withValues(alpha: .55)),
        ),
      ),
    );
  }
}

class _MarketSortChip extends StatelessWidget {
  const _MarketSortChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 7),
      child: Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.brand.withValues(alpha: .16)
                : AppColors.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? AppColors.brand.withValues(alpha: .5)
                  : AppColors.borderSoft,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              color: selected ? AppColors.brandBright : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _MarketLoadingView extends StatelessWidget {
  const _MarketLoadingView({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 180),
        const Center(
          child: SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: AppColors.brand,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Center(child: Text(text, style: AppText.label)),
      ],
    );
  }
}

class _MarketErrorView extends StatelessWidget {
  const _MarketErrorView({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 120),
        const Icon(
          Icons.cloud_off_rounded,
          size: 34,
          color: AppColors.textMuted,
        ),
        const SizedBox(height: 14),
        Text(message, textAlign: TextAlign.center, style: AppText.body),
        const SizedBox(height: 16),
        Center(
          child: TextButton(onPressed: onRetry, child: const Text('重新加载')),
        ),
      ],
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
      double y(double price) =>
          size.height - (price - low) / range * size.height;
      canvas.drawLine(Offset(x, y(bar.high)), Offset(x, y(bar.low)), paint);
      final top = y(math.max(bar.open, bar.close));
      final bottom = y(math.min(bar.open, bar.close));
      canvas.drawRect(
        Rect.fromLTRB(
          x - slot * .28,
          top,
          x + slot * .28,
          math.max(top + 1.5, bottom),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MiniCandlesPainter oldDelegate) =>
      oldDelegate.bars != bars;
}

class _TempGauge extends StatelessWidget {
  const _TempGauge({required this.value, required this.color});
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _GaugePainter(value: value),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value.toStringAsFixed(0),
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            Text('情绪温度', style: AppText.tiny),
          ],
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  const _GaugePainter({required this.value});
  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = math.min(size.width / 2, size.height) - 6;
    final center = Offset(size.width / 2, size.height - 6);
    final rect = Rect.fromCircle(center: center, radius: radius);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..color = AppColors.surfaceHigh;
    canvas.drawArc(rect, math.pi, math.pi, false, track);
    final progress = (value / 100).clamp(0.0, 1.0);
    if (progress <= 0) return;
    final shader = const SweepGradient(
      startAngle: math.pi,
      endAngle: math.pi * 2,
      colors: [AppColors.down, AppColors.gold, AppColors.up],
    ).createShader(rect);
    final foreground = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..shader = shader;
    canvas.drawArc(rect, math.pi, math.pi * progress, false, foreground);
  }

  @override
  bool shouldRepaint(covariant _GaugePainter oldDelegate) =>
      oldDelegate.value != value;
}

class _EmotionStat extends StatelessWidget {
  const _EmotionStat({required this.label, required this.value, this.color});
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
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          const SizedBox(height: 3),
          Text(label, style: AppText.tiny),
        ],
      ),
    );
  }
}

class _ScoreRow extends StatelessWidget {
  const _ScoreRow({required this.factor});

  final SentimentFactor factor;

  @override
  Widget build(BuildContext context) {
    final deviation = factor.deviation;
    final color = deviation >= 0 ? AppColors.up : AppColors.down;
    // 15 分作为满格参考，超过后按满格显示
    final ratio = (deviation.abs() / 15).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 66,
                child: Text(factor.label, style: AppText.tiny),
              ),
              Text(factor.reading, style: AppText.tiny),
              const Spacer(),
              Text(
                factor.deviationLabel,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: color,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          SizedBox(
            height: 6,
            child: Row(
              children: [
                Expanded(
                  child: FractionallySizedBox(
                    alignment: Alignment.centerRight,
                    widthFactor: deviation < 0 ? ratio : 0,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.down,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ),
                Container(width: 1, height: 9, color: AppColors.border),
                Expanded(
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: deviation >= 0 ? ratio : 0,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.up,
                        borderRadius: BorderRadius.circular(3),
                      ),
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
}

class _LinkChip extends StatelessWidget {
  const _LinkChip({
    required this.title,
    required this.subtitle,
    required this.color,
    this.onTap,
  });
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap ?? () {},
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .10),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: .28)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(subtitle, style: TextStyle(fontSize: 9.5, color: color)),
          ],
        ),
      ),
    );
  }
}

class _NewsLinkCard extends StatelessWidget {
  const _NewsLinkCard({
    required this.link,
    required this.onSectorTap,
    required this.onStockTap,
  });
  final NewsLink link;
  final void Function(MarketSector sector) onSectorTap;
  final void Function(MarketStock stock) onStockTap;

  @override
  Widget build(BuildContext context) {
    final news = link.news;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: AppColors.card(radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${fmtTime(news.time)} · ${news.source}',
                style: AppText.tiny,
              ),
              const Spacer(),
              if (news.important)
                const TagChip(text: '重要', color: AppColors.gold),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            news.title.isEmpty ? news.content : news.title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              height: 1.5,
              color: AppColors.textPrimary,
            ),
          ),
          if (link.sectors.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: link.sectors
                  .map(
                    (sector) => _MiniTag(
                      text:
                          '${sector.name} ${fmtPercent(sector.changePercent)}',
                      color: AppColors.byChange(sector.changePercent),
                      onTap: () => onSectorTap(sector),
                    ),
                  )
                  .toList(),
            ),
          ],
          if (link.stocks.isNotEmpty) ...[
            const SizedBox(height: 7),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: link.stocks
                  .map(
                    (stock) => _MiniTag(
                      text: '${stock.name} ${fmtPercent(stock.changePercent)}',
                      color: AppColors.byChange(stock.changePercent),
                      onTap: () => onStockTap(stock),
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.text, required this.color, this.onTap});
  final String text;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap ?? () {},
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .10),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: color.withValues(alpha: .26)),
        ),
        child: Text(text, style: TextStyle(fontSize: 10, color: color)),
      ),
    );
  }
}
