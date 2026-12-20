// 训练记录云端同步：依赖云数据库集合 training_records（权限：仅创建者可读写）
import Taro from '@tarojs/taro'
import type { TrainingResult } from '../types'
import { cloudReady } from './cloud'

const COL = 'training_records'

/** 上传一条训练记录 */
export async function uploadRecord(r: TrainingResult): Promise<boolean> {
  if (!cloudReady()) return false
  try {
    const db = Taro.cloud.database()
    await db.collection(COL).add({ data: { ...r, createdAt: Date.now() } })
    console.log('[Cloud] 训练记录已上传', r.id)
    return true
  } catch (e) {
    console.warn('[Cloud] 训练记录上传失败', e)
    return false
  }
}

/** 拉取最近的训练记录（仅本人） */
export async function listRecords(limit = 60): Promise<TrainingResult[] | null> {
  if (!cloudReady()) return null
  try {
    const db = Taro.cloud.database()
    const res: any = await db.collection(COL).orderBy('finishedAt', 'desc').limit(limit).get()
    const rows = (res.data || []).map((d: any) => {
      const { _id, _openid, createdAt, ...rest } = d
      return rest as TrainingResult
    })
    console.log(`[Cloud] 云端记录 ${rows.length} 条`)
    return rows
  } catch (e) {
    console.warn('[Cloud] 拉取云端记录失败', e)
    return null
  }
}

/** 清空本人云端记录 */
export async function clearCloudRecords(): Promise<boolean> {
  if (!cloudReady()) return false
  try {
    const db = Taro.cloud.database()
    const res: any = await db.collection(COL).limit(100).get()
    const rows = res.data || []
    await Promise.all(rows.map((d: any) => db.collection(COL).doc(d._id).remove()))
    console.log(`[Cloud] 已清空云端记录 ${rows.length} 条`)
    return true
  } catch (e) {
    console.warn('[Cloud] 清空云端记录失败', e)
    return false
  }
}
