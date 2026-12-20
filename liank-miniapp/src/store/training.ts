// K线训练回放引擎：随机抽取真实历史区间，逐根揭示，模拟买卖
import { create } from 'zustand'
import type { Bar, Instrument, Trade, TrainingResult } from '../types'
import { instruments } from '../data/klines'

const INITIAL_CASH = 100000
const WINDOW = 180 // 训练窗口长度（根）
const PRE_REVEAL = 60 // 开局先揭示的历史根数

function toBars(inst: Instrument): Bar[] {
  return inst.bars.map((b) => ({
    date: b[0],
    open: b[1],
    high: b[2],
    low: b[3],
    close: b[4],
    volume: b[5]
  }))
}

function uid(): string {
  return `${Date.now().toString(36)}${Math.floor(Math.random() * 1e6).toString(36)}`
}

interface TrainingState {
  session: {
    instrumentCode: string
    instrumentName: string
    startIdx: number
    endIdx: number
    currentIdx: number
    initialCash: number
    cash: number
    shares: number
    avgCost: number
    trades: Trade[]
  } | null
  bars: Bar[]
  lastBuyIdx: number
  equityCurve: number[]
  result: TrainingResult | null

  start: (code?: string) => void
  next: () => void
  buy: (fraction: number) => { ok: boolean; msg: string }
  sell: (fraction: number) => { ok: boolean; msg: string }
  settle: () => TrainingResult | null
  currentBar: () => Bar | null
  totalAsset: () => number
  clearResult: () => void
}

export const useTraining = create<TrainingState>((set, get) => {
  // 记录当前权益到曲线
  function pushEquity() {
    const s = get()
    if (!s.session) return
    set({ equityCurve: [...s.equityCurve, s.totalAsset()] })
  }

  return {
    session: null,
    bars: [],
    lastBuyIdx: -1,
    equityCurve: [],
    result: null,

    start: (code?: string) => {
      const pool = instruments
      const inst = code ? pool.find((i) => i.code === code) || pool[0] : pool[Math.floor(Math.random() * pool.length)]
      const bars = toBars(inst)
      const maxStart = bars.length - WINDOW - 1
      const startIdx = Math.max(0, Math.floor(Math.random() * (maxStart + 1)))
      const endIdx = startIdx + WINDOW - 1
      const currentIdx = startIdx + PRE_REVEAL - 1
      console.log(`[Training] start ${inst.name}(${inst.code}) startIdx=${startIdx} endIdx=${endIdx}`)
      set({
        bars,
        lastBuyIdx: -1,
        result: null,
        session: {
          instrumentCode: inst.code,
          instrumentName: inst.name,
          startIdx,
          endIdx,
          currentIdx,
          initialCash: INITIAL_CASH,
          cash: INITIAL_CASH,
          shares: 0,
          avgCost: 0,
          trades: []
        },
        equityCurve: [INITIAL_CASH]
      })
    },

    next: () => {
      const s = get()
      if (!s.session) return
      if (s.session.currentIdx >= s.session.endIdx) return
      set({ session: { ...s.session, currentIdx: s.session.currentIdx + 1 } })
      pushEquity()
    },

    buy: (fraction: number) => {
      const s = get()
      const sess = s.session
      if (!sess) return { ok: false, msg: '请先开始训练' }
      const price = s.bars[sess.currentIdx].close
      const budget = sess.cash * fraction
      const shares = Math.floor(budget / price / 100) * 100
      if (shares <= 0) return { ok: false, msg: '可用资金不足一手' }
      const amount = shares * price
      const fee = Math.max(amount * 0.00025, 5) + amount * 0.00001
      if (amount + fee > sess.cash) return { ok: false, msg: '资金不足以支付费用' }
      const newShares = sess.shares + shares
      const avgCost = (sess.avgCost * sess.shares + amount + fee) / newShares
      const trade: Trade = { id: uid(), side: 'buy', date: s.bars[sess.currentIdx].date, price, shares, amount, fee }
      set({
        session: {
          ...sess,
          cash: sess.cash - amount - fee,
          shares: newShares,
          avgCost,
          trades: [...sess.trades, trade]
        },
        lastBuyIdx: sess.currentIdx
      })
      console.log(`[Training] buy ${shares}股 @${price} fee=${fee.toFixed(2)}`)
      pushEquity()
      return { ok: true, msg: `买入 ${shares} 股 @ ${price.toFixed(2)}` }
    },

    sell: (fraction: number) => {
      const s = get()
      const sess = s.session
      if (!sess) return { ok: false, msg: '请先开始训练' }
      if (sess.shares <= 0) return { ok: false, msg: '当前无持仓' }
      if (sess.currentIdx === s.lastBuyIdx) return { ok: false, msg: 'T+1：当日买入不可卖出' }
      let shares = Math.floor((sess.shares * fraction) / 100) * 100
      if (fraction >= 1) shares = sess.shares
      if (shares <= 0) return { ok: false, msg: '卖出数量不足一手' }
      const price = s.bars[sess.currentIdx].close
      const amount = shares * price
      const fee = Math.max(amount * 0.00025, 5) + amount * 0.0005 + amount * 0.00001
      const trade: Trade = { id: uid(), side: 'sell', date: s.bars[sess.currentIdx].date, price, shares, amount, fee }
      set({
        session: {
          ...sess,
          cash: sess.cash + amount - fee,
          shares: sess.shares - shares,
          avgCost: sess.shares - shares === 0 ? 0 : sess.avgCost,
          trades: [...sess.trades, trade]
        }
      })
      console.log(`[Training] sell ${shares}股 @${price} fee=${fee.toFixed(2)}`)
      pushEquity()
      return { ok: true, msg: `卖出 ${shares} 股 @ ${price.toFixed(2)}` }
    },

    settle: () => {
      const s = get()
      const sess = s.session
      if (!sess) return null
      // 结算时按当前价一次性平仓
      let cash = sess.cash
      const trades = [...sess.trades]
      if (sess.shares > 0) {
        const price = s.bars[sess.currentIdx].close
        const amount = sess.shares * price
        const fee = Math.max(amount * 0.00025, 5) + amount * 0.0005 + amount * 0.00001
        cash = cash + amount - fee
        trades.push({ id: uid(), side: 'sell', date: s.bars[sess.currentIdx].date, price, shares: sess.shares, amount, fee })
      }
      const finalAsset = cash
      const returnRate = ((finalAsset - sess.initialCash) / sess.initialCash) * 100
      // 逐笔配对估算胜率：FIFO 计算每次卖出相对成本是否盈利（用副本，避免修改原 trades）
      let winCount = 0
      const buyQueue: { price: number; shares: number }[] = []
      for (const t of trades) {
        if (t.side === 'buy') buyQueue.push({ price: t.price, shares: t.shares })
        else {
          let cost = 0
          let remaining = t.shares
          while (remaining > 0 && buyQueue.length > 0) {
            const b = buyQueue[0]
            const use = Math.min(remaining, b.shares)
            cost += use * b.price
            b.shares -= use
            remaining -= use
            if (b.shares <= 0) buyQueue.shift()
          }
          if (t.shares > 0 && t.price * t.shares > cost) winCount++
        }
      }
      // 最大回撤
      const curve = [...s.equityCurve, finalAsset]
      let peak = curve[0]
      let maxDrawdown = 0
      for (const v of curve) {
        if (v > peak) peak = v
        const dd = peak > 0 ? ((peak - v) / peak) * 100 : 0
        if (dd > maxDrawdown) maxDrawdown = dd
      }
      const result: TrainingResult = {
        id: uid(),
        instrumentCode: sess.instrumentCode,
        instrumentName: sess.instrumentName,
        startDate: s.bars[sess.startIdx].date,
        endDate: s.bars[sess.currentIdx].date,
        initialCash: sess.initialCash,
        finalAsset,
        returnRate,
        tradeCount: trades.length,
        winCount,
        maxDrawdown,
        trades,
        finishedAt: new Date().toISOString()
      }
      console.log(`[Training] settle return=${returnRate.toFixed(2)}% trades=${trades.length}`)
      set({ result, equityCurve: curve })
      return result
    },

    currentBar: () => {
      const s = get()
      if (!s.session) return null
      return s.bars[s.session.currentIdx]
    },

    totalAsset: () => {
      const s = get()
      if (!s.session) return INITIAL_CASH
      const price = s.bars[s.session.currentIdx]?.close ?? 0
      return s.session.cash + s.session.shares * price
    },

    clearResult: () => set({ result: null })
  }
})
