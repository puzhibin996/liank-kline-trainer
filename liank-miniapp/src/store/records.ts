// 训练记录：本地优先 + 云端同步（跨设备）
import { create } from 'zustand'
import Taro from '@tarojs/taro'
import type { TrainingResult } from '../types'
import { listRecords, uploadRecord, clearCloudRecords } from '../services/recordsCloud'

const KEY = 'liank_training_records'
const PENDING = 'liank_pending_uploads'

function readPending(): string[] {
  try {
    const raw = Taro.getStorageSync(PENDING)
    return raw ? (JSON.parse(raw) as string[]) : []
  } catch (e) {
    return []
  }
}

function writePending(ids: string[]) {
  try {
    Taro.setStorageSync(PENDING, JSON.stringify(ids))
  } catch (e) {
    console.warn('[Records] 待同步队列写入失败', e)
  }
}

export type CloudState = 'idle' | 'syncing' | 'ok' | 'off'

interface RecordsState {
  results: TrainingResult[]
  loaded: boolean
  cloud: CloudState
  load: () => void
  add: (r: TrainingResult) => void
  clear: () => Promise<void>
  syncCloud: () => Promise<void>
}

function persist(results: TrainingResult[]) {
  try {
    Taro.setStorageSync(KEY, JSON.stringify(results))
  } catch (e) {
    console.error('[Records] 持久化失败', e)
  }
}

/** 按 id 去重合并，按完成时间倒序 */
function merge(local: TrainingResult[], remote: TrainingResult[]): TrainingResult[] {
  const map = new Map<string, TrainingResult>()
  remote.forEach((r) => map.set(r.id, r))
  local.forEach((r) => map.set(r.id, r))
  return Array.from(map.values()).sort((a, b) => (a.finishedAt < b.finishedAt ? 1 : -1))
}

export const useRecords = create<RecordsState>((set, get) => ({
  results: [],
  loaded: false,
  cloud: 'idle',

  load: () => {
    if (!get().loaded) {
      try {
        const raw = Taro.getStorageSync(KEY)
        const results = raw ? (JSON.parse(raw) as TrainingResult[]) : []
        set({ results, loaded: true })
        console.log(`[Records] 本地记录 ${results.length} 条`)
      } catch (e) {
        console.error('[Records] 读取失败', e)
        set({ results: [], loaded: true })
      }
    }
    get().syncCloud()
  },

  add: (r: TrainingResult) => {
    const results = [r, ...get().results]
    set({ results })
    persist(results)
    // 异步上云；失败则进入待同步队列，等下次云可用时补传
    uploadRecord(r).then((ok) => {
      if (!ok) {
        const pending = readPending()
        if (!pending.includes(r.id)) writePending([...pending, r.id])
      }
    })
  },

  clear: async () => {
    set({ results: [] })
    persist([])
    writePending([])
    await clearCloudRecords()
  },

  syncCloud: async () => {
    if (get().cloud === 'syncing') return
    set({ cloud: 'syncing' })
    const remote = await listRecords()
    if (!remote) {
      set({ cloud: 'off' })
      return
    }
    const merged = merge(get().results, remote)
    set({ results: merged, cloud: 'ok' })
    persist(merged)

    // 补传历史失败的记录
    const pending = readPending()
    if (pending.length > 0) {
      const remain: string[] = []
      for (const id of pending) {
        const rec = merged.find((x) => x.id === id)
        if (!rec) continue
        const ok = await uploadRecord(rec)
        if (!ok) remain.push(id)
      }
      writePending(remain)
      if (pending.length !== remain.length) {
        console.log(`[Records] 补传 ${pending.length - remain.length} 条云端记录`)
      }
    }
  }
}))

/** 汇总统计 */
export function summarize(results: TrainingResult[]) {
  const count = results.length
  if (count === 0) {
    return { count: 0, avgReturn: 0, winRate: 0, totalTrades: 0, bestReturn: 0 }
  }
  const avgReturn = results.reduce((s, r) => s + r.returnRate, 0) / count
  const totalTrades = results.reduce((s, r) => s + r.tradeCount, 0)
  const winTrades = results.reduce((s, r) => s + r.winCount, 0)
  const sellTrades = results.reduce((s, r) => s + r.trades.filter((t) => t.side === 'sell').length, 0)
  const bestReturn = Math.max(...results.map((r) => r.returnRate))
  return {
    count,
    avgReturn,
    winRate: sellTrades > 0 ? (winTrades / sellTrades) * 100 : 0,
    totalTrades,
    bestReturn
  }
}
