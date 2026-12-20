import 'package:flutter/material.dart';

/// 深色行情风配色，遵循 A 股「红涨绿跌」。
class AppColors {
  static const bg = Color(0xFF080A0F);
  static const bgSoft = Color(0xFF0C0F15);
  static const surface = Color(0xFF121620);
  static const surfaceHigh = Color(0xFF1A2130);
  static const surfaceGlass = Color(0xE610141C);

  static const border = Color(0x1FFFFFFF);
  static const borderSoft = Color(0x14FFFFFF);

  static const textPrimary = Color(0xFFF5F7FA);
  static const textSecondary = Color(0xFF9AA5B6);
  static const textMuted = Color(0xFF667183);

  static const brand = Color(0xFF4D7CFE);
  static const brandBright = Color(0xFF7DA2FF);
  static const gold = Color(0xFFF0B90B);

  static const up = Color(0xFFFF4D5E);
  static const upSoft = Color(0x26FF4D5E);
  static const down = Color(0xFF0ECB81);
  static const downSoft = Color(0x260ECB81);
  static const flat = Color(0xFF9AA5B6);

  static const ma5 = Color(0xFFF0B90B);
  static const ma10 = Color(0xFF4D9BFF);
  static const ma20 = Color(0xFFB07BFF);
  static const ma60 = Color(0xFF4FD1C5);
  static const bollLine = Color(0xFF5B8CFF);

  static Color byChange(double v) => v > 0 ? up : (v < 0 ? down : flat);

  static BoxDecoration card({double radius = 20, Gradient? gradient}) => BoxDecoration(
        color: gradient == null ? surface : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderSoft),
      );

  static LinearGradient get brandGradient => const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [brand, Color(0xFF76A0FF)],
      );

  static LinearGradient get deckGradient => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF141B28), Color(0xFF0A0D13)],
      );

  static LinearGradient get buyGradient => const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [Color(0xFFFF4D5E), Color(0xFFFF7381)],
      );

  static LinearGradient get sellGradient => const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [Color(0xFF0ECB81), Color(0xFF35DFA0)],
      );
}

/// 情绪阶段配色，今日K线与情绪根因页共用同一套语义色。
Color sentimentPhaseColor(String phase) => switch (phase) {
  '高潮' => AppColors.up,
  '发酵' => const Color(0xFFFF8A4C),
  '分歧' => AppColors.gold,
  '修复' => AppColors.brandBright,
  '冰点' => const Color(0xFF4FD1C5),
  _ => AppColors.down,
};

/// 字号阶梯，避免到处出现 9px 小字
class AppText {
  static const display = TextStyle(fontSize: 26, fontWeight: FontWeight.w700, height: 1.25);
  static const h1 = TextStyle(fontSize: 20, fontWeight: FontWeight.w700, height: 1.3);
  static const h2 = TextStyle(fontSize: 17, fontWeight: FontWeight.w600, height: 1.35);
  static const title = TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.4);
  static const body = TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.6);
  static const label = TextStyle(fontSize: 11.5, color: AppColors.textMuted, height: 1.4);
  static const tiny = TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.35);
  static const num = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    fontFeatures: [FontFeature.tabularFigures()],
    height: 1.2,
  );
}

ThemeData buildAppTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: AppColors.bg,
    colorScheme: const ColorScheme.dark(
      primary: AppColors.brand,
      onPrimary: Colors.white,
      secondary: AppColors.gold,
      surface: AppColors.surface,
      onSurface: AppColors.textPrimary,
      error: AppColors.up,
    ),
  );

  return base.copyWith(
    textTheme: base.textTheme
        .apply(bodyColor: AppColors.textPrimary, displayColor: AppColors.textPrimary)
        .copyWith(
          titleLarge: AppText.h1,
          titleMedium: AppText.h2,
          bodyMedium: const TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.6),
          bodySmall: AppText.label,
          labelSmall: AppText.tiny,
        ),
    dividerColor: AppColors.borderSoft,
    scaffoldBackgroundColor: AppColors.bg,
    splashFactory: InkSparkle.splashFactory,
    iconTheme: const IconThemeData(color: AppColors.textSecondary),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: AppColors.textPrimary,
        fontSize: 17,
        fontWeight: FontWeight.w600,
      ),
      iconTheme: IconThemeData(color: AppColors.textPrimary),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Color(0xFF121620),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        // 统一使用淡入推进：不再启用 iOS 的左缘滑动返回手势
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
      },
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: AppColors.brand,
      inactiveTrackColor: AppColors.surfaceHigh,
      thumbColor: Colors.white,
      overlayColor: AppColors.brand.withValues(alpha: .12),
      trackHeight: 3,
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: AppColors.surfaceHigh,
      contentTextStyle: TextStyle(fontSize: 12.5, color: AppColors.textPrimary),
      behavior: SnackBarBehavior.floating,
    ),
  );
}

/// 兼容旧用法的卡片容器
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color = AppColors.surface,
    this.borderColor = AppColors.borderSoft,
    this.radius = 20,
    this.gradient,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final Color borderColor;
  final double radius;
  final Gradient? gradient;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: Ink(
          decoration: BoxDecoration(
            color: gradient == null ? color : null,
            gradient: gradient,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: borderColor),
          ),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class TagChip extends StatelessWidget {
  const TagChip({
    super.key,
    required this.text,
    this.color = AppColors.textSecondary,
    this.background,
    this.padding = const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
  });

  final String text;
  final Color color;
  final Color? background;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: background ?? color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: .24), width: .6),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 10.5, color: color, fontWeight: FontWeight.w500, height: 1.25),
      ),
    );
  }
}
