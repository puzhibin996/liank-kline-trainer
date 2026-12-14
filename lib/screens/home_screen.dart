import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/format.dart';
import '../core/ui.dart';
import '../data/mock_market.dart';
import '../data/strategies.dart';
import '../engine/training_log.dart';
import '../models/models.dart';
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

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 960;
        final pad = wide ? 30.0 : 20.0;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(pad, 10, pad, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 1120 : 760),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _topBar(),
                  const SizedBox(height: 26),
                  _greeting(),
                  const SizedBox(height: 20),
                  _heroCard(context),
                  const SizedBox(height: 28),
                  ...wide ? _wideSections(context) : _narrowSections(context),
                ],
              ),
            ),
          ),
        );
      }),
    );
  }

  List<Widget> _narrowSections(BuildContext context) => [
        _strategySection(context),
        const SizedBox(height: 30),
        _symbolSection(context),
        const SizedBox(height: 30),
        _recentSection(context),
      ];

  List<Widget> _wideSections(BuildContext context) => [
        _strategySection(context),
        const SizedBox(height: 28),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 5, child: _symbolSection(context)),
            const SizedBox(width: 28),
            Expanded(flex: 4, child: _recentSection(context)),
          ],
        ),
      ];

  Widget _strategySection(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: '策略专项',
            subtitle: '带着方法去练',
            actionText: '全部',
            onAction: () => _toast(context, '在「策略」页可查看全部策略'),
          ),
          const SizedBox(height: 14),
          _strategyRow(context),
        ],
      );

  Widget _symbolSection(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: '指定练习', subtitle: '挑一只熟悉的票'),
          const SizedBox(height: 14),
          _symbolRow(context),
        ],
      );

  Widget _recentSection(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: '最近复盘',
            subtitle: TrainingLog.count == 0 ? '完成第一局后生成' : '共 ${TrainingLog.count} 局',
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
          child: const Icon(Icons.candlestick_chart_rounded, size: 18, color: Colors.white),
        ),
        const SizedBox(width: 10),
        const Text('练K',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: .5)),
        const SizedBox(width: 6),
        const Text('K线训练营',
            style: TextStyle(fontSize: 10, color: AppColors.textMuted, letterSpacing: 1.8)),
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
              const Icon(Icons.local_fire_department_rounded, size: 15, color: AppColors.gold),
              const SizedBox(width: 4),
              Text('今日 ${TrainingLog.todayCount} 局',
                  style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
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
        const Text('随机一段历史行情，逐步回放，自己决定何时出手。',
            style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.6)),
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
          color: selected ? AppColors.brand.withValues(alpha: .18) : AppColors.surfaceGlass,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
              color: selected
                  ? AppColors.brand.withValues(alpha: .6)
                  : AppColors.borderSoft),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 11,
                color: selected ? AppColors.brandBright : AppColors.textSecondary,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400)),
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
                    text: _mode == TrainingMode.daily ? '日线 · 全年视图' : '分时 · 5分钟',
                    color: _mode == TrainingMode.daily ? AppColors.textSecondary : AppColors.gold,
                  ),
                  const Spacer(),
                  Text('第 ${TrainingLog.count + 1} 局',
                      style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
                ],
              ),
              const SizedBox(height: 18),
              const Text('随机 K 线训练', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Text(
                _mode == TrainingMode.daily
                    ? '2019–2026 真实日线，默认年度视图，可缩放查看多年。'
                    : '2023–2026 真实 5 分钟线，双指缩放：缩小进日线，放大回分时。',
                style: const TextStyle(
                    fontSize: 12.5, color: AppColors.textSecondary, height: 1.5),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  _modeChip('日线', TrainingMode.daily),
                  const SizedBox(width: 8),
                  _modeChip('分时', TrainingMode.intraday),
                  const Spacer(),
                  Text(_mode == TrainingMode.daily ? '可缩放 · 全年' : '5 分钟/根',
                      style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  _heroStat('累计训练', '${TrainingLog.count}', '局'),
                  _statDivider(),
                  _heroStat('平均评分',
                      TrainingLog.avgScore == 0 ? '--' : '${TrainingLog.avgScore}', '分'),
                  _statDivider(),
                  _heroStat('今日状态',
                      TrainingLog.todayScore == 0 ? '--' : '${TrainingLog.todayScore}', '分'),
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
          Text(label, style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
          const SizedBox(height: 5),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(value,
                  style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      height: 1.1,
                      fontFeatures: [FontFeature.tabularFigures()])),
              const SizedBox(width: 3),
              Text(unit, style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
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

  Widget _strategyRow(BuildContext context) {
    final list = kStrategies.where((s) => s.id != 'random').toList();
    return SizedBox(
      height: 148,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: list.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, i) {
          final s = list[i];
          final accent = Color(s.accent);
          final count = TrainingLog.countByStrategy(s.name);
          return SizedBox(
            width: 208,
            child: Pressable(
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
                          child: Icon(HomeScreen.iconFor(s.id), size: 18, color: accent),
                        ),
                        const Spacer(),
                        TagChip(text: s.levelText, color: accent),
                      ],
                    ),
                    const Spacer(),
                    Text(s.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text(s.tagline,
                        style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(Icons.history_rounded, size: 12, color: AppColors.textMuted),
                        const SizedBox(width: 3),
                        Text('$count 次练习',
                            style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
                        const Spacer(),
                        Icon(Icons.arrow_forward_rounded, size: 14, color: accent),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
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
        itemBuilder: (context, i) {
          final ins = list[i];
          final spark = MockMarket.sparkline(ins.code);
          final up = spark.last >= spark.first;
          final q = MockMarket.quote(ins.code);
          return SizedBox(
            width: 132,
            child: Pressable(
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
                          child: Text(ins.name,
                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis),
                        ),
                        Text(ins.code,
                            style: const TextStyle(
                                fontSize: 9.5,
                                color: AppColors.textMuted,
                                fontFeatures: [FontFeature.tabularFigures()])),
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
                                fontFeatures: const [FontFeature.tabularFigures()]),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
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
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => ReviewScreen(
                result: r,
                code: r.symbol,
                strategyId: r.strategyId,
                historical: true,
              ),
            )),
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
                          ? [AppColors.brand.withValues(alpha: .35), AppColors.brand.withValues(alpha: .12)]
                          : [AppColors.surfaceHigh, AppColors.surface],
                    ),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: r.score >= 70
                          ? AppColors.brand.withValues(alpha: .45)
                          : AppColors.borderSoft,
                    ),
                  ),
                  child: Text('${r.score}',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 3),
                      Text(
                        '${r.strategyName} · ${fmtDateShort(r.endTime)} · ${r.tradeCount} 笔交易',
                        style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(fmtPct(r.totalReturn),
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: color,
                            fontFeatures: const [FontFeature.tabularFigures()])),
                    const SizedBox(height: 3),
                    Text('超额 ${fmtPct(r.excess, digits: 1)}',
                        style: const TextStyle(
                            fontSize: 10,
                            color: AppColors.textMuted,
                            fontFeatures: [FontFeature.tabularFigures()])),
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
        Rect.fromLTRB(x - slot * .16, open < close ? open : close, x + slot * .16,
            (open < close ? close : open) + 1),
        body,
      );
    }
    final glow = Paint()
      ..shader = RadialGradient(
        colors: [AppColors.brand.withValues(alpha: .14), Colors.transparent],
      ).createShader(Rect.fromCircle(center: Offset(size.width * .86, 30), radius: 120));
    canvas.drawRect(Offset.zero & size, glow);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
