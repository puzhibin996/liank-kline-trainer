import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_theme.dart';

/// 按下缩放反馈，让所有可点区域有「手感」
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.scale = .975,
    this.borderRadius,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  final double? borderRadius;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null ? null : (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// 分组标题
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actionText,
    this.onAction,
  });

  final String title;
  final String? subtitle;
  final String? actionText;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(title, style: AppText.h2),
        if (subtitle != null) ...[
          const SizedBox(width: 8),
          Expanded(
            child: Text(subtitle!,
                style: AppText.tiny, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ] else
          const Spacer(),
        if (actionText != null)
          GestureDetector(
            onTap: onAction,
            child: Row(
              children: [
                Text(actionText!, style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
                const Icon(Icons.chevron_right_rounded, size: 14, color: AppColors.textMuted),
              ],
            ),
          ),
      ],
    );
  }
}

/// 主按钮
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    this.icon = Icons.arrow_forward_rounded,
    this.onTap,
    this.height = 52,
    this.gradient,
    this.enabled = true,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final double height;
  final Gradient? gradient;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final active = enabled && onTap != null;
    return Pressable(
      onTap: active
          ? () {
              HapticFeedback.lightImpact();
              onTap!();
            }
          : null,
      child: AnimatedOpacity(
        opacity: active ? 1 : .4,
        duration: const Duration(milliseconds: 150),
        child: Container(
          height: height,
          decoration: BoxDecoration(
            gradient: gradient ?? AppColors.brandGradient,
            borderRadius: BorderRadius.circular(16),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: AppColors.brand.withValues(alpha: .32),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(label,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600, color: Colors.white)),
              if (icon != null) ...[
                const SizedBox(width: 6),
                Icon(icon, size: 18, color: Colors.white),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 玻璃胶囊按钮（工具栏、筛选）
class GlassChip extends StatelessWidget {
  const GlassChip({
    super.key,
    required this.label,
    this.icon,
    this.selected = false,
    this.accent = AppColors.brand,
    this.onTap,
    this.compact = false,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final Color accent;
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: EdgeInsets.symmetric(horizontal: compact ? 9 : 11, vertical: compact ? 5 : 7),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: .16) : AppColors.surfaceGlass,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? accent.withValues(alpha: .55) : AppColors.borderSoft,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: compact ? 12 : 13, color: selected ? accent : AppColors.textSecondary),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: compact ? 10.5 : 11.5,
                color: selected ? accent : AppColors.textSecondary,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 圆形图标按钮
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({
    super.key,
    required this.icon,
    this.onTap,
    this.size = 38,
    this.filled = false,
    this.color,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final bool filled;
  final Color? color;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final accent = color ?? AppColors.textPrimary;
    return Tooltip(
      message: tooltip ?? '',
      child: Pressable(
        onTap: onTap,
        scale: .92,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: filled ? AppColors.surfaceHigh : AppColors.surfaceGlass,
            shape: BoxShape.circle,
            border: Border.all(color: filled ? Colors.transparent : AppColors.borderSoft),
          ),
          child: Icon(icon, size: size * .46, color: onTap == null ? AppColors.textMuted : accent),
        ),
      ),
    );
  }
}

/// 统计单元：值在上、说明在下
class StatBlock extends StatelessWidget {
  const StatBlock({
    super.key,
    required this.label,
    required this.value,
    this.color = AppColors.textPrimary,
    this.align = CrossAxisAlignment.start,
    this.valueSize = 18,
  });

  final String label;
  final String value;
  final Color color;
  final CrossAxisAlignment align;
  final double valueSize;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: align,
      children: [
        Text(label, style: AppText.tiny),
        const SizedBox(height: 4),
        Text(value,
            style: TextStyle(
              fontSize: valueSize,
              fontWeight: FontWeight.w700,
              color: color,
              height: 1.15,
              fontFeatures: const [FontFeature.tabularFigures()],
            )),
      ],
    );
  }
}

/// 带图标的能力条
class AbilityBar extends StatelessWidget {
  const AbilityBar({
    super.key,
    required this.label,
    required this.value,
    required this.color,
    this.hint,
  });

  final String label;
  final double value;
  final Color color;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(label, style: const TextStyle(fontSize: 12.5, color: AppColors.textPrimary)),
              if (hint != null) ...[
                const SizedBox(width: 6),
                Expanded(
                  child: Text(hint!,
                      style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                      overflow: TextOverflow.ellipsis),
                ),
              ] else
                const Spacer(),
              Text('${(value * 100).round()}',
                  style: TextStyle(
                      fontSize: 12,
                      color: color,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()])),
            ],
          ),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: value),
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => LinearProgressIndicator(
                value: v,
                minHeight: 5,
                backgroundColor: AppColors.surfaceHigh,
                valueColor: AlwaysStoppedAnimation(color.withValues(alpha: .9)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 空状态
class EmptyHint extends StatelessWidget {
  const EmptyHint({super.key, required this.text, this.icon = Icons.auto_graph});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      decoration: AppColors.card(radius: 18).copyWith(color: AppColors.surface.withValues(alpha: .5)),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.textMuted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: const TextStyle(fontSize: 12, color: AppColors.textMuted, height: 1.55)),
          ),
        ],
      ),
    );
  }
}
