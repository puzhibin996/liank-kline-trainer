import React, { useCallback, useEffect, useMemo, useState } from 'react'
import { View, Text, ScrollView } from '@tarojs/components'
import Taro, { useDidShow } from '@tarojs/taro'
import classnames from 'classnames'
import { fetchMarket, getSnapshotPayload, freshnessText } from '../../services/marketApi'
import type { MarketPayload } from '../../services/marketApi'
import { getAllQuotes } from '../../services/market'
import { shouldPoll, fmtClock } from '../../utils/marketTime'
import { fmtPrice, fmtPct, fmtVolume, fmtCompact } from '../../utils/format'
import styles from './index.module.scss'

const TABS = [
  { key: 'sector', text: '板块涨跌' },
  { key: 'flow', text: '资金流向' },
  { key: 'leader', text: '龙头走向' },
  { key: 'quote', text: '重点标的' }
]

/** 收盘价迷你趋势（柱状，红涨绿跌） */
function Spark({ values }: { values: number[] }) {
  if (!values.length) return null
  const max = Math.max(...values)
  const min = Math.min(...values)
  const range = max - min || 1
  const up = values[values.length - 1] >= values[0]
  return (
    <View className={styles.spark}>
      {values.map((v, i) => (
        <View
          key={i}
          className={styles.sparkBar}
          style={{
            height: `${10 + ((v - min) / range) * 90}%`,
            background: up ? '#f53f3f' : '#00b42a',
            opacity: 0.45 + (0.55 * (i + 1)) / values.length
          }}
        />
      ))}
    </View>
  )
}

/** 行情页：板块涨跌 / 资金流向 / 龙头走向 / 重点标的 */
export default function MarketPage() {
  const [tab, setTab] = useState('sector')
  const [data, setData] = useState<MarketPayload>(() => getSnapshotPayload())
  const [refreshing, setRefreshing] = useState(false)
  const quotes = useMemo(() => getAllQuotes(), [])
  const { sectors, flows, leaders } = data

  const load = useCallback(async (force: boolean) => {
    const d = await fetchMarket(force)
    setData(d)
  }, [])

  // 首次进入即强制拉取，保证看到的是最新数据
  useEffect(() => {
    load(true)
  }, [load])

  // 从其他页面切回行情页时再次强制刷新
  useDidShow(() => {
    load(true)
  })

  // 交易时段内每 15 秒自动刷新（盘后不再空轮询）
  useEffect(() => {
    const timer = setInterval(() => {
      if (shouldPoll()) load(true)
    }, 15000)
    return () => clearInterval(timer)
  }, [load])

  const onRefresh = async () => {
    if (refreshing) return
    setRefreshing(true)
    const d = await fetchMarket(true)
    setData(d)
    setRefreshing(false)
    Taro.showToast({
      title: d.live ? `已更新 · 市场时间 ${d.asOf}` : '未配置实时接口，使用快照',
      icon: 'none',
      duration: 1800
    })
  }

  const upCount = sectors.filter((s) => s.changePct > 0).length
  const downCount = sectors.filter((s) => s.changePct < 0).length
  const netFlow = flows.reduce((s, f) => s + f.mainNet, 0)

  return (
    <ScrollView scrollY className={styles.page}>
      {/* 概览 */}
      <View className={styles.overview}>
        <View className={styles.overviewHead}>
          <Text className={styles.overviewTitle}>全市场概览</Text>
          <View className={styles.ovRight}>
            <View className={data.live ? styles.liveTag : styles.snapTag}>
              <Text className={styles.liveTagText}>{data.live ? '实时' : '快照'}</Text>
            </View>
            <Text className={styles.overviewTime}>{data.asOf}</Text>
            <View className={styles.refreshBtn} onClick={onRefresh}>
              <Text className={styles.refreshText}>{refreshing ? '更新中' : '刷新'}</Text>
            </View>
          </View>
        </View>
        <View className={styles.overviewStats}>
          <View className={styles.ovCell}>
            <Text className={styles.ovLabel}>上涨板块</Text>
            <Text className={styles.ovUp}>{upCount}</Text>
          </View>
          <View className={styles.ovCell}>
            <Text className={styles.ovLabel}>下跌板块</Text>
            <Text className={styles.ovDown}>{downCount}</Text>
          </View>
          <View className={styles.ovCell}>
            <Text className={styles.ovLabel}>主力净流入</Text>
            <Text className={netFlow >= 0 ? styles.ovUp : styles.ovDown}>{fmtCompact(netFlow)}</Text>
          </View>
        </View>
        <Text className={styles.overviewSource}>
          数据源 {data.source} · {freshnessText(data)} · 拉取 {fmtClock(new Date(data.fetchedAt))}
        </Text>
      </View>

      {/* 分段切换 */}
      <ScrollView scrollX className={styles.tabBar}>
        {TABS.map((t) => (
          <View
            key={t.key}
            className={classnames(styles.tabChip, tab === t.key && styles.tabActive)}
            onClick={() => setTab(t.key)}
          >
            <Text>{t.text}</Text>
          </View>
        ))}
      </ScrollView>

      {/* 板块涨跌 */}
      {tab === 'sector' && (
        <View className={styles.list}>
          {sectors.map((s, i) => {
            const up = s.changePct >= 0
            return (
              <View key={s.code} className={styles.row}>
                <Text className={classnames(styles.rank, i < 3 && styles.rankTop)}>{i + 1}</Text>
                <View className={styles.rowMain}>
                  <View className={styles.rowTitleLine}>
                    <Text className={styles.rowName}>{s.name}</Text>
                    <Text className={styles.rowSub}>{s.count}家</Text>
                  </View>
                  <Text className={styles.rowMeta}>
                    成交 {fmtCompact(s.turnover)} · 领涨 {s.leaderName} {fmtPct(s.leaderPct)}
                  </Text>
                </View>
                <View className={up ? styles.pctUp : styles.pctDown}>
                  <Text className={styles.pctText}>{fmtPct(s.changePct)}</Text>
                </View>
              </View>
            )
          })}
        </View>
      )}

      {/* 资金流向 */}
      {tab === 'flow' && (
        <View className={styles.list}>
          {flows.map((f, i) => {
            const inflow = f.mainNet >= 0
            const barW = Math.min(100, Math.abs(f.mainNetPct) * 8)
            return (
              <View key={f.code} className={styles.row}>
                <Text className={classnames(styles.rank, i < 3 && styles.rankTop)}>{i + 1}</Text>
                <View className={styles.rowMain}>
                  <View className={styles.rowTitleLine}>
                    <Text className={styles.rowName}>{f.name}</Text>
                    <Text className={f.changePct >= 0 ? styles.subUp : styles.subDown}>{fmtPct(f.changePct)}</Text>
                  </View>
                  <View className={styles.flowTrack}>
                    <View
                      className={inflow ? styles.flowBarUp : styles.flowBarDown}
                      style={{ width: `${barW}%` }}
                    />
                  </View>
                  <Text className={styles.rowMeta}>
                    成交 {fmtCompact(f.turnover)} · 占比 {f.mainNetPct.toFixed(1)}%
                  </Text>
                </View>
                <View className={inflow ? styles.pctUp : styles.pctDown}>
                  <Text className={styles.pctText}>{fmtCompact(f.mainNet)}</Text>
                </View>
              </View>
            )
          })}
        </View>
      )}

      {/* 龙头走向 */}
      {tab === 'leader' && (
        <View className={styles.leaderList}>
          {leaders.map((l) => {
            const up = l.changePct >= 0
            return (
              <View key={l.code} className={styles.leaderCard}>
                <View className={styles.leaderHead}>
                  <View className={styles.leaderTag}>
                    <Text className={styles.leaderTagText}>{l.sectorName}</Text>
                  </View>
                  <Text className={styles.leaderName}>{l.name}</Text>
                  <Text className={styles.leaderCode}>{l.code}</Text>
                  <View className={up ? styles.pctUp : styles.pctDown}>
                    <Text className={styles.pctText}>{fmtPct(l.changePct)}</Text>
                  </View>
                </View>
                <View className={styles.leaderBody}>
                  <Spark values={l.kline} />
                  <View className={styles.leaderStats}>
                    <View className={styles.leaderStat}>
                      <Text className={styles.leaderStatLabel}>现价</Text>
                      <Text className={styles.leaderStatValue}>{fmtPrice(l.price)}</Text>
                    </View>
                    <View className={styles.leaderStat}>
                      <Text className={styles.leaderStatLabel}>主力净流入</Text>
                      <Text className={l.mainNet >= 0 ? styles.subUp : styles.subDown}>{fmtCompact(l.mainNet)}</Text>
                    </View>
                    <View className={styles.leaderStat}>
                      <Text className={styles.leaderStatLabel}>板块涨幅</Text>
                      <Text className={l.sectorPct >= 0 ? styles.subUp : styles.subDown}>{fmtPct(l.sectorPct)}</Text>
                    </View>
                  </View>
                </View>
                <Text className={styles.leaderFoot}>
                  近 {l.kline.length} 日收盘走势（{l.dates[0] || ''} ~ {l.dates[l.dates.length - 1] || ''}）
                </Text>
              </View>
            )
          })}
        </View>
      )}

      {/* 重点标的（内置真实日线） */}
      {tab === 'quote' && (
        <View className={styles.list}>
          {quotes.map((q) => {
            const itemUp = q.changePct >= 0
            return (
              <View key={q.code} className={styles.row}>
                <View className={styles.rowMain}>
                  <View className={styles.rowTitleLine}>
                    <Text className={styles.rowName}>{q.name}</Text>
                    <Text className={styles.rowSub}>{q.code}</Text>
                  </View>
                  <Text className={styles.rowMeta}>
                    开 {fmtPrice(q.open)} 高 {fmtPrice(q.high)} 低 {fmtPrice(q.low)} · 量 {fmtVolume(q.volume)}
                  </Text>
                </View>
                <View className={styles.quoteRight}>
                  <Text className={styles.quotePrice}>{fmtPrice(q.close)}</Text>
                  <Text className={itemUp ? styles.subUp : styles.subDown}>{fmtPct(q.changePct)}</Text>
                </View>
              </View>
            )
          })}
          <View className={styles.disclaimerBox}>
            <Text className={styles.disclaimer}>
              重点标的为内置真实历史日线（截至 {quotes[0]?.date}），用于训练；板块与资金流为 {data.asOf} 数据快照。
            </Text>
          </View>
        </View>
      )}

      <View style={{ height: '48rpx' }} />
    </ScrollView>
  )
}
