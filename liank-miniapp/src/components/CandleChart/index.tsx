import React, { useCallback, useEffect, useRef, useState } from 'react'
import { Canvas, View, Text } from '@tarojs/components'
import Taro from '@tarojs/taro'
import type { Bar } from '../../types'
import { fmtPrice, fmtVolume } from '../../utils/format'
import { drawChart, visibleRange, indexAtX } from './draw'
import styles from './index.module.scss'

interface Props {
  bars: Bar[]
  height?: number
  showBoll?: boolean
}

let seq = 0

// 深度查找内部真正的 <canvas>（Taro H5 的 Canvas 是自定义元素，真 canvas 可能在 shadowRoot）
function deepFindCanvas(root: any): HTMLCanvasElement | null {
  if (!root) return null
  if (root.tagName === 'CANVAS') return root as HTMLCanvasElement
  if (root.shadowRoot) {
    const c = deepFindCanvas(root.shadowRoot)
    if (c) return c
  }
  const children = root.children
  if (children) {
    for (let i = 0; i < children.length; i++) {
      const c = deepFindCanvas(children[i])
      if (c) return c
    }
  }
  return null
}

export default function CandleChart({ bars, height = 420, showBoll = false }: Props) {
  const idRef = useRef(`kline-${++seq}`)
  const wrapIdRef = useRef(`kline-wrap-${seq}`)
  const ctxRef = useRef<any>(null)
  const sizeRef = useRef({ width: 0, height: 0 })
  const [visibleCount, setVisibleCount] = useState(60)
  const [offset, setOffset] = useState(0)
  const [selected, setSelected] = useState<number | null>(null)

  const stateRef = useRef({ bars, visibleCount, offset, selected, showBoll })
  stateRef.current = { bars, visibleCount, offset, selected, showBoll }

  const redraw = useCallback(() => {
    const ctx = ctxRef.current
    if (!ctx) return
    const { width, height: h } = sizeRef.current
    if (!width || !h) return
    const s = stateRef.current
    drawChart(ctx, width, h, s.bars, {
      visibleCount: s.visibleCount,
      offset: s.offset,
      showBoll: s.showBoll,
      selected: s.selected
    })
  }, [])

  // 初始化 Canvas（H5 用 DOM 获取，小程序用 SelectorQuery）
  useEffect(() => {
    const setup = (canvas: any, w: number, h: number) => {
      if (!canvas || !w || !h) {
        console.error('[CandleChart] canvas 初始化参数无效', w, h)
        return
      }
      const ctx = canvas.getContext('2d')
      const dpr = Taro.getSystemInfoSync().pixelRatio || 2
      canvas.width = w * dpr
      canvas.height = h * dpr
      ctx.scale(dpr, dpr)
      ctxRef.current = ctx
      sizeRef.current = { width: w, height: h }
      redraw()
    }
    Taro.nextTick(() => {
      if (process.env.TARO_ENV === 'h5') {
        const wrap = document.getElementById(wrapIdRef.current)
        const canvasEl = deepFindCanvas(wrap)
        if (canvasEl) {
          const rect = canvasEl.getBoundingClientRect()
          setup(canvasEl, rect.width || canvasEl.clientWidth, rect.height || canvasEl.clientHeight)
        } else {
          console.error('[CandleChart] H5 未找到 canvas 元素')
        }
        return
      }
      Taro.createSelectorQuery()
        .select(`#${idRef.current}`)
        .fields({ node: true, size: true })
        .exec((res) => {
          if (res && res[0] && res[0].node) setup(res[0].node, res[0].width, res[0].height)
          else console.error('[CandleChart] 获取 canvas node 失败')
        })
    })
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  useEffect(() => {
    redraw()
  }, [bars, visibleCount, offset, selected, showBoll, redraw])

  const clamp = useCallback((vc: number, off: number) => {
    const len = stateRef.current.bars.length
    const v = Math.max(15, Math.min(len, vc))
    const maxOff = Math.max(0, len - v)
    return { v, o: Math.max(0, Math.min(maxOff, off)) }
  }, [])

  // 手势：单指平移 / 双指缩放 / 单击十字光标
  const touch = useRef({ x: 0, y: 0, dist: 0, moved: false, multi: false, startOffset: 0, startCount: 60 })

  const onTouchStart = (e: any) => {
    const t = e.touches
    if (t.length >= 2) {
      const dx = t[0].x - t[1].x
      const dy = t[0].y - t[1].y
      touch.current.multi = true
      touch.current.dist = Math.hypot(dx, dy)
      touch.current.startCount = visibleCount
    } else {
      touch.current.multi = false
      touch.current.x = t[0].x
      touch.current.y = t[0].y
      touch.current.moved = false
      touch.current.startOffset = offset
    }
  }

  const onTouchMove = (e: any) => {
    const t = e.touches
    if (t.length >= 2 && touch.current.multi) {
      const dx = t[0].x - t[1].x
      const dy = t[0].y - t[1].y
      const dist = Math.hypot(dx, dy)
      if (touch.current.dist > 0) {
        const ratio = touch.current.dist / dist // 捏合放大
        const { v, o } = clamp(Math.round(touch.current.startCount * ratio), offset)
        setVisibleCount(v)
        setOffset(o)
      }
      touch.current.moved = true
      return
    }
    const dx = t[0].x - touch.current.x
    if (Math.abs(dx) > 4) touch.current.moved = true
    const L = sizeRef.current.width
    const perSlot = (L - 54) / visibleCount
    const deltaSlots = Math.round(-dx / perSlot)
    const { o } = clamp(visibleCount, touch.current.startOffset + deltaSlots)
    setOffset(o)
  }

  const onTouchEnd = (e: any) => {
    if (!touch.current.moved && !touch.current.multi) {
      const t = e.changedTouches[0]
      const { visible } = visibleRange(bars, { visibleCount, offset, showBoll, selected })
      const idx = indexAtX(t.x, sizeRef.current.width, visible.length)
      setSelected(idx)
    }
    touch.current.multi = false
    touch.current.moved = false
  }

  const zoom = (dir: number) => {
    const { v, o } = clamp(visibleCount + dir * 10, offset)
    setVisibleCount(v)
    setOffset(o)
  }

  const { visible } = visibleRange(bars, { visibleCount, offset, showBoll, selected })
  const focus: Bar | null =
    selected !== null && visible[selected] ? visible[selected] : visible.length ? visible[visible.length - 1] : null
  const prev = visible.length >= 2 ? visible[visible.length - 2] : null
  const changePct = focus && prev ? ((focus.close - prev.close) / prev.close) * 100 : 0
  const upColor = focus && focus.close >= focus.open

  return (
    <View id={wrapIdRef.current} className={styles.chart}>
      {focus && (
        <View className={styles.infoBar}>
          <Text className={styles.infoDate}>{focus.date}</Text>
          <Text className={styles.infoItem}>开 {fmtPrice(focus.open)}</Text>
          <Text className={styles.infoItem}>高 {fmtPrice(focus.high)}</Text>
          <Text className={styles.infoItem}>低 {fmtPrice(focus.low)}</Text>
          <Text className={upColor ? styles.infoUp : styles.infoDown}>收 {fmtPrice(focus.close)}</Text>
          <Text className={upColor ? styles.infoUp : styles.infoDown}>
            {changePct >= 0 ? '+' : ''}{changePct.toFixed(2)}%
          </Text>
          <Text className={styles.infoItem}>量 {fmtVolume(focus.volume)}</Text>
        </View>
      )}
      <Canvas
        type="2d"
        id={idRef.current}
        className={styles.canvas}
        style={{ height: `${height}px` }}
        onTouchStart={onTouchStart}
        onTouchMove={onTouchMove}
        onTouchEnd={onTouchEnd}
      />
      <View className={styles.toolbar}>
        <View className={styles.toolBtn} onClick={() => zoom(-1)}><Text>＋放大</Text></View>
        <View className={styles.toolBtn} onClick={() => zoom(1)}><Text>－缩小</Text></View>
        <View className={styles.toolBtn} onClick={() => { setOffset(0); setSelected(null) }}><Text>最新</Text></View>
        <Text className={styles.toolHint}>单指拖动回看 · 双指缩放 · 点按看单根</Text>
      </View>
    </View>
  )
}
