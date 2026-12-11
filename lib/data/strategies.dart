import '../models/models.dart';

const kStrategies = <Strategy>[
  Strategy(
    id: 'random',
    name: '随机盯盘',
    tagline: '不给前提，随机应变',
    description: '随机标的与日期，只给你一段行情。练的是临场判断：趋势、位置、节奏。',
    level: 1,
    allowShort: false,
    accent: 0xFF4B7BFF,
  ),
  Strategy(
    id: 'breakout',
    name: '平台突破',
    tagline: '箱体上沿 · 放量突破',
    description: '等待价格在平台上沿反复测试后放量突破，买在确认、卖在失速。',
    level: 1,
    allowShort: false,
    accent: 0xFFE8B44A,
  ),
  Strategy(
    id: 'pullback',
    name: '趋势回踩',
    tagline: '均线多头 · 回踩不破',
    description: '顺势而为：上升结构中回踩均线或前高，缩量止跌再进场。',
    level: 2,
    allowShort: false,
    accent: 0xFF12B886,
  ),
  Strategy(
    id: 'reversal',
    name: '支撑反转',
    tagline: '关键位 · 企稳反转',
    description: '在前低或密集成交区观察止跌信号，右侧进场，错了就走。',
    level: 2,
    allowShort: false,
    accent: 0xFFB07BFF,
  ),
  Strategy(
    id: 'short',
    name: '做空特训',
    tagline: '跌破支撑 · 反抽无力',
    description: '双向练习：跌破关键位后开空，反抽不过压力位则持有。',
    level: 3,
    allowShort: true,
    accent: 0xFFFF4D5E,
  ),
];

Strategy strategyById(String id) =>
    kStrategies.firstWhere((e) => e.id == id, orElse: () => kStrategies.first);
