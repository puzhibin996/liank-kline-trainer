import 'package:flutter/material.dart';

import 'dart:async';

import '../core/app_theme.dart';
import '../core/format.dart';
import '../core/responsive.dart';
import '../core/ui.dart';
import '../data/mock_market.dart';
import '../data/strategies.dart';
import '../engine/training_log.dart';
import '../models/models.dart';
import '../services/after_close_training.dart';
import '../services/live_market_service.dart';
import '../widgets/mini_charts.dart';
import 'history_screen.dart';
import 'review_screen.dart';
import 'trainer_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  static IconData iconFor(String id) => switch (id) {
    'breakout' => Icons.signal_cellular_alt_rounded,
    'pullback' => Icons.trending_up_rounded,
    'reversal' => Icons.u_turn_left_rounded,
    'short' => Icons.trending_down_rounded,
    _ => Icons.casino_outlined,
  };

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  TrainingMode _mode = TrainingMode.daily;
  Timer? _windowTimer;

  @override
  void initState() {
    super.initState();
    // 尾盘窗口只有 5 分钟，定时刷新卡片状态与剩余时间。
    _windowTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _windowTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gutter = context.pageGutter;
    return SafeArea(
      bottom: false,
      child: ContentWidth(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(gutter, 10, gutter, 32),
          child: context.isCompact
              ? _mobileColumn(context)
              : _wideColumn(context),
        ),
      ),
    );
  }

  Widget _mobileColumn(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _topBar(),
        const SizedBox(height: 26),
        _greeting(),
        const SizedBox(height: 20),
        _heroCard(context),
        const SizedBox(height: 16),
        _afterCloseCard(context),
        const SizedBox(height: 30),
        SectionHeader(
          title: '策略专项',
          subtitle: '带着方法去练',
          actionText: '全部',
          onAction: () => _toast(context, '在「策略」页可查看全部策略'),
        ),
        const SizedBox(height: 14),
        _strategyRow(context),
        const SizedBox(height: 30),
        SectionHeader(title: '指定练习', subtitle: '挑一只熟悉的票'),
        const SizedBox(height: 14),
        _symbolRow(context),
        const SizedBox(height: 30),
        SectionHeader(
          title: '最近复盘',
          subtitle: TrainingLog.count == 0
              ? '完成第一局后生成'
              : '共 ${TrainingLog.count} 局',
          actionText: TrainingLog.count == 0 ? null : '全部',
          onAction: TrainingLog.count == 0
              ? null
              : () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const HistoryScreen()),
                  ),
        ),
        const SizedBox(height: 14),
        _recentList(context),
      ],
    );
  }

  /// 宽屏：左侧训练入口与指定练习，右侧策略与复盘，避免单列过长的手机式排列。
  Widget _wideColumn(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _topBar(),
        const SizedBox(height: 28),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 7,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _greeting(),
                  const SizedBox(height: 22),
                  _heroCard(context),
                  const SizedBox(height: 16),
                  _afterCloseCard(context),
                  const SizedBox(height: 28),
                  SectionHeader(title: '指定练习', subtitle: '挑一只熟悉的票'),
                  const SizedBox(height: 14),
                  _symbolGrid(context),
                ],
              ),
            ),
            const SizedBox(width: 26),
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionHeader(
                    title: '策略专项',
                    subtitle: '带着方法去练',
                    actionText: '全部',
                    onAction: () => _toast(context, '在「策略」页可查看全部策略'),
                  ),
                  const SizedBox(height: 14),
                  _strategyGrid(context),
                  const SizedBox(height: 26),
                  SectionHeader(
                    title: '最近复盘',
                    subtitle: TrainingLog.count == 0
                        ? '完成第一局后生成'
                        : '共 ${TrainingLog.count} 局',
                    actionText: TrainingLog.count == 0 ? null : '全部',
                    onAction: TrainingLog.count == 0
                        ? null
                        : () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const HistoryScreen(),
                              ),
                            ),
                  ),
                  const SizedBox(height: 14),
                  _recentList(context),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _toast(BuildContext context, String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Widget _topBar() {
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            gradient: AppColors.brandGradient,
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(
            Icons.candlestick_chart_rounded,
            size: 18,
            color: Colors.white,
          ),
        ),
        const SizedBox(width: 10),
        const Text(
          '练K',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: .5,
          ),
        ),
        const SizedBox(width: 6),
        const Text(
          'K线训练营',
          style: TextStyle(
            fontSize: 10,
            color: AppColors.textMuted,
            letterSpacing: 1.8,
          ),
        ),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: AppColors.borderSoft),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.local_fire_department_rounded,
                size: 15,
                color: AppColors.gold,
              ),
              const SizedBox(width: 4),
              Text(
                '今日 ${TrainingLog.todayCount} 局',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _greeting() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_timeGreeting(), style: AppText.label),
        const SizedBox(height: 8),
        const Text('把判断，练成肌肉记忆。', style: AppText.display),
        const SizedBox(height: 8),
        const Text(
          '随机一段历史行情，逐步回放，自己决定何时出手。',
          style: TextStyle(
            fontSize: 12.5,
            color: AppColors.textSecondary,
            height: 1.6,
          ),
        ),
      ],
    );
  }

  String _timeGreeting() {
    final h = DateTime.now().hour;
    if (h < 6) return '夜深了，交易员';
    if (h < 12) return '早上好，交易员';
    if (h < 18) return '下午好，交易员';
    return '晚上好，交易员';
  }

  Widget _modeChip(String label, TrainingMode mode) {
    final selected = _mode == mode;
    return Pressable(
      onTap: () => setState(() => _mode = mode),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.brand.withValues(alpha: .18)
              : AppColors.surfaceGlass,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected
                ? AppColors.brand.withValues(alpha: .6)
                : AppColors.borderSoft,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: selected ? AppColors.brandBright : AppColors.textSecondary,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }

  Widget _heroCard(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: Container(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF182642), Color(0xFF111722)],
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.brand.withValues(alpha: .22)),
            ),
          ),
        ),
        Positioned.fill(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: IgnorePointer(
              child: CustomPaint(painter: _HeroBackgroundPainter()),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const TagChip(text: '多年真实历史', color: AppColors.brandBright),
                  const SizedBox(width: 6),
                  TagChip(
                    text: _mode == TrainingMode.daily
                        ? '日线 · 全年视图'
                        : '分时 · 5分钟',
                    color: _mode == TrainingMode.daily
                        ? AppColors.textSecondary
                        : AppColors.gold,
                  ),
                  const Spacer(),
                  Text(
                    '第 ${TrainingLog.count + 1} 局',
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const Text(
                '随机 K 线训练',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                _mode == TrainingMode.daily
                    ? '2019–2026 真实日线，默认年度视图，可缩放查看多年。'
                    : '2023–2026 真实 5 分钟线，双指缩放：缩小进日线，放大回分时。',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  _modeChip('日线', TrainingMode.daily),
                  const SizedBox(width: 8),
                  _modeChip('分时', TrainingMode.intraday),
                  const Spacer(),
                  Text(
                    _mode == TrainingMode.daily ? '可缩放 · 全年' : '5 分钟/根',
                    style: const TextStyle(
                      fontSize: 10,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  _heroStat('累计训练', '${TrainingLog.count}', '局'),
                  _statDivider(),
                  _heroStat(
                    '平均评分',
                    TrainingLog.avgScore == 0
                        ? '--'
                        : '${TrainingLog.avgScore}',
                    '分',
                  ),
                  _statDivider(),
                  _heroStat(
                    '今日状态',
                    TrainingLog.todayScore == 0
                        ? '--'
                        : '${TrainingLog.todayScore}',
                    '分',
                  ),
                ],
              ),
              const SizedBox(height: 22),
              PrimaryButton(
                label: _mode == TrainingMode.daily ? '开始日线训练' : '开始分时训练',
                onTap: () => startTraining(context, mode: _mode),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _heroStat(String label, String value, String unit) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
          ),
          const SizedBox(height: 5),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  height: 1.1,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 3),
              Text(
                unit,
                style: const TextStyle(
                  fontSize: 10,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statDivider() => Container(
    width: .6,
    height: 30,
    margin: const EdgeInsets.only(right: 14),
    color: Colors.white.withValues(alpha: .08),
  );

  /// 盘后当日盘面：交易日 15:05–23:55 可进入，训练内固定当日 5 分钟。
  Widget _afterCloseCard(BuildContext context) {
    final status = AfterCloseWindow.status();
    final accent = status.open ? AppColors.gold : AppColors.textMuted;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            (status.open ? AppColors.gold : AppColors.brand).withValues(
              alpha: .14,
            ),
            AppColors.surface,
          ],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: accent.withValues(alpha: .26)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.campaign_rounded, size: 19, color: accent),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '盘后当日盘面',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text('收盘后至 23:55 · 当日分时 · 消息实时弹出', style: AppText.tiny),
                  ],
                ),
              ),
              TagChip(text: status.label, color: accent),
            ],
          ),
          const SizedBox(height: 14),
          const Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              TagChip(text: '交易日 15:05–23:55', color: AppColors.textSecondary),
              TagChip(text: '当日 5 分钟', color: AppColors.textSecondary),
              TagChip(text: '利空/利好弹窗', color: AppColors.textSecondary),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: PrimaryButton(
                  label: status.open ? '开始盘后训练' : '未到开放时间',
                  icon: Icons.campaign_rounded,
                  enabled: status.open,
                  onTap: status.open ? () => _startAfterClose(context) : null,
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => _showAfterCloseRules(context),
                child: const Text(
                  '规则',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            status.open
                ? '${status.hint} · 消息出现时由你决定是否交易'
                : '${status.hint} · 仅交易日收盘后可训练',
            style: AppText.tiny,
          ),
        ],
      ),
    );
  }

  Future<void> _startAfterClose(BuildContext context) async {
    if (!AfterCloseWindow.isOpen()) {
      _showAfterCloseRules(context);
      return;
    }
    final code = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const _AfterClosePicker(),
    );
    if (!context.mounted || code == null) return;
    await startTraining(
      context,
      code: code.isEmpty ? null : code,
      mode: TrainingMode.intraday,
      afterClose: true,
    );
  }

  void _showAfterCloseRules(BuildContext context) {
    final status = AfterCloseWindow.status();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceHigh,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          '盘后当日训练规则',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '当前状态：${status.label} · ${status.hint}',
              style: const TextStyle(fontSize: 11.5, color: AppColors.gold),
            ),
            const SizedBox(height: 10),
            const Text(
              AfterCloseWindow.ruleText,
              style: TextStyle(
                fontSize: 11.5,
                color: AppColors.textSecondary,
                height: 1.7,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  Widget _strategyRow(BuildContext context) {
    final list = kStrategies.where((s) => s.id != 'random').toList();
    return SizedBox(
      height: 148,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: list.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, i) =>
            SizedBox(width: 208, child: _strategyCard(context, list[i])),
      ),
    );
  }

  /// 宽屏策略网格：固定行高，卡片不会被拉成细长条。
  Widget _strategyGrid(BuildContext context) {
    final list = kStrategies.where((s) => s.id != 'random').toList();
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisExtent: 148,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
      ),
      itemCount: list.length,
      itemBuilder: (context, i) => _strategyCard(context, list[i]),
    );
  }

  Widget _strategyCard(BuildContext context, Strategy s) {
    final accent = Color(s.accent);
    final count = TrainingLog.countByStrategy(s.name);
    return Pressable(
      onTap: () => startTraining(context, strategyId: s.id, mode: _mode),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [accent.withValues(alpha: .16), AppColors.surface],
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: accent.withValues(alpha: .2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: .16),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    HomeScreen.iconFor(s.id),
                    size: 18,
                    color: accent,
                  ),
                ),
                const Spacer(),
                TagChip(text: s.levelText, color: accent),
              ],
            ),
            const Spacer(),
            Text(
              s.name,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              s.tagline,
              style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.history_rounded,
                  size: 12,
                  color: AppColors.textMuted,
                ),
                const SizedBox(width: 3),
                Text(
                  '$count 次练习',
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: AppColors.textMuted,
                  ),
                ),
                const Spacer(),
                Icon(Icons.arrow_forward_rounded, size: 14, color: accent),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _symbolRow(BuildContext context) {
    final list = MockMarket.instruments.take(8).toList();
    return SizedBox(
      height: 114,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: list.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, i) =>
            SizedBox(width: 132, child: _symbolCard(context, list[i])),
      ),
    );
  }

  /// 宽屏指定练习网格：三列、固定行高，充分利用横向空间。
  Widget _symbolGrid(BuildContext context) {
    final list = MockMarket.instruments.take(8).toList();
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: context.isDesktop ? 3 : 2,
        mainAxisExtent: 114,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
      ),
      itemCount: list.length,
      itemBuilder: (context, i) => _symbolCard(context, list[i]),
    );
  }

  Widget _symbolCard(BuildContext context, Instrument ins) {
    final spark = MockMarket.sparkline(ins.code);
    final up = spark.last >= spark.first;
    final q = MockMarket.quote(ins.code);
    return Pressable(
      onTap: () => startTraining(context, code: ins.code, mode: _mode),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: AppColors.card(radius: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    ins.name,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  ins.code,
                  style: const TextStyle(
                    fontSize: 9.5,
                    color: AppColors.textMuted,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(ins.sector, style: AppText.tiny),
            const Spacer(),
            Row(
              children: [
                Sparkline(
                  values: spark,
                  color: up ? AppColors.up : AppColors.down,
                  width: 54,
                  height: 24,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    fmtPct(q.changePct, digits: 1),
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: up ? AppColors.up : AppColors.down,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _recentList(BuildContext context) {
    if (TrainingLog.sessions.isEmpty) {
      return const EmptyHint(text: '完成第一局训练后，这里会保留你的复盘记录与能力变化。');
    }
    return Column(
      children: TrainingLog.recent.map((r) {
        final color = r.totalReturn >= 0 ? AppColors.up : AppColors.down;
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Pressable(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => ReviewScreen(
                  result: r,
                  code: r.symbol,
                  strategyId: r.strategyId,
                  historical: true,
                ),
              ),
            ),
            child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: AppColors.card(radius: 18),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: r.score >= 70
                          ? [
                              AppColors.brand.withValues(alpha: .35),
                              AppColors.brand.withValues(alpha: .12),
                            ]
                          : [AppColors.surfaceHigh, AppColors.surface],
                    ),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: r.score >= 70
                          ? AppColors.brand.withValues(alpha: .45)
                          : AppColors.borderSoft,
                    ),
                  ),
                  child: Text(
                    '${r.score}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.name,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${r.strategyName} · ${fmtDateShort(r.endTime)} · ${r.tradeCount} 笔交易',
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      fmtPct(r.totalReturn),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: color,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '超额 ${fmtPct(r.excess, digits: 1)}',
                      style: const TextStyle(
                        fontSize: 10,
                        color: AppColors.textMuted,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          ),
        );
      }).toList(),
    );
  }
}

/// 英雄卡背景的抽象 K 线装饰
class _HeroBackgroundPainter extends CustomPainter {
  static const _bars = <(double, double, double, double)>[
    (0, 38, 20, 30),
    (1, 44, 24, 40),
    (2, 40, 30, 18),
    (3, 56, 34, 50),
    (4, 62, 40, 30),
    (5, 66, 42, 62),
    (6, 82, 48, 70),
    (7, 92, 56, 86),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final slot = size.width / 10;
    final baseY = size.height * .74;
    final paint = Paint()
      ..color = AppColors.brand.withValues(alpha: .09)
      ..strokeWidth = 1.2;
    final body = Paint()..color = AppColors.brand.withValues(alpha: .08);
    for (final b in _bars) {
      final x = size.width * .42 + b.$1 * slot * .7;
      final open = baseY - b.$2 * 1.4;
      final close = baseY - b.$3 * 1.4;
      final high = open - b.$4;
      final low = close + 10;
      canvas.drawLine(Offset(x, high), Offset(x, low), paint);
      canvas.drawRect(
        Rect.fromLTRB(
          x - slot * .16,
          open < close ? open : close,
          x + slot * .16,
          (open < close ? close : open) + 1,
        ),
        body,
      );
    }
    final glow = Paint()
      ..shader =
          RadialGradient(
            colors: [
              AppColors.brand.withValues(alpha: .14),
              Colors.transparent,
            ],
          ).createShader(
            Rect.fromCircle(center: Offset(size.width * .86, 30), radius: 120),
          );
    canvas.drawRect(Offset.zero & size, glow);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 盘后训练标的：先选行业板块，再选板块内个股。
class _AfterClosePicker extends StatefulWidget {
  const _AfterClosePicker();

  @override
  State<_AfterClosePicker> createState() => _AfterClosePickerState();
}

class _AfterClosePickerState extends State<_AfterClosePicker> {
  final TextEditingController _search = TextEditingController();
  List<MarketSector> _sectors = const [];
  List<MarketStock> _stocks = const [];
  MarketSector? _sector;
  bool _loadingSectors = true;
  bool _loadingStocks = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSectors();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadSectors() async {
    setState(() {
      _loadingSectors = true;
      _error = null;
    });
    try {
      final overview = await LiveMarketService.fetchMarketOverview();
      if (!mounted) return;
      final sectors = [...overview.sectors]
        ..sort((a, b) => b.changePercent.compareTo(a.changePercent));
      setState(() {
        _sectors = sectors;
        _loadingSectors = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingSectors = false;
        _error = '板块行情加载失败，请检查网络后重试';
      });
    }
  }

  Future<void> _openSector(MarketSector sector) async {
    setState(() {
      _sector = sector;
      _stocks = const [];
      _loadingStocks = true;
      _error = null;
      _search.clear();
    });
    try {
      final result = await LiveMarketService.fetchSectorStocks(sector.code);
      if (!mounted || _sector?.code != sector.code) return;
      final stocks =
          result.stocks
              .where(
                (stock) =>
                    !stock.inactive && stock.price > 0 && stock.amount > 0,
              )
              .toList()
            ..sort((a, b) => b.changePercent.compareTo(a.changePercent));
      setState(() {
        _stocks = stocks;
        _loadingStocks = false;
      });
    } catch (_) {
      if (!mounted || _sector?.code != sector.code) return;
      setState(() {
        _loadingStocks = false;
        _error = '板块成分股加载失败，请重试';
      });
    }
  }

  void _backToSectors() {
    setState(() {
      _sector = null;
      _stocks = const [];
      _error = null;
      _loadingStocks = false;
      _search.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final sector = _sector;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .78,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _header(sector),
            if (sector == null) _sectorList() else _stockList(sector),
          ],
        ),
      ),
    );
  }

  Widget _header(MarketSector? sector) {
    final subtitle = sector == null
        ? '先选行业板块，再选板块内个股'
        : '板块内 ${_stocks.length} 只可训练 · ${sector.count} 只成分股';
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
      child: Row(
        children: [
          if (sector == null)
            const SizedBox(width: 40)
          else
            IconButton(
              tooltip: '返回板块',
              onPressed: _backToSectors,
              icon: const Icon(Icons.arrow_back_rounded, size: 19),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(sector?.name ?? '选择今日训练标的', style: AppText.h2),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.tiny,
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
        ],
      ),
    );
  }

  Widget _sectorList() {
    return Flexible(
      child: _loadingSectors
          ? const _PickerLoading(label: '正在加载行业板块…')
          : _error != null
          ? _PickerError(message: _error!, onRetry: _loadSectors)
          : ListView(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.casino_rounded,
                    color: AppColors.gold,
                  ),
                  title: const Text(
                    '随机热门股',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: const Text('从今日成交额靠前的股票中随机抽取', style: AppText.tiny),
                  onTap: () => Navigator.of(context).pop(''),
                ),
                const Divider(height: 1, color: AppColors.borderSoft),
                const Padding(
                  padding: EdgeInsets.fromLTRB(8, 12, 8, 6),
                  child: Text('行业板块', style: AppText.tiny),
                ),
                ..._sectors.map(_sectorTile),
              ],
            ),
    );
  }

  Widget _sectorTile(MarketSector sector) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      leading: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Icon(
          Icons.category_outlined,
          size: 17,
          color: AppColors.textMuted,
        ),
      ),
      title: Text(sector.name, style: const TextStyle(fontSize: 13.5)),
      subtitle: Text(
        '${sector.count} 只 · 领涨 ${sector.leaderName.isEmpty ? '--' : sector.leaderName}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppText.tiny,
      ),
      trailing: Text(
        fmtPct(sector.changePercent),
        style: TextStyle(
          fontSize: 12,
          color: AppColors.byChange(sector.changePercent),
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      onTap: () => _openSector(sector),
    );
  }

  Widget _stockList(MarketSector sector) {
    if (_loadingStocks) {
      return const Flexible(child: _PickerLoading(label: '正在加载板块成分股…'));
    }
    if (_error != null) {
      return Flexible(
        child: _PickerError(
          message: _error!,
          onRetry: () => _openSector(sector),
        ),
      );
    }
    final keyword = _search.text.trim().toLowerCase();
    final visible = keyword.isEmpty
        ? _stocks
        : _stocks
              .where(
                (stock) =>
                    stock.name.toLowerCase().contains(keyword) ||
                    stock.code.contains(keyword) ||
                    stock.symbol.toLowerCase().contains(keyword),
              )
              .toList();
    return Flexible(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(fontSize: 12.5),
              decoration: InputDecoration(
                hintText: '搜索板块内个股名称 / 代码',
                hintStyle: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textMuted,
                ),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: AppColors.textMuted,
                ),
                isDense: true,
                filled: true,
                fillColor: AppColors.surfaceHigh,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.borderSoft),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.borderSoft),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                    color: AppColors.brand.withValues(alpha: .55),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: visible.isEmpty
                ? const Center(child: Text('没有匹配的个股', style: AppText.label))
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) =>
                        const Divider(height: 1, color: AppColors.borderSoft),
                    itemBuilder: (context, index) {
                      final stock = visible[index];
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                        ),
                        title: Text(
                          stock.name,
                          style: const TextStyle(fontSize: 13.5),
                        ),
                        subtitle: Text(
                          '${stock.code} · 现价 ${stock.price.toStringAsFixed(2)} · 额 ${fmtCompact(stock.amount)}',
                          style: AppText.tiny,
                        ),
                        trailing: Text(
                          fmtPct(stock.changePercent),
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.byChange(stock.changePercent),
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        onTap: () => Navigator.of(context).pop(stock.code),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _PickerLoading extends StatelessWidget {
  const _PickerLoading({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.brand,
              ),
            ),
            const SizedBox(height: 12),
            Text(label, style: AppText.label),
          ],
        ),
      ),
    );
  }
}

class _PickerError extends StatelessWidget {
  const _PickerError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 30,
              color: AppColors.textMuted,
            ),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textSecondary,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: const Text('重试')),
          ],
        ),
      ),
    );
  }
}
