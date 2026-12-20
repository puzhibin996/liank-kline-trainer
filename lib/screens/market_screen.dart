import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/format.dart';
import '../core/responsive.dart';
import '../core/ui.dart';
import '../services/live_market_service.dart';
import 'today_screen.dart';

class MarketScreen extends StatefulWidget {
  const MarketScreen({super.key});

  @override
  State<MarketScreen> createState() => _MarketScreenState();
}

class _MarketScreenState extends State<MarketScreen> {
  final TextEditingController _search = TextEditingController();
  MarketOverview? _data;
  Timer? _timer;
  bool _loading = true;
  bool _refreshing = false;
  String? _error;
  int _tab = 0;
  int _sort = 0;
  int _flowFilter = 0;

  static const _tabs = ['全量个股', '行业板块', '龙头识别', '资金偏好'];

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_isTradingTime(DateTime.now())) _load();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool force = false}) async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      final result = await LiveMarketService.fetchMarketOverview(force: force);
      if (!mounted) return;
      setState(() {
        _data = result;
        _loading = false;
        _refreshing = false;
        _error = result.stale ? '上游暂时不可用，当前为最近成功快照' : null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _refreshing = false;
        _error = '更新失败：${error.toString().replaceFirst('Exception: ', '')}';
      });
    }
  }

  bool _isTradingTime(DateTime time) {
    if (time.weekday > DateTime.friday) return false;
    final minute = time.hour * 60 + time.minute;
    return (minute >= 570 && minute <= 690) || (minute >= 780 && minute <= 900);
  }

  String get _searchHint => switch (_tab) {
    1 => '搜索板块 / 领涨股',
    2 => '搜索龙头 / 所属板块',
    _ => '搜索全部 A 股代码 / 名称',
  };

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final gutter = context.pageGutter;
    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -1),
          radius: 1.25,
          colors: [Color(0xFF17233B), AppColors.bg],
          stops: [0, .55],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _header(),
            if (data != null) ...[
              ContentWidth(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: gutter),
                  child: _summary(data),
                ),
              ),
              const SizedBox(height: 12),
              _tabBar(),
              const SizedBox(height: 10),
              ContentWidth(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: gutter),
                  child: TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: _searchHint,
                      hintStyle: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        size: 19,
                        color: AppColors.textMuted,
                      ),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 11),
                      filled: true,
                      fillColor: AppColors.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(
                          color: AppColors.borderSoft,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(
                          color: AppColors.borderSoft,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: AppColors.brand.withValues(alpha: .55),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
            if (_error != null && data != null)
              ContentWidth(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(gutter + 2, 7, gutter + 2, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        fontSize: 10,
                        color: AppColors.gold,
                      ),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 10),
            Expanded(
              child: _loading
                  ? _messageView('正在加载全市场实时行情…', loading: true)
                  : data == null
                  ? _messageView(_error ?? '行情暂时不可用')
                  : _body(data),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    final gutter = context.pageGutter;
    return ContentWidth(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          context.isCompact ? 20 : gutter,
          10,
          context.isCompact ? 12 : gutter,
          10,
        ),
        child: Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('全市场行情', style: AppText.h1),
                  SizedBox(height: 3),
                  Text('全量个股 · 板块龙头 · 主力资金', style: AppText.label),
                ],
              ),
            ),
            if (_refreshing)
              const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.brand,
                  ),
                ),
              )
            else
              RoundIconButton(
                icon: Icons.refresh_rounded,
                tooltip: '刷新全市场',
                onTap: () => _load(force: true),
              ),
          ],
        ),
      ),
    );
  }

  Widget _summary(MarketOverview data) {
    final up = data.stocks.where((item) => item.changePercent > 0).length;
    final down = data.stocks.where((item) => item.changePercent < 0).length;
    double? flow;
    for (final stock in data.stocks) {
      if (stock.mainNet != null) flow = (flow ?? 0) + stock.mainNet!;
    }
    MarketStock? favoriteStock;
    for (final stock in data.stocks) {
      if (stock.mainNet != null &&
          (favoriteStock == null || stock.mainNet! > favoriteStock.mainNet!)) {
        favoriteStock = stock;
      }
    }
    MarketSector? favoriteSector;
    for (final sector in data.sectors) {
      if (sector.netInflow != null &&
          (favoriteSector == null ||
              sector.netInflow! > favoriteSector.netInflow!)) {
        favoriteSector = sector;
      }
    }
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.brand.withValues(alpha: .17), AppColors.surface],
        ),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: AppColors.brand.withValues(alpha: .22)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              _MarketMetric(label: '沪深北 A 股', value: '${data.stocks.length}'),
              _MarketMetric(label: '上涨 / 下跌', value: '$up / $down'),
              _MarketMetric(
                label: '主力净流入合计',
                value: flow == null ? '--' : fmtCompact(flow),
                color: flow == null ? null : AppColors.byChange(flow),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            decoration: BoxDecoration(
              color: AppColors.bg.withValues(alpha: .34),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text.rich(
              TextSpan(
                style: const TextStyle(
                  fontSize: 10.5,
                  color: AppColors.textMuted,
                  height: 1.5,
                ),
                children: [
                  const TextSpan(text: '资金偏爱  '),
                  TextSpan(
                    text: favoriteSector == null
                        ? '板块 --'
                        : favoriteSector.name,
                    style: const TextStyle(
                      color: AppColors.gold,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const TextSpan(text: '  ·  个股 '),
                  TextSpan(
                    text: favoriteStock == null
                        ? '--'
                        : '${favoriteStock.name} ${fmtCompact(favoriteStock.mainNet!)}',
                    style: const TextStyle(
                      color: AppColors.up,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '${data.source} · ${data.asOf == null ? '市场时间未返回' : fmtDateTime(data.asOf!)}'
              '${data.stale ? ' · 快照' : ''}',
              style: AppText.tiny,
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabBar() {
    return ContentWidth(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: context.pageGutter),
        child: Row(
          children: List.generate(_tabs.length, (index) {
            final selected = _tab == index;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Pressable(
                onTap: () => setState(() {
                  _tab = index;
                  _sort = index == 3 ? 2 : 0;
                  _search.clear();
                }),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: selected ? AppColors.brand : AppColors.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: selected ? AppColors.brand : AppColors.borderSoft,
                    ),
                  ),
                  child: Text(
                    _tabs[index],
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: selected ? Colors.white : AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget _body(MarketOverview data) => switch (_tab) {
    1 => _sectorList(data),
    2 => _leaderList(data),
    3 => _stockList(data, flowMode: true),
    _ => _stockList(data),
  };

  List<MarketStock> _visibleStocks(MarketOverview data, bool flowMode) {
    final keyword = _search.text.trim().toLowerCase();
    var rows = data.stocks.where((stock) {
      if (keyword.isNotEmpty &&
          !stock.name.toLowerCase().contains(keyword) &&
          !stock.code.contains(keyword)) {
        return false;
      }
      if (flowMode && _flowFilter == 1) return (stock.mainNet ?? 0) > 0;
      if (flowMode && _flowFilter == 2) return (stock.mainNet ?? 0) < 0;
      return true;
    }).toList();
    switch (_sort) {
      case 1:
        rows.sort((a, b) => a.changePercent.compareTo(b.changePercent));
      case 2:
        rows.sort((a, b) {
          final left = a.mainNet;
          final right = b.mainNet;
          if (left == null && right == null) return 0;
          if (left == null) return 1;
          if (right == null) return -1;
          return flowMode && _flowFilter == 2
              ? left.compareTo(right)
              : right.compareTo(left);
        });
      case 3:
        rows.sort((a, b) => b.amount.compareTo(a.amount));
      case 4:
        rows.sort((a, b) => b.turnoverRate.compareTo(a.turnoverRate));
      default:
        rows.sort((a, b) => b.changePercent.compareTo(a.changePercent));
    }
    return rows;
  }

  Widget _stockList(MarketOverview data, {bool flowMode = false}) {
    final stocks = _visibleStocks(data, flowMode);
    final padding = EdgeInsets.fromLTRB(
      context.pageGutter,
      0,
      context.pageGutter,
      28,
    );
    final footer = Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Center(
        child: Text(
          stocks.isEmpty ? '没有匹配的股票' : '已加载全部 ${stocks.length} 只 · 数据含停牌/无成交证券',
          style: AppText.tiny,
        ),
      ),
    );
    Widget stockTile(int index) {
      final stock = stocks[index];
      return LiveStockTile(
        stock: stock,
        rank: flowMode ? index + 1 : null,
        onTap: () => openTodayStock(context, stock, '沪深北 A 股'),
      );
    }

    if (!context.isCompact) {
      return ContentWidth(
        child: Padding(
          padding: padding,
          child: RefreshIndicator(
            onRefresh: () => _load(force: true),
            color: AppColors.brand,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: _stockControls(
                    stocks.length,
                    data.stocks.length,
                    flowMode,
                  ),
                ),
                SliverGrid(
                  key: const ValueKey('market-stock-grid'),
                  delegate: SliverChildBuilderDelegate(
                    (_, index) => stockTile(index),
                    childCount: stocks.length,
                  ),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: context.screenWidth >= 1700 ? 3 : 2,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 2,
                    mainAxisExtent: 112,
                  ),
                ),
                SliverToBoxAdapter(child: footer),
              ],
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _load(force: true),
      color: AppColors.brand,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: padding,
        itemCount: stocks.length + 2,
        itemBuilder: (context, index) {
          if (index == 0) {
            return _stockControls(stocks.length, data.stocks.length, flowMode);
          }
          if (index == stocks.length + 1) return footer;
          return stockTile(index - 1);
        },
      ),
    );
  }

  Widget _stockControls(int visible, int total, bool flowMode) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (flowMode)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chip(
                  '全部资金',
                  _flowFilter == 0,
                  () => setState(() => _flowFilter = 0),
                ),
                _chip(
                  '净流入',
                  _flowFilter == 1,
                  () => setState(() => _flowFilter = 1),
                ),
                _chip(
                  '净流出',
                  _flowFilter == 2,
                  () => setState(() => _flowFilter = 2),
                ),
              ],
            ),
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chip('涨幅榜', _sort == 0, () => setState(() => _sort = 0)),
                _chip('跌幅榜', _sort == 1, () => setState(() => _sort = 1)),
                _chip('主力净流入', _sort == 2, () => setState(() => _sort = 2)),
                _chip('成交额', _sort == 3, () => setState(() => _sort = 3)),
                _chip('换手率', _sort == 4, () => setState(() => _sort = 4)),
              ],
            ),
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                flowMode ? '主力净流入采用新浪大单口径，点击可查看个股日 K' : '完整沪深北 A 股列表，支持全量搜索与排序',
                style: AppText.tiny,
              ),
            ),
            const SizedBox(width: 8),
            Text('$visible / $total 只', style: AppText.tiny),
          ],
        ),
        const SizedBox(height: 11),
      ],
    );
  }

  Widget _sectorList(MarketOverview data) {
    final keyword = _search.text.trim().toLowerCase();
    final sectors = data.sectors.where((sector) {
      return keyword.isEmpty ||
          sector.name.toLowerCase().contains(keyword) ||
          sector.leaderName.toLowerCase().contains(keyword) ||
          sector.code.toLowerCase().contains(keyword);
    }).toList();
    if (_sort == 1) {
      sectors.sort(
        (a, b) => (b.netInflow ?? double.negativeInfinity).compareTo(
          a.netInflow ?? double.negativeInfinity,
        ),
      );
    } else if (_sort == 2) {
      sectors.sort((a, b) => a.changePercent.compareTo(b.changePercent));
    } else {
      sectors.sort((a, b) => b.changePercent.compareTo(a.changePercent));
    }
    final controls = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _chip('板块涨幅', _sort == 0, () => setState(() => _sort = 0)),
              _chip('资金净流入', _sort == 1, () => setState(() => _sort = 1)),
              _chip('板块跌幅', _sort == 2, () => setState(() => _sort = 2)),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text('全部 ${sectors.length} 个行业板块 · 点击查看完整成分股', style: AppText.tiny),
        const SizedBox(height: 11),
      ],
    );
    Widget sectorTile(MarketSector sector) => LiveSectorTile(
      sector: sector,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => TodaySectorScreen(sector: sector)),
      ),
    );
    if (!context.isCompact) {
      return ContentWidth(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            context.pageGutter,
            0,
            context.pageGutter,
            28,
          ),
          child: RefreshIndicator(
            onRefresh: () => _load(force: true),
            color: AppColors.brand,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(child: controls),
                SliverGrid(
                  key: const ValueKey('market-sector-grid'),
                  delegate: SliverChildBuilderDelegate(
                    (_, index) => sectorTile(sectors[index]),
                    childCount: sectors.length,
                  ),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: context.screenWidth >= 1700 ? 3 : 2,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 2,
                    mainAxisExtent: 122,
                  ),
                ),
                if (sectors.isEmpty)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Center(
                        child: Text('没有匹配的板块', style: AppText.label),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(force: true),
      color: AppColors.brand,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
        children: [
          controls,
          ...sectors.map(sectorTile),
          if (sectors.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: Text('没有匹配的板块', style: AppText.label)),
            ),
        ],
      ),
    );
  }

  Widget _leaderList(MarketOverview data) {
    final stockBySymbol = {
      for (final stock in data.stocks) stock.symbol: stock,
    };
    final keyword = _search.text.trim().toLowerCase();
    final leaders = data.sectors.where((sector) {
      if (sector.leaderSymbol.isEmpty) return false;
      return keyword.isEmpty ||
          sector.name.toLowerCase().contains(keyword) ||
          sector.leaderName.toLowerCase().contains(keyword) ||
          sector.leaderCode.contains(keyword);
    }).toList();
    if (_sort == 1) {
      leaders.sort((a, b) => b.leaderPercent.compareTo(a.leaderPercent));
    } else if (_sort == 2) {
      leaders.sort(
        (a, b) =>
            (stockBySymbol[b.leaderSymbol]?.mainNet ?? double.negativeInfinity)
                .compareTo(
                  stockBySymbol[a.leaderSymbol]?.mainNet ??
                      double.negativeInfinity,
                ),
      );
    } else {
      leaders.sort((a, b) => b.changePercent.compareTo(a.changePercent));
    }
    final controls = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _chip('板块强度', _sort == 0, () => setState(() => _sort = 0)),
              _chip('龙头涨幅', _sort == 1, () => setState(() => _sort = 1)),
              _chip('主力净流入', _sort == 2, () => setState(() => _sort = 2)),
            ],
          ),
        ),
        const SizedBox(height: 8),
        const Text('按新浪行业板块领涨股识别，并叠加主力资金验证', style: AppText.tiny),
        const SizedBox(height: 11),
      ],
    );
    const footer = Padding(
      padding: EdgeInsets.symmetric(vertical: 16),
      child: Center(child: Text('龙头为行情特征识别，不构成荐股', style: AppText.tiny)),
    );
    if (!context.isCompact) {
      return ContentWidth(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            context.pageGutter,
            0,
            context.pageGutter,
            28,
          ),
          child: RefreshIndicator(
            onRefresh: () => _load(force: true),
            color: AppColors.brand,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(child: controls),
                SliverGrid(
                  key: const ValueKey('market-leader-grid'),
                  delegate: SliverChildBuilderDelegate(
                    (_, index) => _leaderCard(
                      leaders[index],
                      stockBySymbol[leaders[index].leaderSymbol],
                      index + 1,
                    ),
                    childCount: leaders.length,
                  ),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: context.screenWidth >= 1700 ? 3 : 2,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 2,
                    mainAxisExtent: 142,
                  ),
                ),
                const SliverToBoxAdapter(child: footer),
              ],
            ),
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(force: true),
      color: AppColors.brand,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
        itemCount: leaders.length + 2,
        itemBuilder: (context, index) {
          if (index == 0) return controls;
          if (index == leaders.length + 1) return footer;
          final sector = leaders[index - 1];
          return _leaderCard(sector, stockBySymbol[sector.leaderSymbol], index);
        },
      ),
    );
  }

  Widget _leaderCard(MarketSector sector, MarketStock? quote, int rank) {
    final stock =
        quote ??
        MarketStock(
          symbol: sector.leaderSymbol,
          code: sector.leaderCode,
          name: sector.leaderName,
          price: sector.leaderPrice,
          changePercent: sector.leaderPercent,
          amount: 0,
          turnoverRate: 0,
          mainNet: null,
          mainNetPercent: null,
          inactive: sector.leaderPrice <= 0,
        );
    final color = AppColors.byChange(sector.leaderPercent);
    return Pressable(
      onTap: () => openTodayStock(context, stock, sector.name),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: AppColors.card(radius: 17),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: rank <= 3
                        ? AppColors.gold.withValues(alpha: .15)
                        : AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    '$rank',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: rank <= 3 ? AppColors.gold : AppColors.textMuted,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              sector.leaderName,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 7),
                          const TagChip(text: '板块领涨', color: AppColors.gold),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${sector.leaderCode} · ${sector.name}',
                        style: AppText.tiny,
                      ),
                    ],
                  ),
                ),
                Text(
                  fmtPercent(sector.leaderPercent),
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _leaderValue(
                    '现价',
                    fmtPrice(sector.leaderPrice),
                    color,
                  ),
                ),
                Expanded(
                  child: _leaderValue(
                    '主力净流入',
                    stock.mainNet == null ? '--' : fmtCompact(stock.mainNet!),
                    stock.mainNet == null
                        ? AppColors.textMuted
                        : AppColors.byChange(stock.mainNet!),
                  ),
                ),
                Expanded(
                  child: _leaderValue(
                    '板块涨幅',
                    fmtPercent(sector.changePercent),
                    AppColors.byChange(sector.changePercent),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _leaderValue(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppText.tiny),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 7),
      child: Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.brand.withValues(alpha: .16)
                : AppColors.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? AppColors.brand.withValues(alpha: .5)
                  : AppColors.borderSoft,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              color: selected ? AppColors.brandBright : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _messageView(String message, {bool loading = false}) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 130),
        Center(
          child: loading
              ? const SizedBox(
                  width: 27,
                  height: 27,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: AppColors.brand,
                  ),
                )
              : const Icon(
                  Icons.cloud_off_rounded,
                  size: 34,
                  color: AppColors.textMuted,
                ),
        ),
        const SizedBox(height: 14),
        Text(message, textAlign: TextAlign.center, style: AppText.label),
        if (!loading)
          TextButton(
            onPressed: () => _load(force: true),
            child: const Text('重新加载'),
          ),
      ],
    );
  }
}

class _MarketMetric extends StatelessWidget {
  const _MarketMetric({required this.label, required this.value, this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(label, style: AppText.tiny),
        ],
      ),
    );
  }
}
