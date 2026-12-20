import 'package:flutter/material.dart';

import '../core/app_info.dart';
import '../core/app_theme.dart';
import '../core/format.dart';
import '../core/responsive.dart';
import '../core/ui.dart';
import '../engine/training_log.dart';
import '../services/user_store.dart';
import 'history_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  @override
  Widget build(BuildContext context) {
    final sessions = TrainingLog.sessions;
    final count = TrainingLog.count;

    final avgExcess = sessions.isEmpty
        ? 0.0
        : sessions.fold<double>(0, (a, b) => a + b.excess) / sessions.length;
    final avgDd = sessions.isEmpty
        ? 0.0
        : sessions.fold<double>(0, (a, b) => a + b.maxDrawdown) /
              sessions.length;
    final avgWin = sessions.isEmpty
        ? 0.0
        : sessions.fold<double>(0, (a, b) => a + b.winRate) / sessions.length;

    final timing = (0.5 + avgExcess * 4).clamp(0.0, 1.0);
    final risk = (1 - avgDd * 3.2).clamp(0.0, 1.0);
    final execution = (avgWin * 0.6 + TrainingLog.avgScore / 100 * 0.4).clamp(
      0.0,
      1.0,
    );

    final abilities = Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 4),
      decoration: AppColors.card(radius: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('能力刻度', style: AppText.title),
          const SizedBox(height: 4),
          const Text(
            '基于历史复盘自动估算，仅作训练参考',
            style: TextStyle(fontSize: 10, color: AppColors.textMuted),
          ),
          const SizedBox(height: 18),
          AbilityBar(
            label: '择时能力',
            hint: '进出场位置与超额收益',
            value: count == 0 ? 0 : timing,
            color: AppColors.brand,
          ),
          AbilityBar(
            label: '风控能力',
            hint: '回撤与仓位管理',
            value: count == 0 ? 0 : risk,
            color: AppColors.down,
          ),
          AbilityBar(
            label: '执行能力',
            hint: '胜率与动作一致性',
            value: count == 0 ? 0 : execution,
            color: AppColors.gold,
          ),
        ],
      ),
    );
    final gutter = context.isCompact ? 20.0 : context.pageGutter;
    return SafeArea(
      bottom: false,
      child: ContentWidth(
        child: ListView(
          padding: EdgeInsets.fromLTRB(gutter, 10, gutter, 32),
          children: [
            const Text(
              '我的档案',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            const Text(
              '每一次复盘，都会留下能力的刻度。',
              style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
            ),
            const SizedBox(height: 18),
            _statCard(),
            const SizedBox(height: 16),
            if (!context.isDesktop) ...[
              _journal(),
              const SizedBox(height: 14),
              abilities,
              const SizedBox(height: 14),
              _achievements(count),
              const SizedBox(height: 14),
              _settings(context),
            ] else
              Row(
                key: const ValueKey('profile-desktop-columns'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        _journal(),
                        const SizedBox(height: 16),
                        abilities,
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      children: [
                        _achievements(count),
                        const SizedBox(height: 16),
                        _settings(context),
                      ],
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _journal() {
    final trades = UserStore.recentTrades.take(4).toList();
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      decoration: AppColors.card(radius: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.storage_rounded,
                size: 16,
                color: AppColors.brand,
              ),
              const SizedBox(width: 8),
              const Text('交易记录', style: AppText.title),
              const Spacer(),
              Text(
                '已保存 ${UserStore.totalTrades} 笔',
                style: const TextStyle(
                  fontSize: 10,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '用户 ${UserStore.userId.isEmpty ? '本地交易员' : UserStore.userId} · 交易时间落库并绑定当前用户',
            maxLines: 2,
            style: const TextStyle(
              fontSize: 10,
              color: AppColors.textMuted,
              height: 1.5,
            ),
          ),
          if (trades.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text(
                '开始一局训练并下单，记录会保存在本地数据库。',
                style: TextStyle(fontSize: 11, color: AppColors.textMuted),
              ),
            )
          else
            for (final t in trades) ...[
              const SizedBox(height: 10),
              Divider(height: 1, color: Colors.white.withValues(alpha: .05)),
              const SizedBox(height: 10),
              Row(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: (t.side == 'buy' ? AppColors.up : AppColors.down)
                          .withValues(alpha: .14),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      t.side == 'buy' ? '买' : '卖',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: t.side == 'buy' ? AppColors.up : AppColors.down,
                      ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${t.name}  ${t.qty} 股 @ ${fmtPrice(t.price)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${t.mode == 'intraday' ? '分时' : '日线'} · 行情 ${two(t.barTime.month)}/${two(t.barTime.day)} ${two(t.barTime.hour)}:${two(t.barTime.minute)} · 下单 ${two(t.placedAt.hour)}:${two(t.placedAt.minute)}:${two(t.placedAt.second)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 9.5,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '费 ¥${t.fee.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontSize: 9.5,
                      color: AppColors.textMuted,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
        ],
      ),
    );
  }

  Widget _statCard() {
    final items = <(String, String)>[
      ('训练局数', '${TrainingLog.count}'),
      ('平均评分', TrainingLog.avgScore == 0 ? '--' : '${TrainingLog.avgScore}'),
      ('最高评分', TrainingLog.bestScore == 0 ? '--' : '${TrainingLog.bestScore}'),
      ('今日训练', '${TrainingLog.todayCount}'),
    ];
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1A2438), Color(0xFF121620)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.borderSoft),
      ),
      child: context.isCompact
          ? Column(
              children: [
                Row(children: items.sublist(0, 2).map(_statCell).toList()),
                const SizedBox(height: 16),
                Divider(height: 1, color: Colors.white.withValues(alpha: .06)),
                const SizedBox(height: 16),
                Row(children: items.sublist(2, 4).map(_statCell).toList()),
              ],
            )
          : Row(children: items.map(_statCell).toList()),
    );
  }

  Widget _statCell((String, String) item) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            item.$1,
            style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
          ),
          const SizedBox(height: 6),
          Text(
            item.$2,
            style: const TextStyle(
              fontSize: 27,
              fontWeight: FontWeight.w700,
              height: 1,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _achievements(int count) {
    final items = <(IconData, String, String, bool)>[
      (Icons.flag_outlined, '第一局', '完成首次复盘', count >= 1),
      (Icons.local_fire_department_outlined, '连练三局', '累计完成 3 局', count >= 3),
      (
        Icons.workspace_premium_outlined,
        '80 分俱乐部',
        '单局评分达到 80',
        TrainingLog.bestScore >= 80,
      ),
      (Icons.military_tech_outlined, '百炼成钢', '累计完成 30 局', count >= 30),
    ];
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppColors.card(radius: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('训练成就', style: AppText.title),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 2.35,
            children: items.map((e) {
              final unlocked = e.$4;
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: unlocked
                      ? AppColors.gold.withValues(alpha: .07)
                      : AppColors.surfaceHigh.withValues(alpha: .4),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: unlocked
                        ? AppColors.gold.withValues(alpha: .22)
                        : AppColors.borderSoft,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: unlocked
                            ? AppColors.gold.withValues(alpha: .14)
                            : AppColors.surfaceHigh,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        e.$1,
                        size: 17,
                        color: unlocked ? AppColors.gold : AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.$2,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: unlocked
                                  ? AppColors.textPrimary
                                  : AppColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            e.$3,
                            style: const TextStyle(
                              fontSize: 9,
                              color: AppColors.textMuted,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _settings(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      decoration: AppColors.card(radius: 20),
      child: Column(
        children: [
          _settingRow(
            Icons.cloud_outlined,
            '行情数据源',
            UserStore.hasItick ? 'iTick 真实' : '本地真实数据包',
            onTap: () => _editToken(context),
          ),
          Divider(height: 1, color: Colors.white.withValues(alpha: .06)),
          _settingRow(
            Icons.swap_horiz_rounded,
            '日线数据源',
            UserStore.dailySourceLabel,
            onTap: () async {
              final next = UserStore.dailySource == 'akshare'
                  ? 'baostock'
                  : 'akshare';
              await UserStore.setDailySource(next);
              if (mounted) setState(() {});
            },
          ),
          Divider(height: 1, color: Colors.white.withValues(alpha: .06)),
          _settingRow(Icons.folder_open_rounded, '日线历史', '6 标的 · 2019–2026'),
          Divider(height: 1, color: Colors.white.withValues(alpha: .06)),
          _settingRow(Icons.timeline_rounded, '分时历史', '5分钟 · 2023–2026'),
          Divider(height: 1, color: Colors.white.withValues(alpha: .06)),
          _settingRow(Icons.storage_outlined, '行情兜底', '失败自动回退本地沙盒'),
          Divider(height: 1, color: Colors.white.withValues(alpha: .06)),
          _settingRow(Icons.rule_outlined, '撮合规则', 'T+1 · 含手续费'),
          Divider(height: 1, color: Colors.white.withValues(alpha: .06)),
          _settingRow(
            Icons.history_rounded,
            '训练记录',
            TrainingLog.count == 0
                ? '暂无复盘'
                : '${TrainingLog.count} 局 · 胜率 ${(TrainingLog.summary.winRate * 100).toStringAsFixed(0)}%',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const HistoryScreen()),
            ),
          ),
          Divider(height: 1, color: Colors.white.withValues(alpha: .06)),
          _settingRow(Icons.storage_rounded, '交易数据库', '本地 · 按用户绑定'),
          Divider(height: 1, color: Colors.white.withValues(alpha: .06)),
          _settingRow(Icons.info_outline_rounded, '版本', 'v$appVersion'),
        ],
      ),
    );
  }

  Future<void> _editToken(BuildContext context) async {
    final ctrl = TextEditingController(text: UserStore.itickToken);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('iTick 行情 Token', style: TextStyle(fontSize: 17)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '在 itick.org 控制台获取 API Key，粘贴后训练将优先使用真实行情，失败会自动回退本地沙盒。',
              style: TextStyle(
                fontSize: 11.5,
                color: AppColors.textSecondary,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: ctrl,
              obscureText: true,
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: '粘贴 API Token',
                filled: true,
                fillColor: AppColors.surfaceHigh,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, ''),
            child: const Text('清除'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('保存', style: TextStyle(color: AppColors.brand)),
          ),
        ],
      ),
    );
    if (result == null) return;
    await UserStore.setItickToken(result);
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(this.context).showSnackBar(
      SnackBar(
        content: Text(
          result.trim().isEmpty ? '已切换为本地沙盒行情' : '已保存，下一次开始训练将拉取 iTick 真实行情',
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Widget _settingRow(
    IconData icon,
    String label,
    String value, {
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 15),
        child: Row(
          children: [
            Icon(icon, size: 16, color: AppColors.textMuted),
            const SizedBox(width: 10),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
            const Spacer(),
            Text(
              value,
              style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right_rounded,
                size: 15,
                color: AppColors.textMuted,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
