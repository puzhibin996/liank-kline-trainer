import 'package:flutter/material.dart';

import '../core/app_theme.dart';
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        // 页面首次点击时再创建，避免未打开页面的网络请求与定时器常驻
        children: List.generate(
          _pages.length,
          (i) => _loaded.contains(i) ? _pages[i] : const SizedBox.shrink(),
        ),
      ),
      bottomNavigationBar: Container(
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
                    onTap: () => setState(() {
                      _index = i;
                      _loaded.add(i);
                    }),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedScale(
                          scale: selected ? 1 : .92,
                          duration: const Duration(milliseconds: 160),
                          child: Icon(
                            selected ? item.$2 : item.$1,
                            size: 23,
                            color: selected ? AppColors.brandBright : AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.$3,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: selected ? AppColors.textPrimary : AppColors.textMuted,
                            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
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
  }
}
