import React, { useEffect, useState } from 'react'
import { View, Text, ScrollView, Button, Input } from '@tarojs/components'
import Taro from '@tarojs/taro'
import { useRecords, summarize } from '../../store/records'
import { cloudReady, fetchProfile, saveProfile, uploadAvatar } from '../../services/cloud'
import type { WxUser } from '../../services/cloud'
import StatCard from '../../components/StatCard'
import { fmtPct, fmtMoney } from '../../utils/format'
import styles from './index.module.scss'

const CLOUD_LABEL: Record<string, string> = {
  idle: '未同步',
  syncing: '同步中',
  ok: '已云同步',
  off: '仅本地'
}

export default function ProfilePage() {
  const { results, load, clear, cloud } = useRecords()
  const [user, setUser] = useState<WxUser | null>(null)
  const [nick, setNick] = useState('')
  const [cloudFailed, setCloudFailed] = useState(false)
  /** 云开发是否已初始化成功（小程序端 + 基础库支持） */
  const cloudOn = cloudReady()

  useEffect(() => {
    load()
  }, [load])

  useEffect(() => {
    if (!cloudOn) return
    fetchProfile().then((u) => {
      if (u) {
        setUser(u)
        setNick(u.nickname)
      } else {
        setCloudFailed(true)
      }
    })
  }, [cloudOn])

  const stats = summarize(results)

  const onChooseAvatar = async (e: any) => {
    const tmp = e?.detail?.avatarUrl
    if (!tmp) return
    Taro.showLoading({ title: '上传头像' })
    const fileID = await uploadAvatar(tmp)
    if (!fileID) {
      Taro.hideLoading()
      Taro.showToast({ title: '头像上传失败', icon: 'none' })
      return
    }
    const ok = await saveProfile({ avatar: fileID })
    Taro.hideLoading()
    Taro.showToast({ title: ok ? '头像已保存' : '保存失败', icon: 'none' })
    if (ok) setUser((p) => (p ? { ...p, avatar: fileID } : p))
  }

  const onNickBlur = async (e: any) => {
    const v = (e?.detail?.value || '').trim()
    if (!v || v === user?.nickname) return
    const ok = await saveProfile({ nickname: v })
    if (ok) {
      setUser((p) => (p ? { ...p, nickname: v } : p))
      Taro.showToast({ title: '昵称已保存', icon: 'none' })
    }
  }

  const onClear = () => {
    Taro.showModal({
      title: '清空记录',
      content: '将同时删除云端与本地训练记录，操作不可恢复。',
      confirmColor: '#f53f3f',
      success: async (res) => {
        if (!res.confirm) return
        await clear()
        Taro.showToast({ title: '已清空', icon: 'none' })
      }
    })
  }

  return (
    <ScrollView scrollY className={styles.page}>
      <View className={styles.userCard}>
        {cloudReady() ? (
          <Button className={styles.avatarBtn} openType="chooseAvatar" onChooseAvatar={onChooseAvatar}>
            {user?.avatar ? (
              <View
                className={styles.avatarImg}
                style={{ backgroundImage: `url("${user.avatar}")` }}
              />
            ) : (
              <Text className={styles.avatarPlus}>+</Text>
            )}
          </Button>
        ) : (
          <View className={styles.avatar}><Text className={styles.avatarText}>K</Text></View>
        )}

        <View className={styles.userInfo}>
          {cloudOn ? (
            <Input
              className={styles.nickInput}
              type="nickname"
              value={nick}
              placeholder="点击设置昵称"
              onInput={(e) => setNick(e.detail.value)}
              onBlur={onNickBlur}
            />
          ) : (
            <Text className={styles.userName}>{user?.nickname || '练K学员'}</Text>
          )}
          <Text className={styles.userDesc}>
            {user?.openid ? `ID ${String(user.openid).slice(-6)}` : '把盘感练成肌肉记忆'}
          </Text>
        </View>

        <View className={styles.userBadge}><Text>{stats.count} 次训练</Text></View>
      </View>

      <View className={styles.syncBar}>
        <View className={cloud === 'ok' ? styles.dotOk : cloud === 'syncing' ? styles.dotBusy : styles.dotOff} />
        <Text className={styles.syncText}>
          {CLOUD_LABEL[cloud] || '未同步'}
          {cloud === 'off' ? ' · 未配置云开发环境' : ''}
        </Text>
      </View>

      {!cloudOn && (
        <View className={styles.tipCard}>
          <Text className={styles.tipTitle}>微信登录不可用</Text>
          <Text className={styles.tipText}>
            微信登录需在小程序环境运行。请用微信开发者工具打开本项目并预览，H5 预览下无法获取 openid。
          </Text>
        </View>
      )}

      {cloudOn && cloudFailed && (
        <View className={styles.tipCard}>
          <Text className={styles.tipTitle}>云开发未就绪</Text>
          <Text className={styles.tipText}>
            请在微信开发者工具中开通云开发，并右键 cloudfunctions/user、cloudfunctions/market
            选择「上传并部署：云端安装依赖」。部署后重新进入本页，会自动完成微信登录并把训练记录归到你的账户。
          </Text>
        </View>
      )}

      {cloudOn && user && !user.nickname && (
        <View className={styles.tipCard}>
          <Text className={styles.tipTitle}>完善微信资料</Text>
          <Text className={styles.tipText}>
            微信不允许静默获取昵称头像。点击上方圆形头像可设置头像，点击昵称可修改。
          </Text>
        </View>
      )}

      <View className={styles.statRow}>
        <StatCard label="平均收益率" value={fmtPct(stats.avgReturn)} tone={stats.avgReturn >= 0 ? 'up' : 'down'} />
        <StatCard label="最佳收益率" value={fmtPct(stats.bestReturn)} tone="up" />
      </View>
      <View className={styles.statRow}>
        <StatCard label="卖出胜率" value={`${stats.winRate.toFixed(0)}%`} tone="primary" />
        <StatCard label="累计交易" value={`${stats.totalTrades}`} tone="primary" />
      </View>

      <View className={styles.historyHead}>
        <Text className={styles.historyTitle}>训练记录</Text>
        {results.length > 0 && (
          <View className={styles.clearBtn} onClick={onClear}><Text>清空</Text></View>
        )}
      </View>

      {results.length === 0 ? (
        <View className={styles.emptyCard}>
          <Text className={styles.emptyText}>还没有训练记录，去完成一次训练并结算吧</Text>
        </View>
      ) : (
        <View className={styles.historyList}>
          {results.map((r) => (
            <View key={r.id} className={styles.historyItem}>
              <View className={styles.historyLeft}>
                <Text className={styles.historyName}>{r.instrumentName}</Text>
                <Text className={styles.historyDate}>{r.startDate} ~ {r.endDate}</Text>
              </View>
              <View className={styles.historyRight}>
                <Text className={r.returnRate >= 0 ? styles.histUp : styles.histDown}>{fmtPct(r.returnRate)}</Text>
                <Text className={styles.historyTrades}>{r.tradeCount} 笔 · {fmtMoney(r.finalAsset)}</Text>
              </View>
            </View>
          ))}
        </View>
      )}

      <View className={styles.aboutCard}>
        <Text className={styles.aboutTitle}>关于练K</Text>
        <Text className={styles.aboutText}>
          基于 6 只标的 2019-2026 真实历史日线的 K 线回放训练工具，支持 T+1、整手、交易费用与仓位管理。
          训练记录本地保存，并在开启云开发后按微信 openid 同步到云端，换设备可继续。
        </Text>
      </View>
      <View style={{ height: '48rpx' }} />
    </ScrollView>
  )
}
