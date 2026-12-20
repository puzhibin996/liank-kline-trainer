import 'package:flutter/material.dart';

import '../core/app_info.dart';
import '../core/app_theme.dart';
import '../core/responsive.dart';
import '../engine/training_log.dart';
import 'forum_screen.dart';
import 'home_screen.dart';
import 'market_screen.dart';
import 'policy_screen.dart';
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
    PolicyScreen(),
    StrategyScreen(),
    ProfileScreen(),
  ];

  static const _items = [
    (Icons.candlestick_chart_outlined, Icons.candlestick_chart, '训练'),
    (Icons.calendar_today_outlined, Icons.calendar_today_rounded, '今日'),
    (Icons.forum_outlined, Icons.forum_rounded, '热点'),
    (Icons.insights_outlined, Icons.insights, '行情'),
    (Icons.account_balance_outlined, Icons.account_balance_rounded, '政策'),
    (Icons.dashboard_customize_outlined, Icons.dashboard_customize, '策略'),
    (Icons.person_outline_rounded, Icons.person_rounded, '我的'),
  ];

  void _select(int index) {
    setState(() {
      _index = index;
      _loaded.add(index);
    });
  }

  Widget _pagesStack() {
    return ValueListenableBuilder<int>(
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
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final pages = _pagesStack();
        if (width >= Breakpoints.tablet) {
          // 平板 / PC / Web：左侧导航 + 独立内容区，不再使用底部导航
          return Scaffold(
            body: Row(
              children: [
                _SideNavigation(
                  items: _items,
                  index: _index,
                  extended: width >= Breakpoints.desktop,
                  onSelect: _select,
                ),
                const VerticalDivider(width: 1, color: AppColors.borderSoft),
                Expanded(child: pages),
              ],
            ),
          );
        }

        return Scaffold(
          body: pages,
          bottomNavigationBar: Container(
            key: const ValueKey('mobile-bottom-navigation'),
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
          ),
        );
      },
    );
  }
}

/// 桌面端侧边导航：宽屏显示图标 + 文字，中屏只显示图标。
class _SideNavigation extends StatelessWidget {
  const _SideNavigation({
    required this.items,
    required this.index,
    required this.extended,
    required this.onSelect,
  });

  final List<(IconData, IconData, String)> items;
  final int index;
  final bool extended;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final width = extended ? 232.0 : 84.0;
    return Container(
      key: const ValueKey('desktop-side-navigation'),
      width: width,
      color: AppColors.bgSoft,
      child: SafeArea(
        right: false,
        child: Column(
          crossAxisAlignment: extended
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: extended ? 22 : 0,
                vertical: 26,
              ),
              child: Row(
                mainAxisAlignment: extended
                    ? MainAxisAlignment.start
                    : MainAxisAlignment.center,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      gradient: AppColors.brandGradient,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'K',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  if (extended) ...[
                    const SizedBox(width: 10),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '练K',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text('K线训练营', style: AppText.tiny),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 6),
            for (var i = 0; i < items.length; i++)
              _SideNavItem(
                item: items[i],
                selected: i == index,
                extended: extended,
                onTap: () => onSelect(i),
              ),
            const Spacer(),
            if (extended)
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 8, 22, 18),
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
              )
            else
              const Padding(
                padding: EdgeInsets.only(bottom: 20),
                child: Icon(Icons.circle, size: 6, color: AppColors.up),
              ),
          ],
        ),
      ),
    );
  }
}

class _SideNavItem extends StatelessWidget {
  const _SideNavItem({
    required this.item,
    required this.selected,
    required this.extended,
    required this.onTap,
  });

  final (IconData, IconData, String) item;
  final bool selected;
  final bool extended;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.brandBright : AppColors.textMuted;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: extended ? 14 : 12,
        vertical: 4,
      ),
      child: Material(
        color: selected
            ? AppColors.brand.withValues(alpha: .16)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          hoverColor: AppColors.surfaceHigh.withValues(alpha: .5),
          child: Container(
            height: 46,
            padding: EdgeInsets.symmetric(horizontal: extended ? 14 : 0),
            alignment: extended ? Alignment.centerLeft : Alignment.center,
            child: Row(
              mainAxisAlignment: extended
                  ? MainAxisAlignment.start
                  : MainAxisAlignment.center,
              children: [
                Icon(selected ? item.$2 : item.$1, size: 21, color: color),
                if (extended) ...[
                  const SizedBox(width: 12),
                  Text(
                    item.$3,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: selected ? AppColors.textPrimary : color,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                  const Spacer(),
                  if (selected)
                    Container(
                      width: 4,
                      height: 16,
                      decoration: BoxDecoration(
                        color: AppColors.brandBright,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
