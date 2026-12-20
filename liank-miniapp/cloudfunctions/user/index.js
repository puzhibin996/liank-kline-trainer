// 微信云函数：用户识别与资料管理
// openid 由微信侧注入（无需用户授权）；昵称头像由小程序端用户主动授权后写入。
const cloud = require('wx-server-sdk')

cloud.init({ env: cloud.DYNAMIC_CURRENT_ENV })
const db = cloud.database()
const COL = 'users'

async function getDoc(openid) {
  const r = await db.collection(COL).where({ _openid: openid }).limit(1).get()
  return r.data[0] || null
}

exports.main = async (event) => {
  const { OPENID } = cloud.getWXContext()
  if (!OPENID) return { ok: false, error: 'NO_OPENID' }

  const action = (event && event.action) || 'profile'

  try {
    if (action === 'profile') {
      let doc = await getDoc(OPENID)
      if (!doc) {
        // 首次访问自动建档
        await db.collection(COL).add({
          data: { nickname: '', avatar: '', createdAt: Date.now(), updatedAt: Date.now() }
        })
        doc = await getDoc(OPENID)
      }
      return {
        ok: true,
        data: {
          openid: OPENID,
          nickname: (doc && doc.nickname) || '',
          avatar: (doc && doc.avatar) || ''
        }
      }
    }

    if (action === 'save') {
      const patch = { updatedAt: Date.now() }
      if (typeof event.nickname === 'string') patch.nickname = event.nickname.slice(0, 30)
      if (typeof event.avatar === 'string') patch.avatar = event.avatar.slice(0, 512)
      const doc = await getDoc(OPENID)
      if (doc) {
        await db.collection(COL).doc(doc._id).update({ data: patch })
      } else {
        await db.collection(COL).add({ data: { ...patch, createdAt: Date.now() } })
      }
      return { ok: true }
    }

    return { ok: false, error: 'UNKNOWN_ACTION' }
  } catch (e) {
    console.error('[user] 执行失败', e)
    return { ok: false, error: String(e && e.message ? e.message : e) }
  }
}
