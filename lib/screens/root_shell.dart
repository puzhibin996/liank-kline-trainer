import 'package:flutter/material.dart';

import '../core/app_info.dart';
import '../core/app_theme.dart';
import '../engine/training_log.dart';
import 'forum_screen.dart';
import 'home_screen.dart';
import 'market_screen.dart';
import 'profile_screen.dart';
import 'strategy_screen.dart';
import 'today_screen.dart';

class RootShell extends StatefulWidget {
  const RootShell({super.key});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  int _index = 0;
  final Set<int> _loaded = {0};

  static const _pages = [
    HomeScreen(),
    TodayScreen(),
    ForumScreen(),
    MarketScreen(),
    StrategyScreen(),
    ProfileScreen(),
  ];

  static const _items = [
    (Icons.candlestick_chart_outlined, Icons.candlestick_chart, '训练'),
    (Icons.calendar_today_outlined, Icons.calendar_today_rounded, '今日'),
    (Icons.forum_outlined, Icons.forum_rounded, '热点'),
    (Icons.insights_outlined, Icons.insights, '行情'),
    (Icons.dashboard_customize_outlined, Icons.dashboard_customize, '策略'),
    (Icons.person_outline_rounded, Icons.person_rounded, '我的'),
  ];

  void _select(int i) {
    setState(() {
      _index = i;
      _loaded.add(i);
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final desktop = constraints.maxWidth >= 900;
        final pages = ValueListenableBuilder<int>(
          valueListenable: TrainingLog.revision,
          builder: (context, _, _) => IndexedStack(
            index: _index,
            // 页面首次点击时再创建，避免未打开页面的网络请求与定时器常驻
            children: List.generate(
              _pages.length,
              (i) => _loaded.contains(i) ? _pages[i] : const SizedBox.shrink(),
            ),
          ),
        );
        if (desktop) {
          return Scaffold(
            body: Row(
              children: [
                _sideRail(),
                const VerticalDivider(width: 1, color: AppColors.borderSoft),
                Expanded(child: pages),
              ],
            ),
          );
        }
        return Scaffold(body: pages, bottomNavigationBar: _bottomBar());
      },
    );
  }

  Widget _bottomBar() {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.bgSoft,
        border: Border(top: BorderSide(color: AppColors.borderSoft)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Row(
            children: List.generate(_items.length, (i) {
              final selected = i == _index;
              final item = _items[i];
              return Expanded(
                child: InkResponse(
                  onTap: () => _select(i),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AnimatedScale(
                        scale: selected ? 1 : .92,
                        duration: const Duration(milliseconds: 160),
                        child: Icon(
                          selected ? item.$2 : item.$1,
                          size: 23,
                          color: selected
                              ? AppColors.brandBright
                              : AppColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.$3,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: selected
                              ? AppColors.textPrimary
                              : AppColors.textMuted,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }

  /// 桌面端左侧导航：信息密度更高，避免底部导航在宽窗口被拉散
  Widget _sideRail() {
    return Container(
      width: 212,
      color: AppColors.bgSoft,
      child: SafeArea(
        right: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 16, 22),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      gradient: AppColors.brandGradient,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(
                      Icons.candlestick_chart_rounded,
                      size: 19,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '练K',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'K线训练营',
                        style: TextStyle(
                          fontSize: 9.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            ...List.generate(_items.length, (i) {
              final selected = i == _index;
              final item = _items[i];
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 3,
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _select(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    height: 46,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.brand.withValues(alpha: .16)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selected
                            ? AppColors.brand.withValues(alpha: .34)
                            : Colors.transparent,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          selected ? item.$2 : item.$1,
                          size: 20,
                          color: selected
                              ? AppColors.brandBright
                              : AppColors.textMuted,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          item.$3,
                          style: TextStyle(
                            fontSize: 13,
                            color: selected
                                ? AppColors.textPrimary
                                : AppColors.textSecondary,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
              child: Row(
                children: [
                  const Icon(Icons.circle, size: 6, color: AppColors.up),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '今日 ${TrainingLog.todayCount} 局',
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                  const Text(
                    'v$appVersion',
                    style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
