// 6 只标的真实历史日线数据汇总
import type { Instrument } from '../../types'
import k000001 from './000001'
import k000858 from './000858'
import k002594 from './002594'
import k300750 from './300750'
import k600519 from './600519'
import k601318 from './601318'

export const instruments: Instrument[] = [
  { code: '000001', name: k000001.name, bars: k000001.bars },
  { code: '000858', name: k000858.name, bars: k000858.bars },
  { code: '002594', name: k002594.name, bars: k002594.bars },
  { code: '300750', name: k300750.name, bars: k300750.bars },
  { code: '600519', name: k600519.name, bars: k600519.bars },
  { code: '601318', name: k601318.name, bars: k601318.bars },
]
