import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/format.dart';
import '../core/responsive.dart';
import '../core/ui.dart';
import '../services/live_market_service.dart';
import '../services/news_analysis_service.dart';
import 'today_screen.dart';

class ForumScreen extends StatefulWidget {
  const ForumScreen({super.key});

  @override
  State<ForumScreen> createState() => _ForumScreenState();
}

class _ForumScreenState extends State<ForumScreen> {
  static const _filters = ['全部', '利好', '利空', '重要', 'A股', '宏观', '海外'];

  final List<FlashNewsItem> _items = [];
  final List<FlashNewsItem> _pending = [];
  Map<String, NewsAnalysis> _analysis = {};
  MarketOverview? _overview;
  DateTime? _overviewLoaded;
  Timer? _timer;
  String _filter = '全部';
  bool _loading = true;
  bool _refreshing = false;
  String? _error;
  DateTime? _lastUpdated;

  @override
  void initState() {
    super.initState();
    _loadMarket();
    _load();
    _timer = Timer.periodic(
      const Duration(seconds: 45),
      (_) => _load(background: true),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// 行情用于板块/个股映射与当日验证；失败时仍保留关键词多空判断。
  Future<void> _loadMarket({bool force = false}) async {
    final loaded = _overviewLoaded;
    if (!force &&
        loaded != null &&
        DateTime.now().difference(loaded) < const Duration(minutes: 3)) {
      return;
    }
    try {
      final result = await LiveMarketService.fetchMarketOverview(force: force);
      if (!mounted) return;
      setState(() {
        _overview = result;
        _overviewLoaded = DateTime.now();
        _rebuildAnalysis();
      });
    } catch (_) {
      // 保留旧行情快照，详情页会说明缺失。
    }
  }

  void _rebuildAnalysis() {
    _analysis = NewsAnalysisService.analyzeAll([
      ..._items,
      ..._pending,
    ], _overview);
  }

  Future<void> _load({bool background = false}) async {
    if (_refreshing) return;
    if (!background) setState(() => _refreshing = true);
    try {
      final fresh = await LiveMarketService.fetchFlash();
      if (!mounted) return;
      setState(() {
        _loading = false;
        _refreshing = false;
        _error = null;
        _lastUpdated = DateTime.now();
        if (!background || _items.isEmpty) {
          _items
            ..clear()
            ..addAll(fresh);
          _pending.clear();
        } else {
          final known = {
            ..._items.map((e) => e.id),
            ..._pending.map((e) => e.id),
          };
          final incoming = fresh.where((e) => !known.contains(e.id)).toList();
          _pending.insertAll(0, incoming);
        }
        _rebuildAnalysis();
      });
      _loadMarket(force: !background);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _refreshing = false;
        _error = '快讯暂时不可用，请稍后重试';
      });
    }
  }

  void _mergePending() {
    setState(() {
      _items.insertAll(0, _pending);
      _pending.clear();
      _rebuildAnalysis();
    });
  }

  List<FlashNewsItem> get _filtered =>
      _items.where((item) => _matches(item, _filter)).toList();

  bool _matches(FlashNewsItem item, String filter) {
    if (filter == '全部') return true;
    if (filter == '重要') return item.important;
    if (filter == '利好') {
      return _analysis[item.id]?.tone == NewsTone.bullish;
    }
    if (filter == '利空') {
      return _analysis[item.id]?.tone == NewsTone.bearish;
    }
    final text = '${item.title} ${item.content}';
    const keywords = {
      'A股': ['A股', '沪指', '深证', '创业板', '科创板', '涨停', '跌停', '北向', '沪深'],
      '宏观': [
        '央行',
        '美联储',
        '利率',
        '通胀',
        'CPI',
        'PPI',
        'GDP',
        '财政',
        '加息',
        '降息',
        '人民币',
        '债券',
      ],
      '海外': [
        '美股',
        '美元',
        '美联储',
        '欧洲',
        '日本',
        '英国',
        '俄罗斯',
        '特朗普',
        '原油',
        '黄金',
        '比特币',
        '纳指',
        '标普',
        '道指',
      ],
    };
    return keywords[filter]!.any(text.contains);
  }

  Color _toneColor(NewsTone? tone) => switch (tone) {
    NewsTone.bullish => AppColors.up,
    NewsTone.bearish => AppColors.down,
    _ => AppColors.textSecondary,
  };

  void _openAnalysis(FlashNewsItem item) {
    final analysis =
        _analysis[item.id] ?? NewsAnalysisService.analyze(item, _overview);
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => NewsAnalysisScreen(analysis: analysis)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -1),
          radius: 1.2,
          colors: [Color(0xFF241B36), AppColors.bg],
          stops: [0, .6],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _header(),
            _filterBar(),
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
    final gutter = context.pageGutter;
    return ContentWidth(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          context.isCompact ? 20 : gutter,
          10,
          context.isCompact ? 12 : gutter,
          8,
        ),
        child: Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('热点论坛', style: AppText.h1),
                  SizedBox(height: 3),
                  Text('利好利空标注 · 板块个股映射 · 点开看结论', style: AppText.label),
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
                tooltip: '刷新',
                onTap: () => _load(),
              ),
          ],
        ),
      ),
    );
  }

  Widget _filterBar() {
    return ContentWidth(
      child: SizedBox(
        height: 38,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: context.pageGutter),
          itemCount: _filters.length,
          separatorBuilder: (_, _) => const SizedBox(width: 7),
          itemBuilder: (context, i) {
            final filter = _filters[i];
            final selected = filter == _filter;
            final color = filter == '利好'
                ? AppColors.up
                : (filter == '利空' ? AppColors.down : AppColors.brand);
            return Pressable(
              onTap: () => setState(() => _filter = filter),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: selected
                      ? color.withValues(alpha: .18)
                      : AppColors.surfaceGlass,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: selected ? color : AppColors.borderSoft,
                  ),
                ),
                child: Text(
                  filter,
                  style: TextStyle(
                    fontSize: 11,
                    color: selected ? color : AppColors.textSecondary,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            );
          },
        ),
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
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: AppColors.brand,
            ),
          ),
        ),
        SizedBox(height: 14),
        Center(child: Text('正在捕捉市场热点…', style: AppText.label)),
      ],
    );
  }

  Widget _list() {
    final filtered = _filtered;
    final bullish = _items
        .where((e) => _analysis[e.id]?.tone == NewsTone.bullish)
        .length;
    final bearish = _items
        .where((e) => _analysis[e.id]?.tone == NewsTone.bearish)
        .length;
    return ContentWidth(
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          context.pageGutter,
          4,
          context.pageGutter,
          28,
        ),
        children: [
          Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: AppColors.down,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              const Text(
                '45 秒自动捕捉',
                style: TextStyle(fontSize: 10, color: AppColors.textMuted),
              ),
              const Spacer(),
              Text(
                _lastUpdated == null ? '--' : '更新于 ${fmtTime(_lastUpdated!)}',
                style: const TextStyle(
                  fontSize: 10,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: AppColors.card(radius: 13),
            child: Row(
              children: [
                _ToneCount(label: '利好', value: bullish, color: AppColors.up),
                _ToneCount(label: '利空', value: bearish, color: AppColors.down),
                _ToneCount(
                  label: '中性',
                  value: _items.length - bullish - bearish,
                  color: AppColors.textSecondary,
                ),
                Expanded(
                  child: Text(
                    _overview == null ? '行情未加载，仅按文本判断' : '已联动当日板块/个股行情',
                    textAlign: TextAlign.right,
                    style: AppText.tiny,
                  ),
                ),
              ],
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 9),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.gold,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => _load(),
                    child: const Text(
                      '重试',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: AppColors.brandBright,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (_pending.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Pressable(
                onTap: _mergePending,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.brand.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.brand.withValues(alpha: .3),
                    ),
                  ),
                  child: Text(
                    '发现 ${_pending.length} 条新快讯，点击查看',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.brandBright,
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 10),
          if (filtered.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 100),
              child: EmptyHint(text: '当前分类暂无快讯，可切换分类或稍后刷新。'),
            )
          else if (context.isCompact)
            ...filtered.map(_newsCard)
          else
            _newsGrid(filtered),
          const SizedBox(height: 14),
          const Text(
            '多空判断由关键词规则生成，仅供参考，不构成投资建议。',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 9.5, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _newsGrid(List<FlashNewsItem> items) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 1250 ? 3 : 2;
        const spacing = 14.0;
        return Row(
          key: const ValueKey('forum-desktop-columns'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: List.generate(columns, (column) {
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  right: column == columns - 1 ? 0 : spacing,
                ),
                child: Column(
                  children: [
                    for (var i = column; i < items.length; i += columns)
                      _newsCard(items[i]),
                  ],
                ),
              ),
            );
          }),
        );
      },
    );
  }

  Widget _newsCard(FlashNewsItem item) {
    final analysis = _analysis[item.id];
    final isToday = fmtDate(item.time) == fmtDate(DateTime.now());
    final color = _toneColor(analysis?.tone);
    var body = item.content;
    if (item.title.isNotEmpty && body.startsWith('【${item.title}】')) {
      body = body.substring(item.title.length + 2).trim();
    }
    return Pressable(
      onTap: () => _openAnalysis(item),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: item.important
              ? AppColors.up.withValues(alpha: .055)
              : AppColors.surface.withValues(alpha: .82),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: analysis == null || analysis.tone == NewsTone.neutral
                ? (item.important
                      ? AppColors.up.withValues(alpha: .22)
                      : AppColors.borderSoft)
                : color.withValues(alpha: .30),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  isToday
                      ? fmtTime(item.time)
                      : '${fmtDateShort(item.time)} ${fmtTime(item.time)}',
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppColors.textMuted,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 8),
                if (item.important)
                  const TagChip(text: '重要', color: AppColors.up)
                else
                  TagChip(
                    text: item.source.isEmpty ? '金十快讯' : item.source,
                    color: AppColors.textSecondary,
                  ),
                const Spacer(),
                if (analysis != null) ToneBadge(analysis: analysis),
              ],
            ),
            if (item.title.isNotEmpty) ...[
              const SizedBox(height: 9),
              Text(
                item.title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  height: 1.45,
                ),
              ),
            ],
            if (body.isNotEmpty && body != item.title) ...[
              const SizedBox(height: 7),
              Text(
                body,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                  height: 1.65,
                ),
              ),
            ],
            if (analysis != null) ...[
              if (analysis.hasImpact) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ...analysis.positiveSectors
                        .take(2)
                        .map(
                          (s) => _ImpactChip(
                            label: '利好 ${s.name}',
                            pct: s.changePercent,
                            color: AppColors.up,
                          ),
                        ),
                    ...analysis.negativeSectors
                        .take(2)
                        .map(
                          (s) => _ImpactChip(
                            label: '利空 ${s.name}',
                            pct: s.changePercent,
                            color: AppColors.down,
                          ),
                        ),
                    ...analysis.positiveStocks
                        .take(2)
                        .map(
                          (s) => _ImpactChip(
                            label: '利好 ${s.name}',
                            pct: s.changePercent,
                            color: AppColors.up,
                          ),
                        ),
                    ...analysis.negativeStocks
                        .take(2)
                        .map(
                          (s) => _ImpactChip(
                            label: '利空 ${s.name}',
                            pct: s.changePercent,
                            color: AppColors.down,
                          ),
                        ),
                  ],
                ),
              ],
              const SizedBox(height: 9),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: color.withValues(alpha: .18)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      analysis.headline,
                      style: TextStyle(
                        fontSize: 11,
                        color: color,
                        height: 1.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Row(
                      children: [
                        Text(
                          '查看多空分析结论',
                          style: TextStyle(
                            fontSize: 10,
                            color: AppColors.brandBright,
                          ),
                        ),
                        SizedBox(width: 3),
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: 12,
                          color: AppColors.brandBright,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ToneCount extends StatelessWidget {
  const _ToneCount({
    required this.label,
    required this.value,
    required this.color,
  });
  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 14),
      child: Row(
        children: [
          Text(
            '$value',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          const SizedBox(width: 4),
          Text(label, style: AppText.tiny),
        ],
      ),
    );
  }
}

class ToneBadge extends StatelessWidget {
  const ToneBadge({super.key, required this.analysis, this.large = false});

  final NewsAnalysis analysis;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final color = switch (analysis.tone) {
      NewsTone.bullish => AppColors.up,
      NewsTone.bearish => AppColors.down,
      NewsTone.neutral => AppColors.textSecondary,
    };
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: large ? 12 : 8,
        vertical: large ? 6 : 3,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: .4)),
      ),
      child: Text(
        large
            ? '${analysis.toneLabel} · 强度 ${analysis.score}'
            : analysis.toneLabel,
        style: TextStyle(
          fontSize: large ? 13 : 10,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _ImpactChip extends StatelessWidget {
  const _ImpactChip({
    required this.label,
    required this.pct,
    required this.color,
  });
  final String label;
  final double pct;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: color.withValues(alpha: .26)),
      ),
      child: Text(
        '$label ${fmtPercent(pct)}',
        style: TextStyle(fontSize: 10, color: color),
      ),
    );
  }
}

/// 新闻多空分析详情：方向、影响板块与个股、结论与当日行情验证。
class NewsAnalysisScreen extends StatelessWidget {
  const NewsAnalysisScreen({super.key, required this.analysis});

  final NewsAnalysis analysis;

  @override
  Widget build(BuildContext context) {
    final news = analysis.news;
    final color = switch (analysis.tone) {
      NewsTone.bullish => AppColors.up,
      NewsTone.bearish => AppColors.down,
      NewsTone.neutral => AppColors.textSecondary,
    };
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('多空分析结论'),
            Text(
              '${news.source} · ${fmtDateTime(news.time)}',
              style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
      body: ContentWidth(
        maxWidth: 1280,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            context.pageGutter,
            6,
            context.pageGutter,
            32,
          ),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [color.withValues(alpha: .18), AppColors.surface],
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: color.withValues(alpha: .28)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ToneBadge(analysis: analysis, large: true),
                      const Spacer(),
                      if (analysis.mixed)
                        const TagChip(text: '多空并存', color: AppColors.gold),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    analysis.headline,
                    style: const TextStyle(fontSize: 14, height: 1.6),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _section(
              title: '分析结论',
              child: Text(
                analysis.conclusion,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.8,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            if (analysis.positiveSectors.isNotEmpty)
              _impactSection(
                context,
                title: '利好板块（点击进入成分股）',
                sectors: analysis.positiveSectors,
                color: AppColors.up,
              ),
            if (analysis.negativeSectors.isNotEmpty)
              _impactSection(
                context,
                title: '利空板块（点击进入成分股）',
                sectors: analysis.negativeSectors,
                color: AppColors.down,
              ),
            if (analysis.relatedSectors.isNotEmpty)
              _impactSection(
                context,
                title: '相关板块（方向不明）',
                sectors: analysis.relatedSectors,
                color: AppColors.textSecondary,
              ),
            if (analysis.positiveStocks.isNotEmpty)
              _stockSection(
                context,
                title: '利好个股（新闻点名）',
                stocks: analysis.positiveStocks,
                color: AppColors.up,
              ),
            if (analysis.negativeStocks.isNotEmpty)
              _stockSection(
                context,
                title: '利空个股（新闻点名）',
                stocks: analysis.negativeStocks,
                color: AppColors.down,
              ),
            if (analysis.leaderStocks.isNotEmpty)
              _stockSection(
                context,
                title: '受影响板块领涨股（联动参考）',
                stocks: analysis.leaderStocks,
                color: AppColors.gold,
              ),
            if (analysis.reasons.isNotEmpty)
              _section(
                title: '判断依据',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: analysis.reasons
                      .map(
                        (reason) => Padding(
                          padding: const EdgeInsets.only(bottom: 7),
                          child: Text(
                            '· $reason',
                            style: const TextStyle(
                              fontSize: 11.5,
                              height: 1.6,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            _section(
              title: '当日行情验证',
              child: Text(
                analysis.marketCheck,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.7,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            _section(
              title: '快讯原文',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (news.title.isNotEmpty)
                    Text(
                      news.title,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        height: 1.5,
                      ),
                    ),
                  if (news.content.isNotEmpty &&
                      news.content != news.title) ...[
                    const SizedBox(height: 8),
                    Text(
                      news.content,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.75,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              '说明：方向由公开多空关键词加权得出，板块与个股通过文本名称匹配及宏观主题规则映射，'
              '行情验证使用当日真实涨跌。规则可能误读语境，结论仅供参考，不构成投资建议。',
              style: TextStyle(
                fontSize: 10,
                height: 1.6,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _section({required String title, required Widget child}) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: AppColors.card(radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppText.title),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _impactSection(
    BuildContext context, {
    required String title,
    required List<MarketSector> sectors,
    required Color color,
  }) {
    return _section(
      title: title,
      child: Wrap(
        spacing: 7,
        runSpacing: 7,
        children: sectors
            .map(
              (sector) => Pressable(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => TodaySectorScreen(sector: sector),
                  ),
                ),
                child: _ImpactChip(
                  label: sector.name,
                  pct: sector.changePercent,
                  color: color,
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _stockSection(
    BuildContext context, {
    required String title,
    required List<MarketStock> stocks,
    required Color color,
  }) {
    return _section(
      title: title,
      child: Wrap(
        spacing: 7,
        runSpacing: 7,
        children: stocks
            .map(
              (stock) => Pressable(
                onTap: () => openTodayStock(context, stock, '沪深北 A 股'),
                child: _ImpactChip(
                  label: stock.name,
                  pct: stock.changePercent,
                  color: color,
                ),
              ),
            )
            .toList(),
      ),
    );
  }
}
