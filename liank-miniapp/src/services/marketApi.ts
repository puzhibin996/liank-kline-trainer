// 行情数据服务：优先拉取远端实时接口，失败自动降级到内置快照
import Taro from '@tarojs/taro'
import type { FlowRow, LeaderRow, SectorRow } from '../types'
import {
  sectors as snapSectors,
  flows as snapFlows,
  leaders as snapLeaders,
  asOf as snapAsOf,
  source as snapSource
} from '../data/marketSnapshot'

/**
 * 微信云开发环境 ID（可选覆盖）。
 * 留空时自动使用开发者工具里的默认环境，开通云开发即可生效，无需改代码。
 * 仅当账号下有多个环境、且云函数不在默认环境时才需要显式填写。
 */
export const CLOUD_ENV = ''

/** 自定义 HTTP 网关地址（备案域名），与云函数二选一；留空表示不启用 */
export const API_BASE = ''

/** 前端缓存：3 秒内重复进入页面不重复请求；交易时段内由页面定时强制刷新 */
const CACHE_MS = 3000

type CloudState = 'idle' | 'ok' | 'off'
let cloudState: CloudState = 'idle'

/**
 * 初始化微信云开发，返回云端是否可用。
 * 只初始化一次，可安全重复调用（页面渲染、请求前都会用到）。
 */
export function initCloud(): boolean {
  if (cloudState !== 'idle') return cloudState === 'ok'
  if (process.env.TARO_ENV !== 'weapp') {
    cloudState = 'off'
    return false
  }
  const cloud = (Taro as any).cloud
  if (!cloud || typeof cloud.init !== 'function') {
    cloudState = 'off'
    console.warn('[Cloud] 当前基础库不支持云开发')
    return false
  }
  try {
    cloud.init(CLOUD_ENV ? { env: CLOUD_ENV, traceUser: true } : { traceUser: true })
    cloudState = 'ok'
    console.log('[Cloud] 云开发已初始化', CLOUD_ENV || '默认环境')
    return true
  } catch (e) {
    cloudState = 'off'
    console.warn('[Cloud] 云开发初始化失败', e)
    return false
  }
}

/** 云端能力是否可用（是否已成功初始化云开发） */
export function cloudReady(): boolean {
  return initCloud()
}

export interface MarketPayload {
  asOf: string
  source: string
  /** 是否来自远端实时接口 */
  live: boolean
  /** 本次数据的拉取时间（毫秒） */
  fetchedAt: number
  sectors: SectorRow[]
  flows: FlowRow[]
  leaders: LeaderRow[]
}

let cache: { at: number; data: MarketPayload } | null = null

function snapshotPayload(): MarketPayload {
  return {
    asOf: snapAsOf,
    source: snapSource,
    live: false,
    fetchedAt: Date.now(),
    sectors: snapSectors,
    flows: snapFlows,
    leaders: snapLeaders
  }
}

export function getSnapshotPayload(): MarketPayload {
  return snapshotPayload()
}

function normalize(raw: any): MarketPayload | null {
  if (!raw || !Array.isArray(raw.sectors) || raw.sectors.length === 0) return null
  return {
    asOf: raw.asOf || '',
    source: raw.source || '远端行情接口',
    live: true,
    fetchedAt: Date.now(),
    sectors: raw.sectors as SectorRow[],
    flows: (raw.flows || []) as FlowRow[],
    leaders: (raw.leaders || []) as LeaderRow[]
  }
}

async function viaCloud(force: boolean): Promise<MarketPayload | null> {
  if (!initCloud()) return null
  try {
    const res: any = await Taro.cloud.callFunction({ name: 'market', data: { force } })
    const payload = res?.result?.data ?? res?.result
    const out = normalize(payload)
    if (out) console.log(`[Market] 云函数实时数据 ${out.asOf}`)
    return out
  } catch (e) {
    console.warn('[Market] 云函数调用失败，降级快照', e)
    return null
  }
}

async function viaHttp(force: boolean): Promise<MarketPayload | null> {
  if (!API_BASE) return null
  try {
    const res = await Taro.request({
      url: `${API_BASE}/api/market/overview${force ? '?force=1' : ''}`,
      timeout: 6000,
      header: { 'content-type': 'application/json' }
    })
    const out = normalize(res.data)
    if (out) console.log(`[Market] HTTP 实时数据 ${out.asOf}`)
    return out
  } catch (e) {
    console.warn('[Market] HTTP 接口失败，降级快照', e)
    return null
  }
}

/** 获取行情数据（带短缓存与降级）；force=true 时跳过本地缓存直连远端 */
export async function fetchMarket(force = false): Promise<MarketPayload> {
  const now = Date.now()
  if (!force && cache && now - cache.at < CACHE_MS) return cache.data

  const remote = (await viaCloud(force)) || (await viaHttp(force))
  const data = remote || snapshotPayload()
  cache = { at: now, data }
  return data
}

/** 数据新鲜度描述 */
export function freshnessText(p: MarketPayload): string {
  if (!p.live) return `静态快照 · ${p.asOf}`
  return `实时 · ${p.asOf}`
}
