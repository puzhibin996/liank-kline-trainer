// 热点快讯示例数据（演示用；正式版由 services/market.ts 接入实时聚合接口）
import type { NewsItem } from '../types'

interface Seed {
  title: string
  content: string
  important: boolean
  tags: string[]
  minutesAgo: number
}

const seeds: Seed[] = [
  { title: '央行开展 3800 亿元 7 天期逆回购操作，净投放流动性', content: '为维护月末流动性平稳，人民银行今日以利率招标方式开展 3800 亿元 7 天期逆回购操作，中标利率持平。当日有 1200 亿元逆回购到期，实现净投放 2600 亿元。', important: true, tags: ['宏观'], minutesAgo: 3 },
  { title: '宁德时代：第三季度净利润同比增长 28%', content: '宁德时代披露三季报，第三季度实现营业收入 1054 亿元，同比增长 12%；归母净利润 185 亿元，同比增长 28%，毛利率环比改善。', important: true, tags: ['A股'], minutesAgo: 9 },
  { title: '两部门：进一步扩大新能源汽车下乡活动范围', content: '工信部、农业农村部联合发文，提出进一步扩大新能源汽车下乡活动范围，完善县乡充电基础设施，推动新能源车型下沉。', important: false, tags: ['A股', '宏观'], minutesAgo: 16 },
  { title: '贵州茅台：拟以 30-60 亿元回购股份用于注销', content: '贵州茅台公告，拟使用自有资金 30 亿元至 60 亿元回购公司股份，回购价格不超过 1795 元/股，回购股份将用于注销并减少注册资本。', important: true, tags: ['A股'], minutesAgo: 24 },
  { title: '美联储官员：通胀回落仍需时间，利率或维持高位更久', content: '多位美联储官员表示，尽管通胀有所回落，但仍高于 2% 目标，利率可能在高位维持更长时间，市场对明年降息预期降温。', important: false, tags: ['海外'], minutesAgo: 33 },
  { title: '沪深两市成交额连续第 20 个交易日突破 1 万亿元', content: '今日沪深两市成交额达 1.12 万亿元，连续第 20 个交易日突破万亿，市场交投活跃，北向资金全天净买入 45 亿元。', important: false, tags: ['A股'], minutesAgo: 45 },
  { title: '比亚迪 11 月新能源汽车销量同比增长 32%', content: '比亚迪公布 11 月产销快报，新能源汽车销量 50.4 万辆，同比增长 32%；其中海外销售 3.1 万辆，创历史新高。', important: false, tags: ['A股'], minutesAgo: 58 },
  { title: '证监会：研究优化完善退市机制，坚决出清劣质公司', content: '证监会表示，将研究优化完善退市机制，畅通多元化退出渠道，坚决出清不具备持续经营能力的劣质公司，提高上市公司质量。', important: true, tags: ['宏观', 'A股'], minutesAgo: 72 },
  { title: '国际油价上涨，布伦特原油突破 82 美元/桶', content: '受地缘局势及 OPEC+ 减产预期影响，国际油价走高，布伦特原油期货主力合约突破 82 美元/桶，日内涨逾 1.5%。', important: false, tags: ['海外'], minutesAgo: 88 },
  { title: '五粮液：核心产品批价稳中有升，渠道库存健康', content: '五粮液在业绩说明会上表示，第八代五粮液批价稳中有升，渠道库存处于健康水平，公司将持续推进产品结构优化。', important: false, tags: ['A股'], minutesAgo: 105 },
  { title: '欧元区 11 月 CPI 同比上涨 2.3%，符合预期', content: '欧盟统计局数据显示，欧元区 11 月 CPI 同比上涨 2.3%，符合市场预期，核心 CPI 同比持平，欧洲央行下月降息概率上升。', important: false, tags: ['海外'], minutesAgo: 126 },
  { title: '多家券商发布明年策略：A股有望迎估值修复行情', content: '多家头部券商发布年度策略报告，认为随着政策发力与盈利改善，A股有望迎来估值修复行情，建议关注科技成长与高股息两条主线。', important: false, tags: ['A股', '宏观'], minutesAgo: 150 }
]

function fmtTime(d: Date): string {
  const p = (n: number) => String(n).padStart(2, '0')
  return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())} ${p(d.getHours())}:${p(d.getMinutes())}`
}

/** 生成带相对时间的快讯列表（按时间倒序） */
export function getNews(): NewsItem[] {
  const now = Date.now()
  return seeds
    .map((s, i) => ({
      id: `news-${i}`,
      time: fmtTime(new Date(now - s.minutesAgo * 60000)),
      title: s.title,
      content: s.content,
      important: s.important,
      tags: s.tags
    }))
    .sort((a, b) => (a.time < b.time ? 1 : -1))
}
