// 数字与文本格式化工具

/** 价格，保留两位小数 */
export function fmtPrice(n: number): string {
  return n.toFixed(2)
}

/** 金额，千分位，最多两位小数 */
export function fmtMoney(n: number): string {
  const sign = n < 0 ? '-' : ''
  const abs = Math.abs(n)
  const [int, dec] = abs.toFixed(2).split('.')
  const grouped = int.replace(/\B(?=(\d{3})+(?!\d))/g, ',')
  return `${sign}${grouped}.${dec}`
}

/** 紧凑金额：1.23亿 / 456.7万 */
export function fmtCompact(n: number): string {
  const abs = Math.abs(n)
  if (abs >= 1e8) return `${(n / 1e8).toFixed(2)}亿`
  if (abs >= 1e4) return `${(n / 1e4).toFixed(2)}万`
  return n.toFixed(0)
}

/** 成交量（股）→ 手 / 万手 / 亿手 */
export function fmtVolume(v: number): string {
  const hands = v / 100
  if (hands >= 1e8) return `${(hands / 1e8).toFixed(2)}亿手`
  if (hands >= 1e4) return `${(hands / 1e4).toFixed(2)}万手`
  return `${hands.toFixed(0)}手`
}

/** 百分比，带符号，两位小数 */
export function fmtPct(n: number): string {
  const sign = n > 0 ? '+' : ''
  return `${sign}${n.toFixed(2)}%`
}

/** 日期 2026-12-10 → 12/10 */
export function fmtShortDate(s: string): string {
  const parts = s.split('-')
  return parts.length === 3 ? `${parts[1]}/${parts[2]}` : s
}

/** 日期 2026-12-10 → 2026/12/10 */
export function fmtSlashDate(s: string): string {
  return s.replace(/-/g, '/')
}
