import React, { useMemo, useState } from 'react'
import { View, Text, ScrollView } from '@tarojs/components'
import Taro from '@tarojs/taro'
import classnames from 'classnames'
import { getNews } from '../../data/news'
import type { NewsItem } from '../../types'
import styles from './index.module.scss'

const FILTERS = ['全部', '重要', 'A股', '宏观', '海外']

export default function ForumPage() {
  const [filter, setFilter] = useState('全部')
  const [expanded, setExpanded] = useState<Record<string, boolean>>({})
  const [news, setNews] = useState<NewsItem[]>(() => getNews())

  const list = useMemo(() => {
    if (filter === '全部') return news
    if (filter === '重要') return news.filter((n) => n.important)
    return news.filter((n) => n.tags.includes(filter))
  }, [news, filter])

  const refresh = () => {
    setNews(getNews())
    Taro.showToast({ title: '已更新快讯', icon: 'none', duration: 1200 })
  }

  const toggle = (id: string) => setExpanded((p) => ({ ...p, [id]: !p[id] }))

  return (
    <View className={styles.page}>
      <View className={styles.filterBar}>
        <ScrollView scrollX className={styles.filterScroll}>
          {FILTERS.map((f) => (
            <View key={f} className={classnames(styles.filterChip, filter === f && styles.filterActive)} onClick={() => setFilter(f)}>
              <Text>{f}</Text>
            </View>
          ))}
        </ScrollView>
        <View className={styles.refreshBtn} onClick={refresh}>
          <Text>刷新</Text>
        </View>
      </View>

      <ScrollView scrollY className={styles.list}>
        {list.length === 0 && <Text className={styles.empty}>该分类下暂无快讯</Text>}
        {list.map((n) => (
          <View key={n.id} className={styles.card} onClick={() => toggle(n.id)}>
            <View className={styles.cardHead}>
              <Text className={styles.time}>{n.time.slice(5)}</Text>
              {n.important && (
                <View className={styles.importantTag}><Text>重要</Text></View>
              )}
            </View>
            <Text className={styles.title}>{n.title}</Text>
            <Text className={classnames(styles.content, expanded[n.id] && styles.contentOpen)}>{n.content}</Text>
            <View className={styles.cardFoot}>
              <View className={styles.tags}>
                {n.tags.map((t) => (
                  <View key={t} className={styles.tag}><Text>{t}</Text></View>
                ))}
              </View>
              <Text className={styles.expandHint}>{expanded[n.id] ? '收起' : '展开'}</Text>
            </View>
          </View>
        ))}
        <Text className={styles.disclaimer}>演示快讯数据 · 正式版接入金十/东方财富/新浪实时聚合</Text>
        <View style={{ height: '48rpx' }} />
      </ScrollView>
    </View>
  )
}
