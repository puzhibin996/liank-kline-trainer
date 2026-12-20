import React, { useState } from 'react'
import { View, Text } from '@tarojs/components'
import classnames from 'classnames'
import { fmtMoney, fmtPrice } from '../../utils/format'
import styles from './index.module.scss'

interface Props {
  cash: number
  shares: number
  avgCost: number
  price: number
  onBuy: (fraction: number) => void
  onSell: (fraction: number) => void
}

const FRACTIONS = [
  { label: '1/4', value: 0.25 },
  { label: '1/3', value: 1 / 3 },
  { label: '1/2', value: 0.5 },
  { label: '全仓', value: 1 }
]

export default function TradePanel({ cash, shares, avgCost, price, onBuy, onSell }: Props) {
  const [fraction, setFraction] = useState(0.25)
  const pnl = shares > 0 ? (price - avgCost) * shares : 0
  const pnlPct = shares > 0 && avgCost > 0 ? ((price - avgCost) / avgCost) * 100 : 0

  return (
    <View className={styles.panel}>
      <View className={styles.row}>
        <View className={styles.cell}>
          <Text className={styles.label}>可用资金</Text>
          <Text className={styles.value}>{fmtMoney(cash)}</Text>
        </View>
        <View className={styles.cell}>
          <Text className={styles.label}>持仓</Text>
          <Text className={styles.value}>{shares}股</Text>
        </View>
        <View className={styles.cell}>
          <Text className={styles.label}>浮动盈亏</Text>
          <Text className={pnl >= 0 ? styles.pnlUp : styles.pnlDown}>
            {shares > 0 ? `${pnl >= 0 ? '+' : ''}${fmtMoney(pnl)} (${pnlPct.toFixed(1)}%)` : '--'}
          </Text>
        </View>
      </View>

      {shares > 0 && (
        <View className={styles.costRow}>
          <Text className={styles.costText}>成本价 {fmtPrice(avgCost)} · 现价 {fmtPrice(price)}</Text>
        </View>
      )}

      <View className={styles.fractionRow}>
        {FRACTIONS.map((f) => (
          <View
            key={f.label}
            className={classnames(styles.fractionChip, fraction === f.value && styles.fractionActive)}
            onClick={() => setFraction(f.value)}
          >
            <Text>{f.label}</Text>
          </View>
        ))}
      </View>

      <View className={styles.actionRow}>
        <View className={classnames(styles.actionBtn, styles.buyBtn)} onClick={() => onBuy(fraction)}>
          <Text>买入</Text>
        </View>
        <View className={classnames(styles.actionBtn, styles.sellBtn)} onClick={() => onSell(fraction)}>
          <Text>卖出</Text>
        </View>
      </View>
    </View>
  )
}
