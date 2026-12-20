// 技术指标计算（基于已揭示的K线，不含未来数据）
import type { Bar } from '../types'

/** 简单移动平均，前 period-1 位为 null */
export function sma(values: number[], period: number): (number | null)[] {
  const out: (number | null)[] = new Array(values.length).fill(null)
  let sum = 0
  for (let i = 0; i < values.length; i++) {
    sum += values[i]
    if (i >= period) sum -= values[i - period]
    if (i >= period - 1) out[i] = sum / period
  }
  return out
}

/** 收盘价均线 */
export function ma(bars: Bar[], period: number): (number | null)[] {
  return sma(bars.map((b) => b.close), period)
}

export interface BollPoint {
  mid: number | null
  upper: number | null
  lower: number | null
}

/** 布林带 BOLL(period, mult) */
export function boll(bars: Bar[], period = 20, mult = 2): BollPoint[] {
  const closes = bars.map((b) => b.close)
  const mid = sma(closes, period)
  return closes.map((_, i) => {
    if (i < period - 1 || mid[i] === null) return { mid: null, upper: null, lower: null }
    const m = mid[i] as number
    let variance = 0
    for (let j = i - period + 1; j <= i; j++) {
      variance += (closes[j] - m) ** 2
    }
    const sd = Math.sqrt(variance / period)
    return { mid: m, upper: m + mult * sd, lower: m - mult * sd }
  })
}
