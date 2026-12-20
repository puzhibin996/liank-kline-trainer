// 云开发用户服务：openid 由云函数侧获取，昵称头像由用户主动授权后保存
import Taro from '@tarojs/taro'
import { cloudReady } from './marketApi'

export { cloudReady }

export interface WxUser {
  openid: string
  nickname: string
  avatar: string
}

/** 读取当前用户资料（首次调用会由云函数自动建档） */
export async function fetchProfile(): Promise<WxUser | null> {
  if (!cloudReady()) return null
  try {
    const res: any = await Taro.cloud.callFunction({ name: 'user', data: { action: 'profile' } })
    const r = res?.result
    if (!r?.ok) {
      console.warn('[Cloud] 获取用户资料失败', r?.error)
      return null
    }
    console.log('[Cloud] 用户已识别', String(r.data.openid).slice(0, 8) + '…')
    return r.data as WxUser
  } catch (e) {
    console.warn('[Cloud] 云函数 user 调用失败', e)
    return null
  }
}

/** 上传头像到云存储，返回 fileID（可直接用于 Image src） */
export async function uploadAvatar(filePath: string): Promise<string | null> {
  if (!cloudReady()) return null
  try {
    const ext = (filePath.split('.').pop() || 'png').toLowerCase()
    const res: any = await Taro.cloud.uploadFile({
      cloudPath: `avatars/${Date.now()}.${ext}`,
      filePath
    })
    console.log('[Cloud] 头像已上传', res.fileID)
    return res.fileID || null
  } catch (e) {
    console.warn('[Cloud] 头像上传失败', e)
    return null
  }
}

/** 保存昵称/头像 */export async function saveProfile(patch: Partial<Pick<WxUser, 'nickname' | 'avatar'>>): Promise<boolean> {
  if (!cloudReady()) return false
  try {
    const res: any = await Taro.cloud.callFunction({ name: 'user', data: { action: 'save', ...patch } })
    const ok = !!res?.result?.ok
    if (!ok) console.warn('[Cloud] 保存用户资料失败', res?.result?.error)
    return ok
  } catch (e) {
    console.warn('[Cloud] 保存用户资料异常', e)
    return false
  }
}
