// 纯绘制逻辑：在给定 ctx 上绘制K线、均线、成交量与参考线
import type { Bar } from '../../types'
import { ma, boll } from '../../utils/indicators'

const UP = '#f53f3f'
const DOWN = '#00b42a'
const GRID = '#eceef2'
const AXIS = '#86909c'
const MA_COLORS: Record<number, string> = { 5: '#f5a623', 10: '#9b59b6', 20: '#2b5aed' }

export interface DrawOptions {
  visibleCount: number
  offset: number
  showBoll: boolean
  selected: number | null // visible 内索引
}

export interface Layout {
  axisW: number
  timeH: number
  volH: number
  priceTop: number
  priceBottom: number
  plotW: number
}

export function computeLayout(w: number, h: number): Layout {
  const axisW = 48
  const timeH = 18
  const volH = Math.round(h * 0.16)
  const priceTop = 8
  const priceBottom = h - timeH - volH - 8
  const plotW = w - axisW - 6
  return { axisW, timeH, volH, priceTop, priceBottom, plotW }
}

/** 计算可见窗口 */
export function visibleRange(bars: Bar[], opt: DrawOptions): { start: number; end: number; visible: Bar[] } {
  const end = Math.max(0, bars.length - opt.offset)
  const start = Math.max(0, end - opt.visibleCount)
  return { start, end, visible: bars.slice(start, end) }
}

export function drawChart(
  ctx: any,
  w: number,
  h: number,
  bars: Bar[],
  opt: DrawOptions
) {
  ctx.clearRect(0, 0, w, h)
  ctx.fillStyle = '#ffffff'
  ctx.fillRect(0, 0, w, h)
  const { visible } = visibleRange(bars, opt)
  if (visible.length === 0) return
  const L = computeLayout(w, h)
  const priceH = L.priceBottom - L.priceTop
  const n = visible.length
  const slotW = L.plotW / n
  const bodyW = Math.max(1.5, slotW * 0.62)

  // 价格范围（含均线/布林，留 5% 边距）
  let maxP = -Infinity
  let minP = Infinity
  visible.forEach((b) => {
    if (b.high > maxP) maxP = b.high
    if (b.low < minP) minP = b.low
  })
  const pad = (maxP - minP) * 0.06 || 1
  maxP += pad
  minP -= pad
  const x = (i: number) => 6 + slotW * (i + 0.5)
  const y = (p: number) => L.priceTop + ((maxP - p) / (maxP - minP)) * priceH

  // 网格与价格刻度
  ctx.strokeStyle = GRID
  ctx.fillStyle = AXIS
  ctx.lineWidth = 1
  ctx.font = '10px sans-serif'
  ctx.textAlign = 'left'
  ctx.textBaseline = 'middle'
  const ticks = 4
  for (let i = 0; i <= ticks; i++) {
    const p = minP + ((maxP - minP) * i) / ticks
    const yy = y(p)
    ctx.beginPath()
    ctx.moveTo(6, yy)
    ctx.lineTo(6 + L.plotW, yy)
    ctx.stroke()
    ctx.fillText(p.toFixed(2), 6 + L.plotW + 4, yy)
  }

  // 均线
  const maPeriods = [5, 10, 20]
  const maData = maPeriods.map((p) => ma(visible, p))
  maData.forEach((series, idx) => {
    ctx.strokeStyle = MA_COLORS[maPeriods[idx]]
    ctx.lineWidth = 1.2
    ctx.beginPath()
    let started = false
    series.forEach((v, i) => {
      if (v === null) return
      const px = x(i)
      const py = y(v)
      if (!started) {
        ctx.moveTo(px, py)
        started = true
      } else ctx.lineTo(px, py)
    })
    ctx.stroke()
  })

  // 布林带
  if (opt.showBoll) {
    const b = boll(visible)
    const drawLine = (key: 'upper' | 'lower', color: string) => {
      ctx.strokeStyle = color
      ctx.lineWidth = 1
      ctx.beginPath()
      let started = false
      b.forEach((pt, i) => {
        const v = pt[key]
        if (v === null) return
        const px = x(i)
        const py = y(v)
        if (!started) {
          ctx.moveTo(px, py)
          started = true
        } else ctx.lineTo(px, py)
      })
      ctx.stroke()
    }
    drawLine('upper', 'rgba(245,63,63,0.5)')
    drawLine('lower', 'rgba(0,180,42,0.5)')
  }

  // 蜡烛
  visible.forEach((b, i) => {
    const up = b.close >= b.open
    const color = up ? UP : DOWN
    ctx.strokeStyle = color
    ctx.fillStyle = color
    ctx.lineWidth = 1
    const cx = x(i)
    // 影线
    ctx.beginPath()
    ctx.moveTo(cx, y(b.high))
    ctx.lineTo(cx, y(b.low))
    ctx.stroke()
    // 实体
    const yo = y(b.open)
    const yc = y(b.close)
    const top = Math.min(yo, yc)
    const hBody = Math.max(1, Math.abs(yc - yo))
    ctx.fillRect(cx - bodyW / 2, top, bodyW, hBody)
  })

  // 最新价虚线
  const lastBar = visible[n - 1]
  ctx.strokeStyle = lastBar.close >= lastBar.open ? UP : DOWN
  ctx.setLineDash([4, 3])
  ctx.beginPath()
  ctx.moveTo(6, y(lastBar.close))
  ctx.lineTo(6 + L.plotW, y(lastBar.close))
  ctx.stroke()
  ctx.setLineDash([])

  // 成交量
  const volTop = L.priceBottom + 8
  let maxV = 0
  visible.forEach((b) => {
    if (b.volume > maxV) maxV = b.volume
  })
  visible.forEach((b, i) => {
    const up = b.close >= b.open
    ctx.fillStyle = up ? 'rgba(245,63,63,0.6)' : 'rgba(0,180,42,0.6)'
    const vh = maxV > 0 ? (b.volume / maxV) * L.volH : 0
    ctx.fillRect(x(i) - bodyW / 2, volTop + (L.volH - vh), bodyW, vh)
  })

  // 时间刻度（首/中/尾）
  ctx.fillStyle = AXIS
  ctx.font = '10px sans-serif'
  ctx.textBaseline = 'top'
  const timeY = h - L.timeH + 3
  const short = (s: string) => s.slice(5).replace('-', '/')
  ctx.textAlign = 'left'
  ctx.fillText(short(visible[0].date), 6, timeY)
  ctx.textAlign = 'center'
  ctx.fillText(short(visible[Math.floor(n / 2)].date), x(Math.floor(n / 2)), timeY)
  ctx.textAlign = 'right'
  ctx.fillText(short(visible[n - 1].date), 6 + L.plotW, timeY)

  // 十字光标竖线
  if (opt.selected !== null && opt.selected >= 0 && opt.selected < n) {
    const cx = x(opt.selected)
    ctx.strokeStyle = '#2b5aed'
    ctx.lineWidth = 1
    ctx.setLineDash([3, 3])
    ctx.beginPath()
    ctx.moveTo(cx, L.priceTop)
    ctx.lineTo(cx, volTop + L.volH)
    ctx.stroke()
    ctx.setLineDash([])
  }
}

/** 根据触摸x坐标求 visible 内索引 */
export function indexAtX(px: number, w: number, count: number): number {
  const L = computeLayout(w, 0)
  const slotW = L.plotW / count
  const i = Math.floor((px - 6) / slotW)
  return Math.max(0, Math.min(count - 1, i))
}
