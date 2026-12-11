import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/format.dart';
import '../core/ui.dart';
import '../data/mock_market.dart';
import '../widgets/mini_charts.dart';
import 'trainer_screen.dart';

class MarketScreen extends StatefulWidget {
  const MarketScreen({super.key});

  @override
  State<MarketScreen> createState() => _MarketScreenState();
}

class _MarketScreenState extends State<MarketScreen> {
  final TextEditingController _search = TextEditingController();
  Timer? _timer;
  int _sort = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final keyword = _search.text.trim();
    final all = MockMarket.instruments.map((e) => MockMarket.quote(e.code)).toList();
    var quotes = all.where((q) {
      if (keyword.isEmpty) return true;
      return q.instrument.code.contains(keyword) || q.instrument.name.contains(keyword);
    }).toList();
    if (_sort == 1) quotes.sort((a, b) => b.changePct.compareTo(a.changePct));
    if (_sort == 2) quotes.sort((a, b) => a.changePct.compareTo(b.changePct));

    final upCount = all.where((q) => q.isUp).length;
    final downCount = all.length - upCount;
    final avg = all.isEmpty ? 0.0 : all.fold<double>(0, (a, b) => a + b.changePct) / all.length;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('行情', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                  SizedBox(height: 4),
                  Text('挑一只标的，直接开始一局训练',
                      style: TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
                ],
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppColors.borderSoft),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.wifi_tethering_rounded, size: 12, color: AppColors.down),
                    SizedBox(width: 4),
                    Text('本地沙盒', style: TextStyle(fontSize: 10, color: AppColors.textSecondary)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _summaryCard(upCount, downCount, avg),
          const SizedBox(height: 18),
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              hintText: '搜索代码 / 名称',
              hintStyle: const TextStyle(fontSize: 12.5, color: AppColors.textMuted),
              prefixIcon: const Icon(Icons.search_rounded, size: 19, color: AppColors.textMuted),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 13),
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
                borderSide: BorderSide(color: AppColors.brand.withValues(alpha: .55)),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _sortChip('默认', 0),
              const SizedBox(width: 8),
              _sortChip('涨幅榜', 1),
              const SizedBox(width: 8),
              _sortChip('跌幅榜', 2),
              const Spacer(),
              Text('${quotes.length} 只标的',
                  style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
            ],
          ),
          const SizedBox(height: 14),
          if (quotes.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(
                child: Text('没有找到匹配的标的',
                    style: TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
              ),
            )
          else
            ...quotes.map((q) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _quoteCard(q),
                )),
          const SizedBox(height: 8),
          const Center(
            child: Text('行情为本地生成的训练样本，仅用于练习，不构成投资建议',
                style: TextStyle(fontSize: 9.5, color: AppColors.textMuted)),
          ),
        ],
      ),
    );
  }

  Widget _summaryCard(int up, int down, double avg) {
    final color = avg >= 0 ? AppColors.up : AppColors.down;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1A2333), Color(0xFF121620)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.borderSoft),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('训练池今日表现', style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(fmtPct(avg),
                        style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            height: 1,
                            color: color,
                            fontFeatures: const [FontFeature.tabularFigures()])),
                    const SizedBox(width: 6),
                    const Text('平均涨跌', style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
                  ],
                ),
              ],
            ),
          ),
          Container(width: .6, height: 40, color: AppColors.borderSoft),
          const SizedBox(width: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Row(
                children: [
                  _bubble('上涨 $up', AppColors.up),
                  const SizedBox(width: 6),
                  _bubble('下跌 $down', AppColors.down),
                ],
              ),
              const SizedBox(height: 8),
              Text('${MockMarket.instruments.length} 只标的可训练',
                  style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _bubble(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(text, style: TextStyle(fontSize: 10, color: color)),
    );
  }

  Widget _sortChip(String label, int value) {
    final selected = _sort == value;
    return Pressable(
      onTap: () => setState(() => _sort = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppColors.brand.withValues(alpha: .14) : AppColors.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
              color: selected ? AppColors.brand.withValues(alpha: .5) : AppColors.borderSoft),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 11,
                color: selected ? AppColors.brandBright : AppColors.textSecondary)),
      ),
    );
  }

  Widget _quoteCard(Quote q) {
    final color = q.isUp ? AppColors.up : AppColors.down;
    final spark = MockMarket.sparkline(q.instrument.code);
    return Pressable(
      onTap: () => startTraining(context, code: q.instrument.code),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        decoration: AppColors.card(radius: 16),
        child: Row(
          children: [
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(q.instrument.name,
                            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                            overflow: TextOverflow.ellipsis),
                      ),
                      const SizedBox(width: 6),
                      Text(q.instrument.code,
                          style: const TextStyle(
                              fontSize: 10,
                              color: AppColors.textMuted,
                              fontFeatures: [FontFeature.tabularFigures()])),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      TagChip(text: q.instrument.sector),
                      const SizedBox(width: 6),
                      Text('额 ${fmtCompact(q.turnOver)}',
                          style: const TextStyle(fontSize: 9.5, color: AppColors.textMuted)),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 3,
              child: Center(
                child: Sparkline(values: spark, color: color, width: 70, height: 30, filled: true),
              ),
            ),
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(fmtPrice(q.price),
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: color,
                          height: 1.1,
                          fontFeatures: const [FontFeature.tabularFigures()])),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: .13),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(fmtPct(q.changePct),
                        style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: color,
                            fontFeatures: const [FontFeature.tabularFigures()])),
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
