// 全局类型定义

/** 原始K线元组：[日期, 开, 高, 低, 收, 成交量(股)] */
export type RawBar = [string, number, number, number, number, number]

/** 解析后的K线 */
export interface Bar {
  date: string
  open: number
  high: number
  low: number
  close: number
  volume: number
}

/** 标的（含完整历史日线） */
export interface Instrument {
  code: string
  name: string
  bars: RawBar[]
}

/** 交易方向 */
export type TradeSide = 'buy' | 'sell'

/** 一笔成交记录 */
export interface Trade {
  id: string
  side: TradeSide
  date: string
  price: number
  shares: number
  amount: number
  fee: number
}

/** 训练会话状态 */
export interface TrainingSession {
  instrumentCode: string
  instrumentName: string
  /** 训练窗口在整个历史中的起始下标 */
  startIdx: number
  /** 训练窗口结束下标（含） */
  endIdx: number
  /** 当前已揭示到的下标 */
  currentIdx: number
  initialCash: number
  cash: number
  shares: number
  avgCost: number
  trades: Trade[]
}

/** 训练结果快照（用于复盘与记录） */
export interface TrainingResult {
  id: string
  instrumentCode: string
  instrumentName: string
  startDate: string
  endDate: string
  initialCash: number
  finalAsset: number
  returnRate: number
  tradeCount: number
  winCount: number
  maxDrawdown: number
  trades: Trade[]
  finishedAt: string
}

/** 热点新闻 */
export interface NewsItem {
  id: string
  time: string
  title: string
  content: string
  important: boolean
  tags: string[]
}

/** 板块行情（新浪行业板块） */
export interface SectorRow {
  code: string
  name: string
  count: number
  changePct: number
  turnover: number
  leaderCode: string
  leaderName: string
  leaderPct: number
}

/** 个股资金流（主力净流入） */
export interface FlowRow {
  code: string
  name: string
  price: number
  changePct: number
  turnover: number
  mainNet: number
  mainNetPct: number
}

/** 板块龙头及其近期收盘走势 */
export interface LeaderRow {
  code: string
  name: string
  sectorName: string
  sectorPct: number
  changePct: number
  price: number
  mainNet: number
  kline: number[]
  dates: string[]
}
