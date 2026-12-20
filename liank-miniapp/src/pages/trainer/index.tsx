import React, { useEffect, useRef, useState } from 'react'
import { View, Text } from '@tarojs/components'
import Taro from '@tarojs/taro'
import classnames from 'classnames'
import { useTraining } from '../../store/training'
import { useRecords } from '../../store/records'
import { instruments } from '../../data/klines'
import CandleChart from '../../components/CandleChart'
import TradePanel from '../../components/TradePanel'
import { fmtMoney, fmtPct } from '../../utils/format'
import styles from './index.module.scss'

export default function TrainerPage() {
  const { session, bars, result, start, next, buy, sell, settle, totalAsset } = useTraining()
  const addRecord = useRecords((s) => s.add)
  const [playing, setPlaying] = useState(false)
  const timerRef = useRef<any>(null)

  const stop = () => {
    if (timerRef.current) {
      clearInterval(timerRef.current)
      timerRef.current = null
    }
    setPlaying(false)
  }

  useEffect(() => () => {
    if (timerRef.current) clearInterval(timerRef.current)
  }, [])

  const play = () => {
    if (playing) {
      stop()
      return
    }
    setPlaying(true)
    timerRef.current = setInterval(() => {
      const s = useTraining.getState()
      if (!s.session || s.session.currentIdx >= s.session.endIdx) {
        stop()
        return
      }
      s.next()
    }, 700)
  }

  const toast = (msg: string) => Taro.showToast({ title: msg, icon: 'none', duration: 1600 })

  const onBuy = (f: number) => {
    const r = buy(f)
    toast(r.msg)
  }
  const onSell = (f: number) => {
    const r = sell(f)
    toast(r.msg)
  }

  const onSettle = () => {
    stop()
    const r = settle()
    if (r) {
      addRecord(r)
      Taro.navigateTo({ url: '/pages/review/index' })
    }
  }

  // ---------- 开始界面 ----------
  if (!session) {
    return (
      <View className={styles.page}>
        <View className={styles.hero}>
          <Text className={styles.heroTitle}>练K · K线训练营</Text>
          <Text className={styles.heroDesc}>随机抽取真实历史行情，K线一根根往前走，在不知道未来的情况下练习买卖与仓位。</Text>
        </View>
        <View className={styles.startCard}>
          <View className={styles.randomBtn} onClick={() => start()}>
            <Text className={styles.randomBtnText}>随机开始训练</Text>
          </View>
          <Text className={styles.pickLabel}>或指定标的开始</Text>
          <View className={styles.pickGrid}>
            {instruments.map((i) => (
              <View key={i.code} className={styles.pickItem} onClick={() => start(i.code)}>
                <Text className={styles.pickName}>{i.name}</Text>
                <Text className={styles.pickCode}>{i.code}</Text>
              </View>
            ))}
          </View>
          <View className={styles.rules}>
            <Text className={styles.rulesText}>规则：T+1 · 100股整手 · 佣金万2.5(最低5元) · 印花税卖出万5 · 初始资金 10 万元</Text>
          </View>
        </View>
      </View>
    )
  }

  // ---------- 训练界面 ----------
  const revealed = bars.slice(0, session.currentIdx + 1)
  const price = bars[session.currentIdx].close
  const total = totalAsset()
  const ret = ((total - session.initialCash) / session.initialCash) * 100
  const progress = session.currentIdx - session.startIdx + 1
  const totalBars = session.endIdx - session.startIdx + 1
  const atEnd = session.currentIdx >= session.endIdx

  return (
    <View className={styles.page}>
      <View className={styles.headCard}>
        <View className={styles.headTop}>
          <Text className={styles.instName}>{session.instrumentName}</Text>
          <Text className={styles.instCode}>{session.instrumentCode}</Text>
          <Text className={styles.progress}>{progress}/{totalBars}</Text>
        </View>
        <View className={styles.assetRow}>
          <View className={styles.assetCell}>
            <Text className={styles.assetLabel}>总资产</Text>
            <Text className={styles.assetValue}>{fmtMoney(total)}</Text>
          </View>
          <View className={styles.assetCell}>
            <Text className={styles.assetLabel}>收益率</Text>
            <Text className={ret >= 0 ? styles.retUp : styles.retDown}>{fmtPct(ret)}</Text>
          </View>
        </View>
        <View className={styles.progressBar}>
          <View className={styles.progressInner} style={{ width: `${(progress / totalBars) * 100}%` }} />
        </View>
      </View>

      <CandleChart bars={revealed} height={400} />

      <View className={styles.controlBar}>
        <View className={classnames(styles.ctrlBtn, styles.nextBtn)} onClick={() => { if (!atEnd) next() }}>
          <Text>下一根</Text>
        </View>
        <View className={classnames(styles.ctrlBtn, styles.playBtn)} onClick={play}>
          <Text>{playing ? '暂停' : '播放'}</Text>
        </View>
        <View className={classnames(styles.ctrlBtn, styles.settleBtn)} onClick={onSettle}>
          <Text>结算复盘</Text>
        </View>
      </View>

      <TradePanel
        cash={session.cash}
        shares={session.shares}
        avgCost={session.avgCost}
        price={price}
        onBuy={onBuy}
        onSell={onSell}
      />

      <View className={styles.newSession} onClick={() => { stop(); start() }}>
        <Text>换一组历史区间重新训练</Text>
      </View>
      {result && <View style={{ height: '20rpx' }} />}
    </View>
  )
}
