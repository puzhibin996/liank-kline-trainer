import 'package:flutter/material.dart';

/// 响应式断点：手机、平板/小窗、PC 与 Web 宽屏。
/// 桌面端使用独立的信息密度与多列布局，不再套用手机的紧凑窄列。
class Breakpoints {
  const Breakpoints._();

  static const double tablet = 720;
  static const double desktop = 1100;
}

extension ResponsiveContext on BuildContext {
  double get screenWidth => MediaQuery.sizeOf(this).width;

  /// 手机竖屏：单列 + 底部导航。
  bool get isCompact => screenWidth < Breakpoints.tablet;

  /// 平板或小窗：紧凑侧栏，内容可适当放宽。
  bool get isTablet =>
      screenWidth >= Breakpoints.tablet && screenWidth < Breakpoints.desktop;

  /// PC / Web 宽屏：侧边导航 + 多列内容。
  bool get isDesktop => screenWidth >= Breakpoints.desktop;

  /// 桌面端统一使用更大的页边距。
  double get pageGutter => isDesktop ? 28 : (isTablet ? 22 : 16);
}

/// 宽屏内容容器：限宽居中，避免超宽屏下一行内容拉得过长。
/// 手机端原样返回，不改变既有移动端布局。
class ContentWidth extends StatelessWidget {
  const ContentWidth({
    super.key,
    required this.child,
    this.maxWidth = 1600,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    if (context.isCompact) return child;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
