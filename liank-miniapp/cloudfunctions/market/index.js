// 微信云函数：行情聚合（板块涨跌 / 资金流向 / 龙头走向）
// 说明：小程序端不能直连第三方域名，需由云函数代理请求后返回统一结构。
// 数据源：新浪财经行业板块与个股资金流、腾讯证券实时报价与日K。
const https = require('https')

const UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/120.0 Safari/537.36'
const CACHE_MS = 3000
let cache = { at: 0, data: null }

function httpGet(url, referer) {
  return new Promise((resolve, reject) => {
    const req = https.get(url, {
      headers: { 'User-Agent': UA, Referer: referer || 'https://finance.sina.com.cn/' },
      timeout: 8000
    }, (res) => {
      const chunks = []
      res.on('data', (c) => chunks.push(c))
      res.on('end', () => resolve(Buffer.concat(chunks)))
    })
    req.on('timeout', () => { req.destroy(new Error('timeout')) })
    req.on('error', reject)
  })
}

// Node 官方构建自带完整 ICU，可直接解码 GBK
function decodeGbk(buf) {
  try {
    return new TextDecoder('gbk').decode(buf)
  } catch (e) {
    return buf.toString('utf8')
  }
}

async function getText(url, referer, gbk) {
  const buf = await httpGet(url, referer)
  return gbk ? decodeGbk(buf) : buf.toString('utf8')
}

const num = (v) => {
  const n = parseFloat(v)
  return Number.isFinite(n) ? n : 0
}

function fmt2(v) {
  return Math.round(num(v) * 100) / 100
}

// ---------- 板块 ----------
async function fetchSectors() {
  const txt = await getText('https://vip.stock.finance.sina.com.cn/q/view/newSinaHy.php', null, true)
  const m = txt.match(/=\s*(\{[\s\S]*\})\s*;?\s*$/)
  if (!m) return []
  const raw = JSON.parse(m[1])
  const rows = []
  Object.keys(raw).forEach((k) => {
    const f = String(raw[k]).split(',')
    if (f.length < 13) return
    rows.push({
      code: f[0],
      name: f[1],
      count: Math.round(num(f[2])),
      changePct: fmt2(f[5]),
      turnover: Math.round(num(f[7])),
      leaderCode: f[8],
      leaderName: f[12],
      leaderPct: fmt2(f[9])
    })
  })
  rows.sort((a, b) => b.changePct - a.changePct)
  return rows
}

// ---------- 报价 ----------
async function fetchQuotes(codes) {
  const out = {}
  for (let i = 0; i < codes.length; i += 20) {
    const batch = codes.slice(i, i + 20)
    const txt = await getText('https://qt.gtimg.cn/q=' + batch.join(','), 'https://gu.qq.com/', true)
    txt.split(';').forEach((line) => {
      const s = line.trim()
      if (!s.startsWith('v_')) return
      const code = s.slice(2, s.indexOf('='))
      const f = s.slice(s.indexOf('=') + 1).trim().replace(/^"|"$/g, '').split('~')
      if (f.length < 40) return
      out[code] = {
        code,
        name: f[1],
        price: num(f[3]),
        changePct: fmt2(f[32]),
        turnover: num(f[37]) * 1e4,
        ts: f[30] || ''
      }
    })
  }
  return out
}

// ---------- 资金流 ----------
async function fetchFlow(code) {
  try {
    const txt = await getText(
      'https://vip.stock.finance.sina.com.cn/quotes_service/api/json_v2.php/MoneyFlow.ssi_ssfx_flzjtj?daima=' + code
    )
    const d = JSON.parse(txt)
    const r0 = num(d.r0_in) - num(d.r0_out)
    const r1 = num(d.r1_in) - num(d.r1_out)
    const total = num(d.r0) + num(d.r1) + num(d.r2) + num(d.r3)
    const main = r0 + r1
    return { mainNet: Math.round(main), mainNetPct: total > 0 ? fmt2((main / total) * 100) : 0 }
  } catch (e) {
    return null
  }
}

// ---------- 日K ----------
async function fetchKline(code, days) {
  try {
    const txt = await getText(
      `https://web.ifzq.gtimg.cn/appstock/app/fqkline/get?param=${code},day,,,${days},qfq`,
      'https://gu.qq.com/'
    )
    const d = JSON.parse(txt)
    const node = d.data[code]
    const arr = node.qfqday || node.day || []
    return arr.map((r) => ({ date: r[0], close: num(r[2]) }))
  } catch (e) {
    return []
  }
}

exports.main = async (event) => {
  const force = !!(event && event.force)
  if (!force && cache.data && Date.now() - cache.at < CACHE_MS) {
    return { ok: true, cached: true, data: cache.data }
  }

  try {
    const sectors = await fetchSectors()
    const top = sectors.slice(0, 12)
    const own = ['sz000001', 'sz000858', 'sz002594', 'sz300750', 'sh600519', 'sh601318']
    const leaderCodes = []
    top.forEach((s) => {
      if (s.leaderCode && leaderCodes.indexOf(s.leaderCode) < 0) leaderCodes.push(s.leaderCode)
    })
    const allCodes = own.concat(leaderCodes.filter((c) => own.indexOf(c) < 0))

    const quotes = await fetchQuotes(allCodes)

    const flowResults = await Promise.all(allCodes.map((c) => fetchFlow(c)))
    const flows = []
    allCodes.forEach((c, i) => {
      const q = quotes[c]
      const fl = flowResults[i]
      if (!q || !fl) return
      flows.push({
        code: c,
        name: q.name,
        price: fmt2(q.price),
        changePct: q.changePct,
        turnover: Math.round(q.turnover),
        mainNet: fl.mainNet,
        mainNetPct: fl.mainNetPct
      })
    })
    flows.sort((a, b) => b.mainNet - a.mainNet)

    const klines = await Promise.all(top.map((s) => fetchKline(s.leaderCode, 20)))
    const leaders = []
    top.forEach((s, i) => {
      const kl = klines[i]
      if (!kl || kl.length === 0) return
      const fl = flows.find((f) => f.code === s.leaderCode)
      leaders.push({
        code: s.leaderCode,
        name: s.leaderName,
        sectorName: s.name,
        sectorPct: s.changePct,
        changePct: s.leaderPct,
        price: fmt2(s.leaderPrice || (quotes[s.leaderCode] || {}).price || 0),
        mainNet: fl ? fl.mainNet : 0,
        kline: kl.map((k) => fmt2(k.close)),
        dates: kl.map((k) => k.date.slice(5).replace('-', '/'))
      })
    })

    // 数据时间取指数报价时间戳
    let asOf = new Date().toISOString().slice(0, 16).replace('T', ' ')
    try {
      const idx = await fetchQuotes(['sh000001'])
      const ts = (idx.sh000001 || {}).ts
      if (ts && ts.length >= 14) {
        asOf = `${ts.slice(0, 4)}-${ts.slice(4, 6)}-${ts.slice(6, 8)} ${ts.slice(8, 10)}:${ts.slice(10, 12)}`
      }
    } catch (e) {}

    const data = {
      asOf,
      source: '新浪财经 / 腾讯证券',
      live: true,
      fetchedAt: Date.now(),
      sectors,
      flows,
      leaders
    }
    cache = { at: Date.now(), data }
    return { ok: true, cached: false, data }
  } catch (e) {
    console.error('[market] 聚合失败', e)
    return { ok: false, error: String(e && e.message ? e.message : e) }
  }
}
