import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/format.dart';
import '../core/ui.dart';
import '../services/live_market_service.dart';

class ForumScreen extends StatefulWidget {
  const ForumScreen({super.key});

  @override
  State<ForumScreen> createState() => _ForumScreenState();
}

class _ForumScreenState extends State<ForumScreen> {
  static const _filters = ['全部', '重要', 'A股', '宏观', '海外'];

  final List<FlashNewsItem> _items = [];
  final List<FlashNewsItem> _pending = [];
  final Set<String> _expanded = {};
  Timer? _timer;
  String _filter = '全部';
  bool _loading = true;
  bool _refreshing = false;
  String? _error;
  DateTime? _lastUpdated;

  @override
  void initState() {
    super.initState();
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
          final known = {..._items.map((e) => e.id), ..._pending.map((e) => e.id)};
          final incoming = fresh.where((e) => !known.contains(e.id)).toList();
          _pending.insertAll(0, incoming);
        }
      });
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
    });
  }

  List<FlashNewsItem> get _filtered =>
      _items.where((item) => _matches(item, _filter)).toList();

  bool _matches(FlashNewsItem item, String filter) {
    if (filter == '全部') return true;
    if (filter == '重要') return item.important;
    final text = '${item.title} ${item.content}';
    const keywords = {
      'A股': ['A股', '沪指', '深证', '创业板', '科创板', '涨停', '跌停', '北向', '沪深'],
      '宏观': ['央行', '美联储', '利率', '通胀', 'CPI', 'PPI', 'GDP', '财政', '加息', '降息', '人民币', '债券'],
      '海外': ['美股', '美元', '美联储', '欧洲', '日本', '英国', '俄罗斯', '特朗普', '原油', '黄金', '比特币', '纳指', '标普', '道指'],
    };
    return keywords[filter]!.any(text.contains);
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 12, 8),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('热点论坛', style: AppText.h1),
                SizedBox(height: 3),
                Text('多源聚合 · 金十 / 东财 / 新浪', style: AppText.label),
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

  Widget _filterBar() {
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: _filters.length,
        separatorBuilder: (_, _) => const SizedBox(width: 7),
        itemBuilder: (context, i) {
          final filter = _filters[i];
          final selected = filter == _filter;
          return Pressable(
            onTap: () => setState(() => _filter = filter),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
              decoration: BoxDecoration(
                color: selected
                    ? AppColors.brand.withValues(alpha: .18)
                    : AppColors.surfaceGlass,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: selected ? AppColors.brand : AppColors.borderSoft,
                ),
              ),
              child: Text(
                filter,
                style: TextStyle(
                  fontSize: 11,
                  color: selected ? AppColors.brandBright : AppColors.textSecondary,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
          );
        },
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
        Center(child: Text('正在捕捉市场热点…', style: AppText.label)),
      ],
    );
  }

  Widget _list() {
    final filtered = _filtered;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        Row(
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(color: AppColors.down, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            const Text('45 秒自动捕捉',
                style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
            const Spacer(),
            Text(
              _lastUpdated == null ? '--' : '更新于 ${fmtTime(_lastUpdated!)}',
              style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
            ),
          ],
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 9),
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
                  border: Border.all(color: AppColors.brand.withValues(alpha: .3)),
                ),
                child: Text(
                  '发现 ${_pending.length} 条新快讯，点击查看',
                  style: const TextStyle(fontSize: 11.5, color: AppColors.brandBright),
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
        else
          ...filtered.map(_newsCard),
        const SizedBox(height: 14),
        const Text(
          '资讯来自公开快讯，仅供参考，不构成投资建议。',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 9.5, color: AppColors.textMuted),
        ),
      ],
    );
  }

  Widget _newsCard(FlashNewsItem item) {
    final expanded = _expanded.contains(item.id);
    final isToday = fmtDate(item.time) == fmtDate(DateTime.now());
    var body = item.content;
    if (item.title.isNotEmpty && body.startsWith('【${item.title}】')) {
      body = body.substring(item.title.length + 2).trim();
    }
    return Pressable(
      onTap: () => setState(() {
        expanded ? _expanded.remove(item.id) : _expanded.add(item.id);
      }),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: item.important
              ? AppColors.up.withValues(alpha: .055)
              : AppColors.surface.withValues(alpha: .82),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: item.important
                ? AppColors.up.withValues(alpha: .22)
                : AppColors.borderSoft,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  isToday ? fmtTime(item.time) : '${fmtDateShort(item.time)} ${fmtTime(item.time)}',
                  style: const TextStyle(
                      fontSize: 10,
                      color: AppColors.textMuted,
                      fontFeatures: [FontFeature.tabularFigures()]),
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
                Icon(
                  expanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                  size: 16,
                  color: AppColors.textMuted,
                ),
              ],
            ),
            if (item.title.isNotEmpty) ...[
              const SizedBox(height: 9),
              Text(
                item.title,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, height: 1.45),
              ),
            ],
            if (body.isNotEmpty && body != item.title) ...[
              const SizedBox(height: 7),
              Text(
                body,
                maxLines: expanded ? null : 3,
                overflow: expanded ? TextOverflow.visible : TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 12, color: AppColors.textSecondary, height: 1.65),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
