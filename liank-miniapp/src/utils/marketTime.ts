// 交易时段工具：决定是否需要高频刷新
/** A 股交易时段：周一至周五 09:30-11:30、13:00-15:00 */
export function isTradingTime(d: Date = new Date()): boolean {
  const day = d.getDay()
  if (day === 0 || day === 6) return false
  const m = d.getHours() * 60 + d.getMinutes()
  return (m >= 570 && m <= 690) || (m >= 780 && m <= 900)
}

/** 集合竞价时段（09:15-09:30），板块数据开始跳动 */
export function isAuctionTime(d: Date = new Date()): boolean {
  const day = d.getDay()
  if (day === 0 || day === 6) return false
  const m = d.getHours() * 60 + d.getMinutes()
  return m >= 555 && m < 570
}

/** 当前是否需要活跃刷新 */
export function shouldPoll(d: Date = new Date()): boolean {
  return isTradingTime(d) || isAuctionTime(d)
}

/** HH:mm:ss */
export function fmtClock(d: Date = new Date()): string {
  const p = (n: number) => String(n).padStart(2, '0')
  return `${p(d.getHours())}:${p(d.getMinutes())}:${p(d.getSeconds())}`
}
