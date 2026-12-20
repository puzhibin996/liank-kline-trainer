import React from 'react'
import { View, Text } from '@tarojs/components'
import classnames from 'classnames'
import styles from './index.module.scss'

interface Props {
  label: string
  value: string
  tone?: 'up' | 'down' | 'primary' | 'default'
}

export default function StatCard({ label, value, tone = 'default' }: Props) {
  return (
    <View className={styles.card}>
      <Text className={styles.label}>{label}</Text>
      <Text className={classnames(styles.value, styles[tone])}>{value}</Text>
    </View>
  )
}
