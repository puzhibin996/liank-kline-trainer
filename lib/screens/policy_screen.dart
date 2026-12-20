import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/format.dart';
import '../core/links.dart';
import '../core/responsive.dart';
import '../services/policy_service.dart';

/// 政策与行业会议决策聚合页。
/// 三端三套布局：Web/PC 三栏、平板两栏、手机单列三 Tab；详情为右侧抽屉/全屏。
class PolicyScreen extends StatefulWidget {
  const PolicyScreen({super.key});

  @override
  State<PolicyScreen> createState() => _PolicyScreenState();
}

class _PolicyScreenState extends State<PolicyScreen> with WidgetsBindingObserver {
  final TextEditingController _search = TextEditingController();

  PolicyOverview? _data;
  bool _loading = true;
  bool _refreshing = false;
  String? _error;
  int _range = 30;
  String _field = '全部';
  int _meetingTab = 0;
  int _mobileTab = 0;
  Timer? _ticker;
  DateTime? _nextSyncAt;
  int _remaining = 0;
  bool _visible = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 页面不可见（切到后台）时跳过自动刷新，回到前台后按倒计时补一次。
    _visible = state == AppLifecycleState.resumed;
  }

  void _tick() {
    final target = _nextSyncAt;
    if (target == null || _data == null) return;
    final remaining = target.difference(DateTime.now()).inSeconds;
    if (remaining <= 0) {
      if (_remaining != 0) setState(() => _remaining = 0);
      if (_visible && !_refreshing) _load(silent: true);
      return;
    }
    if (remaining != _remaining) setState(() => _remaining = remaining);
  }

  Future<void> _load({bool force = false, bool silent = false}) async {
    if (_refreshing) return;
    setState(() {
      _refreshing = true;
      if (!silent) _loading = _data == null;
    });
    try {
      final result = await PolicyService.fetchOverview(range: _range, force: force);
      if (!mounted) return;
      final seconds = result.nextSyncInSeconds > 0
          ? result.nextSyncInSeconds
          : (result.intervalSeconds > 0 ? result.intervalSeconds : 600);
      setState(() {
        _data = result;
        _loading = false;
        _refreshing = false;
        _error = null;
        _nextSyncAt = DateTime.now().add(Duration(seconds: seconds));
        _remaining = seconds;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _refreshing = false;
        // 失败后 60 秒再试，避免倒计时归零后每秒重试。
        _nextSyncAt = DateTime.now().add(const Duration(seconds: 60));
        _remaining = 60;
        _error = '聚合接口暂时不可用：${error.toString().replaceFirst('Exception: ', '')}';
      });
    }
  }

  void _switchRange(int range) {
    if (_range == range) return;
    setState(() {
      _range = range;
      _loading = true;
      _field = '全部';
    });
    _load();
  }

  List<PolicyItem> get _filteredItems {
    final data = _data;
    if (data == null) return const [];
    var items = data.items;
    if (_field != '全部') {
      items = items.where((item) => item.tags.contains(_field)).toList();
    }
    final keyword = _search.text.trim();
    if (keyword.isNotEmpty) {
      items = items
          .where(
            (item) =>
                item.title.contains(keyword) ||
                item.summary.contains(keyword) ||
                item.keyPoints.any((point) => point.contains(keyword)),
          )
          .toList();
    }
    return items;
  }

  List<PolicyMeeting> get _meetingList {
    final data = _data;
    if (data == null) return const [];
    return _meetingTab == 0 ? data.meetings : data.industryEvents;
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final gutter = context.pageGutter;
    final isMobile = width < 768;
    final isWide = width >= 1280;
    final data = _data;

    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -1),
          radius: 1.3,
          colors: [Color(0xFF152036), AppColors.bg],
          stops: [0, .6],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _header(gutter, isMobile),
            if (data != null) _statusBar(gutter),
            Expanded(child: _content(isMobile, isWide, gutter)),
          ],
        ),
      ),
    );
  }

  // ---------- 顶部 ----------

  Widget _header(double gutter, bool isMobile) {
    final data = _data;
    final fieldChips = <Widget>[
      _chip('全部', _field == '全部', () => setState(() => _field = '全部')),
      for (final field in data?.topFields ?? const <PolicyFieldStat>[])
        _chip(field.name, _field == field.name, () => setState(() => _field = field.name)),
    ];

    return ContentWidth(
      child: Padding(
        padding: EdgeInsets.fromLTRB(gutter, 16, gutter, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text('政策与行业会议', style: AppText.h1),
                          const SizedBox(width: 8),
                          if (_error != null)
                            const TagChip(text: '数据延迟', color: AppColors.gold)
                          else if (data != null && data.hasFailure)
                            TagChip(
                              text: '${data.sources.length - data.healthySources} 源异常',
                              color: AppColors.gold,
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        '会议定调 → 部委发文 → 交易所落地 → 板块影响，全部来自公开信息',
                        style: AppText.label,
                      ),
                    ],
                  ),
                ),
                if (!isMobile) ...[
                  _rangeSelector(),
                  const SizedBox(width: 12),
                  _refreshButton(),
                ],
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _searchBox()),
                if (isMobile) ...[
                  const SizedBox(width: 8),
                  _rangeSelector(compact: true),
                  const SizedBox(width: 8),
                  _refreshButton(),
                ],
              ],
            ),
            if (data != null && data.topFields.isNotEmpty) ...[
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: fieldChips),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _searchBox() {
    return TextField(
      controller: _search,
      onChanged: (_) => setState(() {}),
      style: const TextStyle(fontSize: 13),
      decoration: InputDecoration(
        hintText: '搜索标题、摘要或关键决策句，例如「条例」',
        hintStyle: const TextStyle(fontSize: 12, color: AppColors.textMuted),
        prefixIcon: const Icon(Icons.search_rounded, size: 19, color: AppColors.textMuted),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                tooltip: '清空',
                icon: const Icon(Icons.close_rounded, size: 17, color: AppColors.textMuted),
                onPressed: () => setState(_search.clear),
              ),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 11),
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
          borderSide: const BorderSide(color: AppColors.brandBright),
        ),
      ),
    );
  }

  Widget _rangeSelector({bool compact = false}) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderSoft),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final range in const [7, 30, 90])
            GestureDetector(
              onTap: () => _switchRange(range),
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12, vertical: 6),
                decoration: BoxDecoration(
                  color: _range == range ? AppColors.brand.withValues(alpha: .22) : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  '$range天',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: _range == range ? FontWeight.w600 : FontWeight.w400,
                    color: _range == range ? AppColors.textPrimary : AppColors.textMuted,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _refreshButton() {
    return SizedBox(
      width: 38,
      height: 38,
      child: IconButton(
        tooltip: '立即同步',
        padding: EdgeInsets.zero,
        onPressed: _refreshing ? null : () => _load(force: true),
        icon: _refreshing
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 1.8, color: AppColors.brandBright),
              )
            : const Icon(Icons.refresh_rounded, size: 20, color: AppColors.textSecondary),
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          decoration: BoxDecoration(
            color: selected ? AppColors.brand.withValues(alpha: .18) : AppColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? AppColors.brandBright.withValues(alpha: .6) : AppColors.borderSoft,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              color: selected ? AppColors.textPrimary : AppColors.textSecondary,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }

  // ---------- 状态条 ----------

  Widget _statusBar(double gutter) {
    final data = _data!;
    final syncText = data.updatedAt == null ? '--' : fmtDateTime(data.updatedAt!);
    final countdown = _refreshCountdown;
    return ContentWidth(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: gutter),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: AppColors.surfaceGlass,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.borderSoft),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final source in data.sources) _sourceChip(source),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(Icons.schedule_rounded, size: 13, color: AppColors.textMuted),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      '同步于 $syncText · 下次同步 $countdown',
                      style: AppText.tiny,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    '近 ${data.range} 天 ${data.decisionCount} 条',
                    style: AppText.tiny,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String get _refreshCountdown {
    if (_nextSyncAt == null) return '--';
    if (_remaining <= 0) return '即将刷新';
    if (_remaining >= 60) return '${(_remaining / 60).ceil()} 分钟后';
    return '$_remaining 秒后';
  }

  Widget _sourceChip(PolicySourceStatus source) {
    final color = source.ok ? AppColors.down : AppColors.up;
    final label = source.ok
        ? '${source.name} ${source.count}'
        : '${source.name} 失败${source.stale ? '（用缓存）' : ''}';
    return Tooltip(
      message: source.ok
          ? '${source.name}：${source.count} 条，耗时 ${source.ms}ms'
          : '${source.name}：${source.error}',
      child: Padding(
        padding: const EdgeInsets.only(right: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
            Text(label, style: const TextStyle(fontSize: 10.5, color: AppColors.textSecondary)),
          ],
        ),
      ),
    );
  }

  // ---------- 主体 ----------

  Widget _content(bool isMobile, bool isWide, double gutter) {
    if (_loading) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.brandBright),
        ),
      );
    }
    final data = _data;
    if (data == null) {
      return _errorState(gutter);
    }

    if (isMobile) {
      return Column(
        children: [
          _mobileTabs(gutter),
          Expanded(child: _mobilePanel()),
          _brandFooter(gutter),
        ],
      );
    }

    final kpi = _kpiRow(gutter);
    final panels = isWide
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 3, child: _timelinePanel()),
              const VerticalDivider(width: 1, color: AppColors.borderSoft),
              Expanded(flex: 4, child: _feedPanel()),
              const VerticalDivider(width: 1, color: AppColors.borderSoft),
              Expanded(flex: 3, child: _insightPanel()),
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 4, child: _timelinePanel()),
              const VerticalDivider(width: 1, color: AppColors.borderSoft),
              Expanded(
                flex: 5,
                child: Column(
                  children: [
                    Expanded(flex: 3, child: _feedPanel()),
                    const Divider(height: 1, color: AppColors.borderSoft),
                    Expanded(flex: 2, child: _insightPanel()),
                  ],
                ),
              ),
            ],
          );

    return Column(
      children: [
        kpi,
        const SizedBox(height: 10),
        Expanded(child: panels),
        _footnote(gutter),
        _brandFooter(gutter),
      ],
    );
  }

  /// 底部品牌标识：与侧栏 Logo 同一套渐变，保持页面收口。
  Widget _brandFooter(double gutter) {
    return ContentWidth(
      child: Padding(
        padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                gradient: AppColors.brandGradient,
                borderRadius: BorderRadius.circular(6),
              ),
              alignment: Alignment.center,
              child: const Text(
                'K',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 7),
            const Text('练K · 政策与行业会议聚合', style: AppText.tiny),
            const SizedBox(width: 6),
            Text(
              '· 公开数据',
              style: AppText.tiny.copyWith(color: AppColors.textMuted.withValues(alpha: .7)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mobileTabs(double gutter) {
    const labels = ['会议', '决策', '结论'];
    return Padding(
      padding: EdgeInsets.fromLTRB(gutter, 10, gutter, 8),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _mobileTab = i),
                child: Container(
                  margin: EdgeInsets.only(right: i == labels.length - 1 ? 0 : 8),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _mobileTab == i
                        ? AppColors.brand.withValues(alpha: .18)
                        : AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _mobileTab == i ? AppColors.brandBright : AppColors.borderSoft,
                    ),
                  ),
                  child: Text(
                    labels[i],
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: _mobileTab == i ? FontWeight.w600 : FontWeight.w400,
                      color: _mobileTab == i ? AppColors.textPrimary : AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _mobilePanel() {
    return switch (_mobileTab) {
      0 => _timelinePanel(),
      1 => _feedPanel(),
      _ => _insightPanel(),
    };
  }

  Widget _kpiRow(double gutter) {
    final data = _data!;
    final cards = [
      _kpiCard('决策条目', '${data.decisionCount}', '近 ${data.range} 天去重后'),
      _kpiCard('进行中会议', '${data.ongoingMeetings}', '含官方通稿确认'),
      _kpiCard('未来节点', '${data.upcomingNodes}', '会议与行业大会'),
      _kpiCard('主导议题', data.topField, '强度≥4 共 ${data.highLevelCount} 条'),
    ];
    return ContentWidth(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: gutter),
        child: Row(
          children: [
            for (var i = 0; i < cards.length; i++) ...[
              Expanded(child: cards[i]),
              if (i != cards.length - 1) const SizedBox(width: 10),
            ],
          ],
        ),
      ),
    );
  }

  Widget _kpiCard(String label, String value, String hint) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        gradient: AppColors.deckGradient,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.label),
          const SizedBox(height: 6),
          Text(
            value,
            style: AppText.display.copyWith(fontSize: 22),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(hint, style: AppText.tiny, maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }

  Widget _footnote(double gutter) {
    return ContentWidth(
      child: Padding(
        padding: EdgeInsets.fromLTRB(gutter, 4, gutter, 6),
        child: Row(
          children: [
            const Icon(Icons.info_outline_rounded, size: 12, color: AppColors.textMuted),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                '媒体内容仅保存标题、摘要与原文链接；结论由规则与公开数据生成，不构成投资建议。',
                style: AppText.tiny,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _errorState(double gutter) {
    return ContentWidth(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: gutter),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 34, color: AppColors.textMuted),
              const SizedBox(height: 10),
              Text(_error ?? '暂无政策数据', style: AppText.body, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => _load(force: true),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AppColors.border),
                  foregroundColor: AppColors.textPrimary,
                ),
                child: const Text('重新加载'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------- 左：会议时间轴 ----------

  Widget _timelinePanel() {
    final list = _meetingList;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _panelHeader(
          '会议时间轴',
          hint: _meetingTab == 0 ? '政务会议 · 含通稿并入' : '行业大会 · 当年与次年',
          trailing: _segment(
            ['政务会议', '行业大会'],
            _meetingTab,
            (index) => setState(() => _meetingTab = index),
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? _empty('暂无会议数据', '公开源暂未返回会议通稿或行业大会信息')
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 16),
                  itemCount: list.length,
                  itemBuilder: (context, index) => _meetingCard(list[index]),
                ),
        ),
      ],
    );
  }

  Widget _meetingCard(PolicyMeeting meeting) {
    final statusColor = meeting.isOngoing
        ? AppColors.brandBright
        : (meeting.isEnded ? AppColors.textMuted : AppColors.gold);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                TagChip(text: meeting.status, color: statusColor),
                const SizedBox(width: 6),
                TagChip(
                  text: meeting.confidence,
                  color: meeting.isInferred ? AppColors.gold : AppColors.brandBright,
                ),
                const Spacer(),
                Text(
                  meeting.isEnded ? meeting.rangeLabel : meeting.countdownLabel,
                  style: AppText.tiny,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              meeting.name,
              style: AppText.title,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 5),
            Text(
              [
                if (meeting.city.isNotEmpty) meeting.city,
                if (meeting.host.isNotEmpty) meeting.host,
                if (meeting.start != null) meeting.rangeLabel,
              ].join(' · '),
              style: AppText.tiny,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (meeting.agenda.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final item in meeting.agenda.take(3))
                    TagChip(text: item, color: AppColors.textSecondary),
                ],
              ),
            ],
            if (meeting.decisions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: AppColors.surfaceHigh.withValues(alpha: .6),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('会议决定 / 部署', style: AppText.label),
                    const SizedBox(height: 4),
                    for (final line in meeting.decisions.take(3))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text('· $line', style: AppText.body.copyWith(fontSize: 12)),
                      ),
                  ],
                ),
              ),
            ],
            if (meeting.reports.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                '相关报道 ${meeting.reports.length} 条',
                style: AppText.tiny,
              ),
            ],
            if (meeting.isInferred) ...[
              const SizedBox(height: 5),
              Text(
                '依据：${meeting.basis}',
                style: AppText.tiny.copyWith(color: AppColors.gold.withValues(alpha: .8)),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            if (meeting.website.isNotEmpty) ...[
              const SizedBox(height: 5),
              _ExternalLink(url: meeting.website, label: '大会官网'),
            ],
          ],
        ),
      ),
    );
  }

  // ---------- 中：决策内容流 ----------

  Widget _feedPanel() {
    final items = _filteredItems;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _panelHeader(
          '决策内容流',
          hint: '${items.length} 条 · 按发布日期倒序',
          trailing: _field == '全部'
              ? null
              : TagChip(text: _field, color: AppColors.brandBright),
        ),
        Expanded(
          child: items.isEmpty
              ? _empty('没有符合条件的条目', '调整时间范围、主题标签或清空搜索关键词')
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 16),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) => _itemCard(items[index]),
                ),
        ),
      ],
    );
  }

  Widget _itemCard(PolicyItem item) {
    return _card(
      onTap: () => _openItem(item),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              TagChip(text: item.kind.isEmpty ? '文件' : item.kind, color: AppColors.brandBright),
              const SizedBox(width: 6),
              if (item.strength >= 4)
                TagChip(text: '强度 ${item.strength}', color: AppColors.gold),
              const Spacer(),
              Text(
                item.pubDate == null ? '日期待确认' : item.dateLabel,
                style: AppText.tiny,
              ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            item.title,
            style: AppText.title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 5),
          Text(
            [
              item.source,
              if (item.org.isNotEmpty) item.org,
              if (item.docNo.isNotEmpty) item.docNo,
            ].join(' · '),
            style: AppText.tiny,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (item.summary.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              item.summary,
              style: AppText.body.copyWith(fontSize: 12.5),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (item.tags.isNotEmpty) ...[
            const SizedBox(height: 7),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final tag in item.tags.take(3))
                  TagChip(text: tag, color: AppColors.textSecondary),
                for (final sector in item.sectors.take(2))
                  TagChip(text: sector, color: AppColors.textMuted),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ---------- 右：结论与证据 ----------

  Widget _insightPanel() {
    final data = _data!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _panelHeader('结论与证据', hint: '每条结论均带指标、依据与来源'),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 16),
            children: [
              if (data.outlook != null) _outlookCard(data.outlook!),
              for (final conclusion in data.conclusions) _conclusionCard(conclusion),
              const SizedBox(height: 6),
              _topicDistribution(data),
              const SizedBox(height: 12),
              _agendaList(data),
            ],
          ),
        ),
      ],
    );
  }

  /// 大局观判断：置顶展示，点开可看驱动、风险与证据。
  Widget _outlookCard(PolicyOutlook outlook) {
    final stanceColor = switch (outlook.stance) {
      '偏支持' => AppColors.brandBright,
      '偏约束' => AppColors.gold,
      _ => AppColors.textSecondary,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showPanel(_PolicyOutlookSheet(outlook: outlook)),
          borderRadius: BorderRadius.circular(16),
          child: Ink(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF18243A), Color(0xFF10151F)],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.brand.withValues(alpha: .35)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.brand.withValues(alpha: .22),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          '大局观',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: AppColors.brandBright,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      TagChip(text: outlook.stance, color: stanceColor),
                      const Spacer(),
                      TagChip(
                        text: '置信度 ${outlook.confidence}',
                        color: outlook.confidence == '高'
                            ? AppColors.brandBright
                            : AppColors.gold,
                      ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Text(outlook.headline, style: AppText.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 6),
                  Text(
                    outlook.summary,
                    style: AppText.body.copyWith(fontSize: 12, height: 1.65),
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      Text('驱动 ${outlook.drivers.length} 项 · 风险 ${outlook.risks.length} 条', style: AppText.tiny),
                      const Spacer(),
                      const Icon(Icons.chevron_right_rounded, size: 16, color: AppColors.textMuted),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _conclusionCard(PolicyConclusion conclusion) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: _card(
        onTap: () => _openConclusion(conclusion),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(conclusion.title, style: AppText.label)),
                TagChip(
                  text: '置信度 ${conclusion.confidence}',
                  color: conclusion.confidence == '高' ? AppColors.brandBright : AppColors.gold,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              conclusion.metric,
              style: AppText.h2.copyWith(fontSize: 16),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              conclusion.detail,
              style: AppText.body.copyWith(fontSize: 12),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 5),
            Row(
              children: [
                Text('证据 ${conclusion.evidence.length} 条', style: AppText.tiny),
                const Spacer(),
                const Icon(Icons.chevron_right_rounded, size: 16, color: AppColors.textMuted),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _topicDistribution(PolicyOverview data) {
    final fields = data.fieldStats.take(5).toList();
    if (fields.isEmpty) return const SizedBox.shrink();
    final maxCount = fields.first.count;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: _card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('议题分布', style: AppText.label),
            const SizedBox(height: 8),
            for (final field in fields)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(field.name, style: AppText.body.copyWith(fontSize: 12))),
                        Text('${field.count} 条 · ${field.share}%', style: AppText.tiny),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: maxCount == 0 ? 0 : field.count / maxCount,
                        minHeight: 4,
                        backgroundColor: AppColors.surfaceHigh,
                        valueColor: const AlwaysStoppedAnimation(AppColors.brandBright),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _agendaList(PolicyOverview data) {
    if (data.agenda.isEmpty) return const SizedBox.shrink();
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('前瞻日程', style: AppText.label),
          const SizedBox(height: 8),
          for (final entry in data.agenda)
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 46,
                    child: Text(
                      entry.date == null
                          ? '--'
                          : fmtDateShort(entry.date!),
                      style: AppText.tiny.copyWith(color: AppColors.textSecondary),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      entry.name,
                      style: AppText.body.copyWith(fontSize: 12),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 6),
                  TagChip(
                    text: entry.confidence,
                    color: entry.confidence == '已确认' ? AppColors.brandBright : AppColors.gold,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ---------- 通用组件 ----------

  Widget _panelHeader(String title, {String? hint, Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(title, style: AppText.title),
              const Spacer(),
              ? trailing,
            ],
          ),
          if (hint != null) ...[
            const SizedBox(height: 2),
            Text(hint, style: AppText.tiny, maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ],
      ),
    );
  }

  Widget _segment(List<String> labels, int index, ValueChanged<int> onTap) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < labels.length; i++)
            GestureDetector(
              onTap: () => onTap(i),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: i == index ? AppColors.brand.withValues(alpha: .3) : Colors.transparent,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  labels[i],
                  style: TextStyle(
                    fontSize: 10.5,
                    color: i == index ? AppColors.textPrimary : AppColors.textMuted,
                    fontWeight: i == index ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _card({
    required Widget child,
    VoidCallback? onTap,
    EdgeInsetsGeometry padding = const EdgeInsets.all(12),
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        hoverColor: AppColors.surfaceHigh.withValues(alpha: .5),
        child: Ink(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.borderSoft),
          ),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }

  Widget _empty(String title, String hint) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.inbox_rounded, size: 28, color: AppColors.textMuted),
            const SizedBox(height: 8),
            Text(title, style: AppText.body.copyWith(color: AppColors.textPrimary)),
            const SizedBox(height: 4),
            Text(hint, style: AppText.tiny, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

  // ---------- 详情 ----------

  Future<void> _openItem(PolicyItem item) {
    return _showPanel(_PolicyItemSheet(item: item));
  }

  Future<void> _openConclusion(PolicyConclusion conclusion) {
    return _showPanel(_PolicyConclusionSheet(conclusion: conclusion));
  }

  Future<void> _showPanel(Widget child) {
    final wide = MediaQuery.sizeOf(context).width >= 768;
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '关闭',
      barrierColor: Colors.black.withValues(alpha: .55),
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (dialogContext, _, _) {
        if (!wide) {
          return Material(color: AppColors.bg, child: SafeArea(child: child));
        }
        return Align(
          alignment: Alignment.centerRight,
          child: Material(
            color: AppColors.surface,
            child: SizedBox(
              width: 560,
              height: double.infinity,
              child: SafeArea(left: false, child: child),
            ),
          ),
        );
      },
      transitionBuilder: (dialogContext, animation, _, page) {
        final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween(
              begin: Offset(wide ? 1 : 0, wide ? 0 : .05),
              end: Offset.zero,
            ).animate(curved),
            child: page,
          ),
        );
      },
    );
  }
}

class _PolicyItemSheet extends StatefulWidget {
  const _PolicyItemSheet({required this.item});

  final PolicyItem item;

  @override
  State<_PolicyItemSheet> createState() => _PolicyItemSheetState();
}

class _PolicyItemSheetState extends State<_PolicyItemSheet> {
  PolicyDetail? _detail;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await PolicyService.fetchDetail(widget.item.id);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '正文获取失败：${error.toString().replaceFirst('Exception: ', '')}';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final body = _detail?.body ?? '';
    final status = _detail?.bodyStatus ?? '';
    return Column(
      children: [
        _SheetHeader(title: item.kind.isEmpty ? '决策详情' : '${item.kind}详情'),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              Text(item.title, style: AppText.h2),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  TagChip(text: item.source, color: AppColors.brandBright),
                  if (item.section.isNotEmpty)
                    TagChip(text: item.section, color: AppColors.textSecondary),
                  TagChip(text: '强度 ${item.strength}/5', color: AppColors.gold),
                  TagChip(
                    text: item.pubDate == null ? '日期待确认' : item.dateLabel,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _metaRow('发文机关', item.org.isEmpty ? '未标注' : item.org),
              _metaRow('发文字号', item.docNo.isEmpty ? '未标注' : item.docNo),
              _metaRow('领域', item.tags.isEmpty ? '未标注' : item.tags.join('、')),
              _metaRow('关联板块', item.sectors.isEmpty ? '未标注' : item.sectors.join('、')),
              if (item.summary.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text('摘要', style: AppText.label),
                const SizedBox(height: 4),
                Text(item.summary, style: AppText.body),
              ],
              if (item.keyPoints.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text('关键决策句', style: AppText.label),
                const SizedBox(height: 4),
                for (final point in item.keyPoints)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('· ', style: AppText.body),
                        Expanded(child: Text(point, style: AppText.body)),
                      ],
                    ),
                  ),
              ],
              if (item.targets.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text('量化目标', style: AppText.label),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final target in item.targets)
                      TagChip(text: '${target.kind}：${target.text}', color: AppColors.gold),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  const Text('正文', style: AppText.label),
                  const SizedBox(width: 8),
                  if (_loading)
                    const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(strokeWidth: 1.6, color: AppColors.brandBright),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              if (body.isNotEmpty)
                SelectableText(body, style: AppText.body.copyWith(height: 1.7))
              else if (_loading)
                const Text('正在抓取原文正文…', style: AppText.tiny)
              else
                _bodyFallback(status),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: AppText.tiny.copyWith(color: AppColors.up)),
              ],
              if (item.url.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text('原文链接', style: AppText.label),
                const SizedBox(height: 4),
                _ExternalLink(url: item.url, label: '打开原文'),
              ],
              if (item.bodyAllowed && body.isEmpty && !_loading) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _load,
                  icon: const Icon(Icons.download_rounded, size: 16),
                  label: const Text('重新抓取全文'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.textPrimary,
                    side: const BorderSide(color: AppColors.border),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _bodyFallback(String status) {
    final text = switch (status) {
      'restricted' => '该来源为媒体快讯，按合规要求只保留标题、摘要与原文链接，请打开原文查看全文。',
      'failed' => '原文正文抓取失败，可能为 PDF 附件或页面改版，请通过原文链接查看。',
      _ => '该条目暂无公开正文，可点击「重新抓取全文」或通过原文链接查看。',
    };
    return Text(text, style: AppText.body.copyWith(fontSize: 12.5));
  }

  Widget _metaRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 64, child: Text(label, style: AppText.tiny)),
          Expanded(child: Text(value, style: AppText.body.copyWith(fontSize: 12.5))),
        ],
      ),
    );
  }
}

class _PolicyConclusionSheet extends StatelessWidget {
  const _PolicyConclusionSheet({required this.conclusion});

  final PolicyConclusion conclusion;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const _SheetHeader(title: '结论与依据'),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              Text(conclusion.title, style: AppText.h2),
              const SizedBox(height: 8),
              Row(
                children: [
                  TagChip(
                    text: '置信度 ${conclusion.confidence}',
                    color: conclusion.confidence == '高' ? AppColors.brandBright : AppColors.gold,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      conclusion.metric,
                      style: AppText.num,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Text('结论', style: AppText.label),
              const SizedBox(height: 4),
              Text(conclusion.detail, style: AppText.body.copyWith(height: 1.7)),
              const SizedBox(height: 16),
              const Text('生成依据', style: AppText.label),
              const SizedBox(height: 4),
              Text(conclusion.basis, style: AppText.body.copyWith(height: 1.7)),
              const SizedBox(height: 16),
              const Text('证据', style: AppText.label),
              const SizedBox(height: 6),
              if (conclusion.evidence.isEmpty)
                const Text('统计类结论不附带单条证据，已在上方说明统计口径。', style: AppText.tiny)
              else
                for (final evidence in conclusion.evidence)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceHigh.withValues(alpha: .5),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.borderSoft),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(evidence.title, style: AppText.body.copyWith(color: AppColors.textPrimary)),
                          const SizedBox(height: 3),
                          Text(
                            [
                              evidence.source,
                              if (evidence.date.isNotEmpty) evidence.date,
                            ].join(' · '),
                            style: AppText.tiny,
                          ),
                          if (evidence.url.isNotEmpty) ...[
                            const SizedBox(height: 5),
                            _ExternalLink(url: evidence.url, label: '查看证据原文'),
                          ],
                        ],
                      ),
                    ),
                  ),
              const SizedBox(height: 8),
              Text(
                '以上结论由公开数据与规则自动生成，与投资建议无关。',
                style: AppText.tiny,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SheetHeader extends StatelessWidget {
  const _SheetHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
      child: Row(
        children: [
          Expanded(child: Text(title, style: AppText.h2)),
          IconButton(
            tooltip: '关闭',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded, size: 20, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// 可点击外链：显示说明文字与真实地址，点击后在浏览器打开。
class _ExternalLink extends StatelessWidget {
  const _ExternalLink({required this.url, this.label});

  final String url;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final style = AppText.tiny.copyWith(
      color: AppColors.brandBright,
      decoration: TextDecoration.underline,
      decorationColor: AppColors.brandBright.withValues(alpha: .5),
    );
    return InkWell(
      onTap: () => openExternalLink(context, url),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    label ?? url,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.open_in_new_rounded, size: 12, color: AppColors.brandBright),
              ],
            ),
            if (label != null)
              Text(
                url,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.tiny.copyWith(color: AppColors.textMuted),
              ),
          ],
        ),
      ),
    );
  }
}

/// 大局观判断详情：判断结论、六项驱动、风险与证据，全部可追溯。
class _PolicyOutlookSheet extends StatelessWidget {
  const _PolicyOutlookSheet({required this.outlook});

  final PolicyOutlook outlook;

  @override
  Widget build(BuildContext context) {
    final stanceColor = switch (outlook.stance) {
      '偏支持' => AppColors.brandBright,
      '偏约束' => AppColors.gold,
      _ => AppColors.textSecondary,
    };
    return Column(
      children: [
        const _SheetHeader(title: '大局观判断'),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              Row(
                children: [
                  TagChip(text: outlook.stance, color: stanceColor),
                  const SizedBox(width: 8),
                  TagChip(
                    text: '置信度 ${outlook.confidence}',
                    color: outlook.confidence == '高' ? AppColors.brandBright : AppColors.gold,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(outlook.headline, style: AppText.h2),
              const SizedBox(height: 10),
              Text(outlook.summary, style: AppText.body.copyWith(height: 1.75)),
              const SizedBox(height: 16),
              const Text('判断驱动', style: AppText.label),
              const SizedBox(height: 6),
              for (final driver in outlook.drivers)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceHigh.withValues(alpha: .5),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.borderSoft),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 62,
                          child: Text(driver.label, style: AppText.tiny.copyWith(color: AppColors.textSecondary)),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(driver.value, style: AppText.body.copyWith(color: AppColors.textPrimary, fontSize: 13)),
                              if (driver.note.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(driver.note, style: AppText.tiny),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 6),
              const Text('风险与限制', style: AppText.label),
              const SizedBox(height: 6),
              for (final risk in outlook.risks)
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('· ', style: AppText.body),
                      Expanded(child: Text(risk, style: AppText.body.copyWith(fontSize: 12.5))),
                    ],
                  ),
                ),
              const SizedBox(height: 14),
              const Text('统计口径', style: AppText.label),
              const SizedBox(height: 4),
              Text(outlook.basis, style: AppText.body.copyWith(fontSize: 12.5)),
              const SizedBox(height: 14),
              const Text('证据', style: AppText.label),
              const SizedBox(height: 6),
              if (outlook.evidence.isEmpty)
                const Text('当前样本未附带单条证据，已在上方说明统计口径。', style: AppText.tiny)
              else
                for (final evidence in outlook.evidence)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceHigh.withValues(alpha: .5),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.borderSoft),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(evidence.title, style: AppText.body.copyWith(color: AppColors.textPrimary)),
                          const SizedBox(height: 3),
                          Text(
                            [evidence.source, if (evidence.date.isNotEmpty) evidence.date].join(' · '),
                            style: AppText.tiny,
                          ),
                          if (evidence.url.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            _ExternalLink(url: evidence.url, label: '查看原文'),
                          ],
                        ],
                      ),
                    ),
                  ),
              const SizedBox(height: 6),
              const Text('判断由公开数据与规则生成，不构成投资建议。', style: AppText.tiny),
            ],
          ),
        ),
      ],
    );
  }
}
