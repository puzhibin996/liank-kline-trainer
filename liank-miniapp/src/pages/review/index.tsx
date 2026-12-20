import React from 'react'
import { View, Text, ScrollView } from '@tarojs/components'
import Taro from '@tarojs/taro'
import { useTraining } from '../../store/training'
import StatCard from '../../components/StatCard'
import { fmtMoney, fmtPct, fmtPrice } from '../../utils/format'
import styles from './index.module.scss'

export default function ReviewPage() {
  const result = useTraining((s) => s.result)
  const start = useTraining((s) => s.start)
  const clearResult = useTraining((s) => s.clearResult)

  if (!result) {
    return (
      <View className={styles.empty}>
        <Text className={styles.emptyText}>暂无复盘数据，请先完成一次训练结算</Text>
        <View className={styles.primaryBtn} onClick={() => Taro.navigateBack()}>
          <Text>返回训练</Text>
        </View>
      </View>
    )
  }

  const sellCount = result.trades.filter((t) => t.side === 'sell').length
  const winRate = sellCount > 0 ? (result.winCount / sellCount) * 100 : 0

  const again = () => {
    clearResult()
    start()
    Taro.navigateBack()
  }

  return (
    <ScrollView scrollY className={styles.page}>
      <View className={styles.summaryCard}>
        <Text className={styles.summaryTitle}>{result.instrumentName} · 训练复盘</Text>
        <Text className={styles.summaryRange}>{result.startDate} ~ {result.endDate}</Text>
        <Text className={result.returnRate >= 0 ? styles.bigRetUp : styles.bigRetDown}>
          {fmtPct(result.returnRate)}
        </Text>
        <Text className={styles.summaryAsset}>最终资产 {fmtMoney(result.finalAsset)} 元</Text>
      </View>

      <View className={styles.statRow}>
        <StatCard label="初始资金" value={fmtMoney(result.initialCash)} />
        <StatCard label="盈亏金额" value={fmtMoney(result.finalAsset - result.initialCash)} tone={result.returnRate >= 0 ? 'up' : 'down'} />
      </View>
      <View className={styles.statRow}>
        <StatCard label="交易次数" value={`${result.tradeCount}`} tone="primary" />
        <StatCard label="卖出胜率" value={`${winRate.toFixed(0)}%`} tone="primary" />
        <StatCard label="最大回撤" value={`${result.maxDrawdown.toFixed(1)}%`} tone="down" />
      </View>

      <View className={styles.detailCard}>
        <Text className={styles.detailTitle}>交易明细（{result.tradeCount}）</Text>
        {result.trades.length === 0 && <Text className={styles.noTrade}>本次未交易</Text>}
        {result.trades.map((t) => (
          <View key={t.id} className={styles.tradeRow}>
            <View className={t.side === 'buy' ? styles.sideBuy : styles.sideSell}>
              <Text>{t.side === 'buy' ? '买' : '卖'}</Text>
            </View>
            <View className={styles.tradeInfo}>
              <Text className={styles.tradeDate}>{t.date}</Text>
              <Text className={styles.tradeMeta}>{t.shares}股 · 费用{t.fee.toFixed(2)}</Text>
            </View>
            <View className={styles.tradeRight}>
              <Text className={styles.tradePrice}>{fmtPrice(t.price)}</Text>
              <Text className={styles.tradeAmount}>{fmtMoney(t.amount)}</Text>
            </View>
          </View>
        ))}
      </View>

      <View className={styles.primaryBtn} onClick={again}>
        <Text>再来一组历史区间</Text>
      </View>
      <View style={{ height: '48rpx' }} />
    </ScrollView>
  )
}
