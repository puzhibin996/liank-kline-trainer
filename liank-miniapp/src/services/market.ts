// 行情服务：基于内置真实历史日线生成最新报价与迷你K线
// 说明：小程序端网络请求需配置合法域名，首版直接读取内置真实数据（截至 2026-12-10）。
// 如需接入实时行情，可在此追加 Taro.request 调用并保留本文件作为离线回退。
import type { Bar, RawBar } from '../types'
import { instruments } from '../data/klines'

export interface Quote {
  code: string
  name: string
  date: string
  open: number
  high: number
  low: number
  close: number
  volume: number
  change: number
  changePct: number
}

function toBar(raw: RawBar): Bar {
  return {
    date: raw[0],
    open: raw[1],
    high: raw[2],
    low: raw[3],
    close: raw[4],
    volume: raw[5]
  }
}

/** 单标的最新报价 */
export function getQuote(code: string): Quote | null {
  const inst = instruments.find((i) => i.code === code)
  if (!inst || inst.bars.length < 2) return null
  const last = toBar(inst.bars[inst.bars.length - 1])
  const prev = toBar(inst.bars[inst.bars.length - 2])
  const change = last.close - prev.close
  return {
    code: inst.code,
    name: inst.name,
    date: last.date,
    open: last.open,
    high: last.high,
    low: last.low,
    close: last.close,
    volume: last.volume,
    change,
    changePct: (change / prev.close) * 100
  }
}

/** 全部标的最新报价 */
export function getAllQuotes(): Quote[] {
  return instruments.map((i) => getQuote(i.code)!).filter(Boolean)
}

/** 最近 n 根K线（真实历史） */
export function getRecentBars(code: string, n = 6): Bar[] {
  const inst = instruments.find((i) => i.code === code)
  if (!inst) return []
  return inst.bars.slice(-n).map(toBar)
}

/** 标的名称映射 */
export function getInstrumentName(code: string): string {
  return instruments.find((i) => i.code === code)?.name ?? code
}
