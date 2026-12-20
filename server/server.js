'use strict';

const http = require('node:http');
const fs = require('node:fs');
const fsp = require('node:fs/promises');
const os = require('node:os');
const path = require('node:path');
const zlib = require('node:zlib');

const PORT = Number(process.env.PORT || 8000);
const HOST = '0.0.0.0';
const PUBLIC_DIR = path.join(__dirname, 'public');

const CACHE_TTL_MS = 20000;
const MARKET_CACHE_TTL_MS = 15000;
const FETCH_TIMEOUT_MS = 7000;
const PER_SOURCE_LIMIT = 80;
const SINA_API = 'https://vip.stock.finance.sina.com.cn';

const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.wasm': 'application/wasm',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.gif': 'image/gif',
  '.svg': 'image/svg+xml',
  '.webp': 'image/webp',
  '.ico': 'image/x-icon',
  '.ttf': 'font/ttf',
  '.otf': 'font/otf',
  '.woff': 'font/woff',
  '.woff2': 'font/woff2',
  '.map': 'application/json; charset=utf-8',
  '.bin': 'application/octet-stream',
  '.txt': 'text/plain; charset=utf-8',
};

const HEADERS = {
  'User-Agent':
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36',
  Accept: 'application/json, text/javascript, */*; q=0.01',
  'Accept-Language': 'zh-CN,zh;q=0.9',
};

// ---------- 通用工具 ----------

function toIso(value) {
  if (!value) return null;
  const match = /^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2}):(\d{2})/.exec(String(value).trim());
  if (match) {
    return `${match[1]}-${match[2]}-${match[3]}T${match[4]}:${match[5]}:${match[6]}+08:00`;
  }
  const parsed = new Date(value);
  return Number.isNaN(parsed.getTime()) ? null : parsed.toISOString();
}

function cleanText(value) {
  return String(value || '')
    .replace(/<br\s*\/?>/gi, '\n')
    .replace(/<[^>]+>/g, '')
    .replace(/&nbsp;/g, ' ')
    .replace(/&amp;/g, '&')
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'")
    .trim();
}

function dedupeKey(item) {
  const base = item.title || item.content || '';
  return base
    .replace(/[【】\[\]（）()《》〈〉"'“”‘’\s·:：,，。.、!！?？\-—_|/\\]/g, '')
    .slice(0, 36);
}

async function fetchText(url, referer, encoding = 'utf8') {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), FETCH_TIMEOUT_MS);
  try {
    const response = await fetch(url, {
      signal: controller.signal,
      headers: referer ? { ...HEADERS, Referer: referer } : HEADERS,
    });
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    const buffer = await response.arrayBuffer();
    return new TextDecoder(encoding).decode(buffer);
  } finally {
    clearTimeout(timer);
  }
}

// ---------- 数据源 ----------

function parseJin10(text) {
  const start = text.indexOf('[');
  const end = text.lastIndexOf(']');
  if (start < 0 || end <= start) throw new Error('jin10 payload invalid');
  const rows = JSON.parse(text.slice(start, end + 1));
  return rows.map((row) => {
    const data = row.data || {};
    const content = cleanText(data.content);
    let title = cleanText(data.title);
    if (!title) {
      const match = /^【(.+?)】/.exec(content);
      title = match ? match[1] : '';
    }
    return {
      id: `jin10-${row.id}`,
      time: toIso(row.time),
      title,
      content,
      source: '金十数据',
      provider: 'jin10',
      important: Number(row.important) === 1,
      url: data.source_link || '',
    };
  });
}

function parseEastmoney(text) {
  const json = JSON.parse(text);
  const list = json && json.data && json.data.fastNewsList;
  if (!Array.isArray(list)) throw new Error('eastmoney payload invalid');
  return list.map((row) => ({
    id: `eastmoney-${row.code}`,
    time: toIso(row.showTime),
    title: cleanText(row.title),
    content: cleanText(row.summary),
    source: '东方财富',
    provider: 'eastmoney',
    important: Number(row.titleColor) !== 0,
    url: '',
  }));
}

function parseSina(text) {
  const json = JSON.parse(text);
  const list = json && json.result && json.result.data && json.result.data.feed
    ? json.result.data.feed.list
    : null;
  if (!Array.isArray(list)) throw new Error('sina payload invalid');
  return list.map((row) => {
    const content = cleanText(row.rich_text);
    let title = '';
    const match = /^【(.+?)】/.exec(content);
    if (match) title = match[1];
    return {
      id: `sina-${row.id}`,
      time: toIso(row.create_time),
      title,
      content,
      source: '新浪财经',
      provider: 'sina',
      important: false,
      url: row.docurl || '',
    };
  });
}

const SOURCES = [
  {
    id: 'jin10',
    name: '金十数据',
    url: () => 'https://www.jin10.com/flash_newest.js',
    referer: 'https://www.jin10.com/',
    parse: parseJin10,
  },
  {
    id: 'eastmoney',
    name: '东方财富',
    url: () =>
      `https://np-weblist.eastmoney.com/comm/web/getFastNewsList?client=web&biz=web_news_col&fastColumn=102&sortEnd=&pageSize=${PER_SOURCE_LIMIT}&req_trace=${Date.now()}`,
    referer: 'https://finance.eastmoney.com/',
    parse: parseEastmoney,
  },
  {
    id: 'sina',
    name: '新浪财经',
    url: () =>
      `https://zhibo.sina.com.cn/api/zhibo/feed?page=1&page_size=${PER_SOURCE_LIMIT}&zhibo_id=152&tag_id=0&dire=f&dpc=1`,
    referer: 'https://finance.sina.com.cn/7x24/',
    parse: parseSina,
  },
];

const lastGood = new Map();
let cache = null;
let cachedAt = 0;
let inflight = null;
let lastStatus = [];

async function loadSource(source) {
  const startedAt = Date.now();
  try {
    const text = await fetchText(source.url(), source.referer);
    const items = source
      .parse(text)
      .filter((item) => item.time && (item.title || item.content))
      .sort((a, b) => b.time.localeCompare(a.time));
    lastGood.set(source.id, items);
    return {
      status: { id: source.id, name: source.name, ok: true, count: items.length, ms: Date.now() - startedAt },
      items,
    };
  } catch (error) {
    const fallback = lastGood.get(source.id) || [];
    return {
      status: {
        id: source.id,
        name: source.name,
        ok: false,
        count: fallback.length,
        stale: fallback.length > 0,
        error: String(error && error.message ? error.message : error),
        ms: Date.now() - startedAt,
      },
      items: fallback,
    };
  }
}

async function refresh() {
  const results = await Promise.all(SOURCES.map(loadSource));
  lastStatus = results.map((result) => result.status);

  // 按来源优先级去重，同一事件只保留一条
  const seen = new Set();
  const merged = [];
  for (const result of results) {
    for (const item of result.items) {
      const key = dedupeKey(item);
      if (!key || seen.has(key)) continue;
      seen.add(key);
      merged.push(item);
    }
  }
  merged.sort((a, b) => b.time.localeCompare(a.time));

  return {
    updatedAt: new Date().toISOString(),
    stale: lastStatus.some((status) => status.stale),
    sources: lastStatus,
    items: merged.slice(0, 120),
  };
}

async function getFeed(limit) {
  const now = Date.now();
  if (cache && now - cachedAt < CACHE_TTL_MS) {
    return { ...cache, items: cache.items.slice(0, limit) };
  }
  if (!inflight) {
    inflight = refresh()
      .then((result) => {
        if (result.items.length > 0) {
          cache = result;
          cachedAt = Date.now();
        }
        return result;
      })
      .finally(() => {
        inflight = null;
      });
  }
  try {
    const result = await inflight;
    return { ...result, items: result.items.slice(0, limit) };
  } catch (error) {
    if (cache) return { ...cache, stale: true, items: cache.items.slice(0, limit) };
    throw error;
  }
}

// ---------- 当日消息时间线：分页拉取，覆盖整个交易日 ----------

const BEIJING_DATE = new Intl.DateTimeFormat('en-CA', {
  timeZone: 'Asia/Shanghai',
  year: 'numeric',
  month: '2-digit',
  day: '2-digit',
});

function beijingDateKey(value) {
  const date = value instanceof Date ? value : new Date(value);
  if (Number.isNaN(date.getTime())) return '';
  return BEIJING_DATE.format(date);
}

const BEIJING_OFFSET_MS = 8 * 60 * 60 * 1000;

function beijingMinutes(value) {
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return -1;
  const shifted = new Date(date.getTime() + BEIJING_OFFSET_MS);
  return shifted.getUTCHours() * 60 + shifted.getUTCMinutes();
}

let todayFeedCache = null;
let todayFeedAt = 0;
let todayFeedInflight = null;

async function fetchSinaPage(page) {
  const url =
    `https://zhibo.sina.com.cn/api/zhibo/feed?page=${page}&page_size=100` +
    '&zhibo_id=152&tag_id=0&dire=f&dpc=1';
  return fetchText(url, 'https://finance.sina.com.cn/7x24/')
    .then(parseSina)
    .catch(() => []);
}

/// 从最新一页向前翻，直到覆盖当日 09:00 或到达最大页数。
async function loadSinaToday() {
  const date = beijingDateKey(new Date());
  const items = [];
  const batchSize = 4;
  const maxPages = 18;
  for (let page = 1; page <= maxPages; page += batchSize) {
    const tasks = [];
    for (let p = page; p < page + batchSize && p <= maxPages; p += 1) {
      tasks.push(fetchSinaPage(p));
    }
    const rows = (await Promise.all(tasks)).flat();
    if (rows.length === 0) break;
    items.push(...rows);
    const reachedPreviousDay = rows.some(
      (item) => item.time && beijingDateKey(item.time) < date,
    );
    const earliest = rows.reduce((min, item) => {
      const minute = beijingMinutes(item.time);
      return minute >= 0 && (min < 0 || minute < min) ? minute : min;
    }, -1);
    if (reachedPreviousDay || (earliest >= 0 && earliest < 540)) break;
  }
  return items;
}

async function getTodayFeed() {
  const now = Date.now();
  if (todayFeedCache && now - todayFeedAt < 5 * 60 * 1000) {
    return todayFeedCache;
  }
  if (!todayFeedInflight) {
    todayFeedInflight = (async () => {
      const date = beijingDateKey(new Date());
      const [sina, merged] = await Promise.all([
        loadSinaToday(),
        getFeed(120).catch(() => ({ items: [] })),
      ]);
      const rows = [...sina, ...(merged.items || [])]
        .filter((item) => {
          if (!item.time || beijingDateKey(item.time) !== date) return false;
          const minute = beijingMinutes(item.time);
          return minute >= 540 && minute <= 935;
        })
        .sort((a, b) => b.time.localeCompare(a.time));
      const seen = new Set();
      const items = [];
      for (const item of rows) {
        const key = dedupeKey(item);
        if (!key || seen.has(key)) continue;
        seen.add(key);
        items.push(item);
        if (items.length >= 1200) break;
      }
      return { date, count: items.length, items };
    })().finally(() => {
      todayFeedInflight = null;
    });
  }
  try {
    const result = await todayFeedInflight;
    if (result.items.length > 0) {
      todayFeedCache = result;
      todayFeedAt = Date.now();
    }
    return result;
  } catch (error) {
    if (todayFeedCache) return { ...todayFeedCache, stale: true };
    throw error;
  }
}

// ---------- 全市场行情：新浪财经 + 腾讯证券 ----------

function marketNumber(value) {
  const result = Number(value);
  return Number.isFinite(result) ? result : 0;
}

function optionalMarketNumber(value) {
  if (value === undefined || value === null || value === '') return null;
  const result = Number(value);
  return Number.isFinite(result) ? result : null;
}

function marketRound(value) {
  return Math.round(marketNumber(value) * 10000) / 10000;
}

function isAShare(symbol) {
  return /^(?:sh(?:600|601|603|605|688|689)\d{3}|sz(?:000|001|002|003|300|301)\d{3}|bj[489]\d{5})$/.test(symbol);
}

async function fetchMarketStocks() {
  // 该接口单页可返回全量资金数据；剔除 ETF、债券、B 股，仅保留沪深北 A 股。
  const text = await fetchText(
    `${SINA_API}/quotes_service/api/json_v2.php/MoneyFlow.ssl_bkzj_ssggzj?page=1&num=10000&sort=symbol&asc=1&fenlei=0`,
    'https://finance.sina.com.cn/',
    'gbk',
  );
  const rows = JSON.parse(text);
  if (!Array.isArray(rows)) throw new Error('sina stock flow payload invalid');
  return rows.filter((row) => isAShare(row.symbol || '')).map((row) => {
    const mainRatio = optionalMarketNumber(row.r0_ratio);
    return {
      symbol: row.symbol,
      code: String(row.symbol).slice(2),
      name: cleanText(row.name),
      price: marketNumber(row.trade),
      changePercent: marketRound(marketNumber(row.changeratio) * 100),
      amount: marketNumber(row.amount),
      // 新浪该接口的换手率放大 100 倍，例如 175.937 表示 1.75937%。
      turnoverRate: marketRound(marketNumber(row.turnover) / 100),
      // r0 为新浪大单/主力口径，空值不伪造为 0。
      mainNet: optionalMarketNumber(row.r0_net),
      mainNetPercent: mainRatio === null ? null : marketRound(mainRatio * 100),
      inactive: marketNumber(row.trade) <= 0 && marketNumber(row.amount) <= 0,
    };
  });
}

async function fetchMarketSectors() {
  const text = await fetchText(
    `${SINA_API}/q/view/newSinaHy.php`,
    'https://finance.sina.com.cn/',
    'gbk',
  );
  const match = /=\s*(\{[\s\S]*\})\s*;?\s*$/.exec(text.trim());
  if (!match) throw new Error('sina sector payload invalid');
  const raw = JSON.parse(match[1]);
  const sectors = [];
  for (const value of Object.values(raw)) {
    const fields = String(value).split(',');
    if (fields.length < 13) continue;
    sectors.push({
      code: fields[0],
      name: fields[1],
      count: Math.round(marketNumber(fields[2])),
      changePercent: marketRound(fields[5]),
      amount: marketNumber(fields[7]),
      leaderSymbol: fields[8],
      leaderCode: fields[8] ? fields[8].slice(2) : '',
      leaderPercent: marketRound(fields[9]),
      leaderPrice: marketNumber(fields[10]),
      leaderName: fields[12],
      netInflow: null,
      netInflowPercent: null,
    });
  }
  sectors.sort((a, b) => b.changePercent - a.changePercent);
  return sectors;
}

async function fetchSectorFlows() {
  const text = await fetchText(
    `${SINA_API}/quotes_service/api/json_v2.php/MoneyFlow.ssl_bkzj_bk?page=1&num=200&sort=netamount&asc=0&fenlei=0`,
    'https://finance.sina.com.cn/',
    'gbk',
  );
  const rows = JSON.parse(text);
  if (!Array.isArray(rows)) throw new Error('sina sector flow payload invalid');
  const flows = new Map();
  for (const row of rows) {
    flows.set(row.category, {
      netInflow: marketNumber(row.netamount),
      netInflowPercent: marketRound(marketNumber(row.ratioamount) * 100),
    });
  }
  return flows;
}

async function fetchMarketTime() {
  const text = await fetchText('https://qt.gtimg.cn/q=sh000001', 'https://gu.qq.com/', 'gbk');
  const fields = text.split('~');
  const stamp = fields[30] || '';
  if (!/^\d{14}$/.test(stamp)) return null;
  return `${stamp.slice(0, 4)}-${stamp.slice(4, 6)}-${stamp.slice(6, 8)}T${stamp.slice(8, 10)}:${stamp.slice(10, 12)}:${stamp.slice(12, 14)}+08:00`;
}

let marketCache = null;
let marketCachedAt = 0;
let marketInflight = null;

async function refreshMarket() {
  const [stocks, sectors, sectorFlows, asOf] = await Promise.all([
    fetchMarketStocks(),
    fetchMarketSectors(),
    fetchSectorFlows(),
    fetchMarketTime(),
  ]);
  for (const sector of sectors) {
    const flow = sectorFlows.get(sector.code);
    if (flow) Object.assign(sector, flow);
  }
  const market = {
    asOf,
    updatedAt: new Date().toISOString(),
    source: '新浪财经 / 腾讯证券',
    stockCount: stocks.length,
    sectorCount: sectors.length,
    stocks,
    sectors,
  };
  recordSentiment(market);
  return market;
}

async function getMarket(force = false) {
  const now = Date.now();
  if (!force && marketCache && now - marketCachedAt < MARKET_CACHE_TTL_MS) return marketCache;
  if (!marketInflight) {
    marketInflight = refreshMarket()
      .then((result) => {
        marketCache = result;
        marketCachedAt = Date.now();
        return result;
      })
      .finally(() => {
        marketInflight = null;
      });
  }
  try {
    return await marketInflight;
  } catch (error) {
    if (marketCache) return { ...marketCache, stale: true };
    throw error;
  }
}

function parseSectorStock(row, flowStock) {
  return {
    symbol: row.symbol,
    code: row.code,
    name: cleanText(row.name),
    price: marketNumber(row.trade),
    changePercent: marketRound(row.changepercent),
    change: marketNumber(row.pricechange),
    previousClose: marketNumber(row.settlement),
    open: marketNumber(row.open),
    high: marketNumber(row.high),
    low: marketNumber(row.low),
    volume: marketNumber(row.volume),
    amount: marketNumber(row.amount),
    turnoverRate: marketRound(row.turnoverratio),
    marketCap: marketNumber(row.mktcap) * 10000,
    floatMarketCap: marketNumber(row.nmc) * 10000,
    tickTime: row.ticktime || '',
    mainNet: flowStock ? flowStock.mainNet : null,
    mainNetPercent: flowStock ? flowStock.mainNetPercent : null,
    inactive: marketNumber(row.trade) <= 0 && marketNumber(row.amount) <= 0,
  };
}

async function getSectorStocks(code) {
  const market = await getMarket();
  const sector = market.sectors.find((item) => item.code === code);
  if (!sector) return null;
  const flowBySymbol = new Map(market.stocks.map((item) => [item.symbol, item]));
  const countText = await fetchText(
    `${SINA_API}/quotes_service/api/json_v2.php/Market_Center.getHQNodeStockCount?node=${code}`,
    'https://finance.sina.com.cn/',
  );
  const count = Number(countText.replace(/\D/g, ''));
  if (!Number.isFinite(count) || count < 0) throw new Error('sina sector count invalid');
  const pages = Math.max(1, Math.ceil(count / 100));
  const responses = await Promise.all(Array.from({ length: pages }, (_, index) => fetchText(
    `${SINA_API}/quotes_service/api/json_v2.php/Market_Center.getHQNodeData?page=${index + 1}&num=100&sort=changepercent&asc=0&node=${code}&symbol=&_s_r_a=page`,
    'https://finance.sina.com.cn/',
    'gbk',
  )));
  const stocks = [];
  for (const text of responses) {
    const rows = JSON.parse(text);
    if (!Array.isArray(rows)) throw new Error('sina sector stocks payload invalid');
    for (const row of rows) stocks.push(parseSectorStock(row, flowBySymbol.get(row.symbol)));
  }
  stocks.sort((a, b) => b.changePercent - a.changePercent);
  return {
    asOf: market.asOf,
    updatedAt: new Date().toISOString(),
    source: market.source,
    sector,
    total: stocks.length,
    stocks,
  };
}

// ---------- 情绪温度采样：按全市场快照逐分钟聚合 ----------

const SENTIMENT_INTERVAL_MS = 60000;
const SENTIMENT_MAX_POINTS = 240;
// 采样文件写入系统临时目录：部署产物本身不可写，重启后允许从空开始
const DATA_DIR =
  process.env.DATA_DIR || path.join(os.tmpdir(), 'liank-sentiment');

let sentimentPoints = [];
let sentimentDay = '';
let sentimentPersistDisabled = false;

// 与前端一致的涨跌停幅度：北交所 30%、创业板/科创板 20%、主板 10%（ST 5%）
function sentimentLimitRatio(code, name) {
  if (/^[489]/.test(code)) return 0.3;
  if (/^(300|301|688|689)/.test(code)) return 0.2;
  return /ST/i.test(name) ? 0.05 : 0.1;
}

function sentimentStamp(market) {
  if (market.asOf) return market.asOf;
  // 无行情时间时按东八区生成时间戳，避免与交易日错位
  return new Date(Date.now() + 8 * 3600 * 1000).toISOString().replace('Z', '+08:00');
}

// 只保留聚合读数，采样点体积小，同时保证与前端温度算法同源
function aggregateSentiment(market) {
  let advance = 0;
  let decline = 0;
  let flat = 0;
  let limitUp = 0;
  let limitDown = 0;
  let strongUp = 0;
  let strongDown = 0;
  let tradable = 0;
  let amount = 0;
  let mainNet = 0;
  let changeSum = 0;

  for (const stock of market.stocks) {
    const hasTrade = stock.price > 0 && stock.amount > 0;
    if (hasTrade) {
      amount += stock.amount;
      mainNet += stock.mainNet || 0;
      changeSum += stock.changePercent;
      tradable += 1;
    }
    if (stock.inactive || !hasTrade) {
      flat += 1;
      continue;
    }
    if (stock.changePercent > 0) advance += 1;
    else if (stock.changePercent < 0) decline += 1;
    else flat += 1;
    if (stock.changePercent >= 5) strongUp += 1;
    if (stock.changePercent <= -5) strongDown += 1;
    const base = 1 + stock.changePercent / 100;
    if (stock.price > 0 && base > 0.01) {
      const previous = stock.price / base;
      const ratio = sentimentLimitRatio(stock.code, stock.name);
      const up = Math.round(previous * (1 + ratio) * 100) / 100;
      const down = Math.round(previous * (1 - ratio) * 100) / 100;
      if (stock.price >= up - 0.001) limitUp += 1;
      if (stock.price <= down + 0.001) limitDown += 1;
    }
  }

  return {
    t: sentimentStamp(market),
    total: market.stocks.length,
    tradable,
    advance,
    decline,
    flat,
    limitUp,
    limitDown,
    strongUp,
    strongDown,
    amount: Math.round(amount),
    mainNet: Math.round(mainNet),
    avgChange: tradable ? Math.round((changeSum / tradable) * 10000) / 10000 : 0,
  };
}

async function persistSentiment() {
  if (sentimentPersistDisabled || sentimentPoints.length === 0) return;
  try {
    await fsp.mkdir(DATA_DIR, { recursive: true });
    await fsp.writeFile(
      path.join(DATA_DIR, `sentiment-${sentimentDay}.json`),
      JSON.stringify(sentimentPoints),
      'utf8',
    );
  } catch (_) {
    // 只读环境下退化为内存采样，不影响接口返回
    sentimentPersistDisabled = true;
  }
}

function recordSentiment(market) {
  let point;
  try {
    if (!market || !Array.isArray(market.stocks) || market.stocks.length === 0) return;
    point = aggregateSentiment(market);
  } catch (_) {
    return;
  }
  const day = point.t.slice(0, 10);
  if (sentimentDay !== day) {
    sentimentDay = day;
    sentimentPoints = [];
  }
  const last = sentimentPoints[sentimentPoints.length - 1];
  if (last) {
    const sameMinute = last.t.slice(0, 16) === point.t.slice(0, 16);
    const gap = Date.parse(point.t) - Date.parse(last.t);
    // 同一分钟或间隔不足半个采样周期时覆盖最后一个点，避免重复采样
    if (sameMinute || (Number.isFinite(gap) && gap < SENTIMENT_INTERVAL_MS / 2)) {
      sentimentPoints[sentimentPoints.length - 1] = point;
      return;
    }
  }
  sentimentPoints.push(point);
  if (sentimentPoints.length > SENTIMENT_MAX_POINTS) {
    sentimentPoints.splice(0, sentimentPoints.length - SENTIMENT_MAX_POINTS);
  }
  persistSentiment().catch(() => {});
}

function loadSentiment() {
  try {
    const day = new Date(Date.now() + 8 * 3600 * 1000).toISOString().slice(0, 10);
    const raw = fs.readFileSync(path.join(DATA_DIR, `sentiment-${day}.json`), 'utf8');
    const rows = JSON.parse(raw);
    if (!Array.isArray(rows)) return;
    const points = rows.filter((row) => row && typeof row.t === 'string');
    if (points.length === 0) return;
    sentimentPoints = points.slice(-SENTIMENT_MAX_POINTS);
    sentimentDay = day;
  } catch (_) {
    // 没有历史采样文件时从空开始，不补造数据
  }
}

loadSentiment();

// ---------- 政策与行业会议聚合 ----------
// 仅采集公开信息：政务/交易所源保存正文，媒体源只保留标题、摘要与原文链接。
// 每个源独立超时与重试，失败只影响自身，并在接口返回的 sources 中标注。

const POLICY_TTL_MS = 10 * 60 * 1000;
const POLICY_TIMEOUT_MS = 18000;
const POLICY_DAY_MS = 86400000;

const GOV_CAT_LABEL = {
  gongwen: '国务院文件',
  bumenfile: '部门文件',
  otherfile: '政策解读',
  gongbao: '国务院公报',
};

const POLICY_FIELD_RULES = [
  {
    name: '货币金融',
    keys: ['货币政策', '利率', '降准', '降息', '存款准备金', '再贷款', '流动性', '汇率', '外汇', '人民币国际化', '信贷', '金融支持'],
    sectors: ['银行', '证券', '保险'],
  },
  {
    name: '资本市场改革',
    keys: ['资本市场', '上市公司', '注册制', '退市', '并购重组', '交易所', '证券基金', '投资者保护', '融资融券', 'IPO', '公募'],
    sectors: ['证券', '多元金融'],
  },
  {
    name: '人工智能',
    keys: ['人工智能', '大模型', '算力', '智能体', '机器学习', '深度学习', '生成式', '具身智能'],
    sectors: ['人工智能', '算力', '机器人'],
  },
  {
    name: '财政',
    keys: ['财政', '专项债', '国债', '税收', '预算', '转移支付', '政府采购', '减税降费'],
    sectors: ['建筑装饰', '建筑材料'],
  },
  {
    name: '产业',
    keys: ['产业', '制造业', '产业链', '产能', '工业', '装备', '集群', '专精特新'],
    sectors: ['机械设备', '基础化工'],
  },
  {
    name: '科技',
    keys: ['科技创新', '研发投入', '基础研究', '技术攻关', '集成电路', '半导体', '芯片', '信创', '6G', '工业软件'],
    sectors: ['半导体', '计算机', '通信'],
  },
  {
    name: '外贸外资',
    keys: ['外贸', '外资', '进出口', '自由贸易', '跨境电商', '关税', '一带一路', '境外投资'],
    sectors: ['跨境电商', '港口航运'],
  },
  {
    name: '房地产',
    keys: ['房地产', '住房', '楼市', '保障性住房', '城中村', '公积金', '房贷', '土地供应'],
    sectors: ['房地产', '建筑材料'],
  },
  {
    name: '消费',
    keys: ['消费', '文旅', '餐饮', '以旧换新', '家电', '零售', '服务消费', '旅游'],
    sectors: ['食品饮料', '商贸零售', '社会服务'],
  },
  {
    name: '能源',
    keys: ['能源', '电力', '煤炭', '石油', '天然气', '新能源', '光伏', '风电', '储能', '核电', '电网'],
    sectors: ['电力', '煤炭', '石油石化', '电力设备'],
  },
  {
    name: '农业',
    keys: ['农业', '粮食', '种业', '生猪', '农机', '乡村振兴', '农产品', '高标准农田'],
    sectors: ['农林牧渔'],
  },
  {
    name: '民生',
    keys: ['医药', '医疗', '创新药', '药品', '医保', '养老', '教育', '就业', '社会保障', '生育', '儿童'],
    sectors: ['医药生物', '社会服务'],
  },
  {
    name: '监管安全',
    keys: ['监管', '安全生产', '执法', '合规', '风险防控', '反垄断', '数据安全', '网络安全', '隐患排查'],
    sectors: ['计算机', '非银金融'],
  },
  {
    name: '生态',
    keys: ['生态', '环保', '污染防治', '碳排放', '绿色低碳', '节能', '碳达峰', '碳中和'],
    sectors: ['环保', '公用事业'],
  },
];

const POLICY_KIND_ORDER = ['条例', '规定', '办法', '细则', '意见', '通知', '批复', '决定', '公告', '规划', '纲要', '方案', '规则', '指引', '清单'];

const DECISION_VERB = /(提出|要求|明确|部署|决定|推动|加快|支持|鼓励|严禁|禁止|不得|实施|建立|健全|完善|到20\d{2}年|出台|取消|下调|上调|扩大|试点|给予|落实)/;

const MEDIA_KEYS = ['政策', '条例', '意见', '通知', '规划', '方案', '改革', '试点', '补贴', '监管', '降准', '降息', '货币政策', '财政', '人工智能', '大模型', '算力', '芯片', '半导体', '会议', '论坛', '峰会', '大会', '印发', '部署', '数据要素', '新质生产力', '外贸', '消费', '产业'];
const MEDIA_NOISE = ['开盘', '收盘', '涨跌幅', '龙虎榜', '解禁', '涨停', '跌停', '盘中', '净流入', 'ETF', '基金净值', '分红', '配股', '股东大会', '股价', '个股', '午评', '收评', '换手率'];

const SOURCE_PRIORITY = ['gov', 'pboc', 'stats', 'sse', 'sina', 'eastmoney', 'infoq', 'oschina', 'ithome'];

async function fetchPolicyText(url, options = {}) {
  const {
    referer = '',
    accept = 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
    encoding = 'utf8',
  } = options;
  let lastError = null;
  for (let attempt = 0; attempt < 2; attempt += 1) {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), POLICY_TIMEOUT_MS);
    try {
      const headers = { ...HEADERS, Accept: accept };
      if (referer) headers.Referer = referer;
      const response = await fetch(url, { signal: controller.signal, headers });
      if (!response.ok) throw new Error(`HTTP ${response.status}`);
      const buffer = await response.arrayBuffer();
      return new TextDecoder(encoding).decode(buffer);
    } catch (error) {
      lastError = error;
      if (attempt === 0) await new Promise((resolve) => setTimeout(resolve, 500));
    } finally {
      clearTimeout(timer);
    }
  }
  throw lastError || new Error('fetch failed');
}

function normalizeDate(value) {
  const match = /(\d{4})[.\-/](\d{1,2})[.\-/](\d{1,2})/.exec(String(value || ''));
  if (!match) return '';
  return `${match[1]}-${match[2].padStart(2, '0')}-${match[3].padStart(2, '0')}`;
}

function collapseSpace(value) {
 return String(value || '').replace(/\s+/g, ' ').trim();
}

function uniqueList(list) {
  return [...new Set(list.filter(Boolean))];
}

function matchFields(text) {
  const fields = [];
  for (const rule of POLICY_FIELD_RULES) {
    if (rule.keys.some((key) => text.includes(key))) fields.push(rule.name);
  }
  return fields.slice(0, 3);
}

function sectorsOfFields(fields) {
  const sectors = [];
  for (const field of fields) {
    const rule = POLICY_FIELD_RULES.find((item) => item.name === field);
    if (rule) sectors.push(...rule.sectors);
  }
  return uniqueList(sectors).slice(0, 5);
}

function kindOf(title, section) {
  for (const kind of POLICY_KIND_ORDER) {
    if (title.includes(kind)) return kind;
  }
  if (/会议|论坛|峰会|大会/.test(title)) return '会议';
  if (section === '政策解读') return '解读';
  return '其他';
}

function strengthOf(item) {
  const no = item.docNo || '';
  if (/^国令/.test(no) || /^国发/.test(no) || /^国办发/.test(no)) return 5;
  if (/^(国函|国办函)/.test(no)) return 4;
  if (item.section === '政策解读' || item.kind === '解读') return 2;
  if (item.section === '国务院公报') return 4;
  if ((item.org || '').includes('国务院')) return 4;
  if (no) return 3;
  return 3;
}

function keyPointsOf(text) {
  if (!text) return [];
  const sentences = String(text)
    .split(/[。；;！？\n]/)
    .map((part) => part.trim())
    .filter((part) => part.length >= 8);
  const hits = sentences.filter((part) => DECISION_VERB.test(part));
  hits.sort((a, b) => b.length - a.length);
  return hits.slice(0, 8);
}

function targetsOf(text) {
  if (!text) return [];
  const out = [];
  const push = (value, kind) => {
    const textValue = value.trim();
    if (!textValue || out.some((item) => item.text === textValue)) return;
    out.push({ text: textValue, kind });
  };
  for (const match of String(text).matchAll(/到20\d{2}年[^，。；]{0,24}/g)) push(match[0], '时间节点');
  for (const match of String(text).matchAll(/20\d{2}年底前[^，。；]{0,20}/g)) push(match[0], '时间节点');
  for (const match of String(text).matchAll(/\d+(?:\.\d+)?%[^，。；]{0,16}/g)) push(match[0], '比例');
  for (const match of String(text).matchAll(/\d+(?:\.\d+)?(?:万亿|亿元|万元|亿|万)[^，。；]{0,16}/g)) push(match[0], '金额');
  return out.slice(0, 6);
}

function makePolicyItem(raw) {
  const title = collapseSpace(cleanText(raw.title || ''));
  const summary = collapseSpace(cleanText(raw.summary || '')).slice(0, 400);
  const text = `${title} ${summary}`;
  const fields = matchFields(text);
  const kind = kindOf(title, raw.section);
  const item = {
    id: raw.id,
    sourceId: raw.sourceId,
    source: raw.source,
    section: raw.section || '',
    title,
    url: raw.url || '',
    org: collapseSpace(raw.org || ''),
    docNo: collapseSpace(raw.docNo || ''),
    pubDate: raw.pubDate || '',
    summary,
    body: '',
    kind,
    strength: 3,
    relevance: raw.relevance != null ? raw.relevance : 4,
    tags: fields,
    sectors: sectorsOfFields(fields),
    keyPoints: keyPointsOf(summary),
    targets: targetsOf(summary),
    event: raw.event || '',
    bodyAllowed: raw.bodyAllowed !== false,
  };
  item.strength = strengthOf(item);
  return item;
}

function parseGovLibrary(text, options = {}) {
  const json = JSON.parse(text);
  const catMap = json && json.searchVO && json.searchVO.catMap;
  if (!catMap) throw new Error('gov payload invalid');
  const items = [];
  for (const [cat, value] of Object.entries(catMap)) {
    const list = value && value.listVO;
    if (!Array.isArray(list)) continue;
    for (const row of list) {
      const title = cleanText(row.title || '');
      const url = row.url || '';
      if (!title || !url) continue;
      const pubDate =
        normalizeDate(row.pubtimeStr) ||
        (row.pubtime ? beijingDateKey(new Date(row.pubtime)) : '');
      items.push(
        makePolicyItem({
          id: `${options.prefix || 'gov'}-${cat}-${row.id || url}`,
          sourceId: options.sourceId || 'gov',
          source: options.sourceName || '中国政府网政策库',
          section: GOV_CAT_LABEL[cat] || cat,
          title,
          url,
          org: row.puborg,
          docNo: row.pcode,
          pubDate,
          summary: row.summary,
          relevance: 5,
        }),
      );
    }
  }
  return items;
}

function parseStats(html) {
  const items = [];
  const blocks = html.match(/<li[^>]*>[\s\S]{0,1500}?<\/li>/gi) || [];
  for (const block of blocks) {
    const href = /href="([^"]*t\d{8}_\d+\.html)"/i.exec(block);
    if (!href) continue;
    const titleMatch = /title=['"]([^'"]+)['"]/i.exec(block);
    const textMatch = />([^<>]{8,80})</.exec(block.replace(/<a[\s\S]*?<\/a>/gi, ''));
    const dateMatch = /(20\d{2}-\d{2}-\d{2})/.exec(block);
    const title = collapseSpace(cleanText(titleMatch ? titleMatch[1] : textMatch ? textMatch[1] : ''));
    if (!title) continue;
    let url = href[1];
    try {
      url = new URL(url, 'https://www.stats.gov.cn/sj/zxfb/').href;
    } catch (_) {
      continue;
    }
    items.push(
      makePolicyItem({
        id: `stats-${href[1].replace(/[^\w]+/g, '-')}`,
        sourceId: 'stats',
        source: '国家统计局',
        section: '数据发布',
        title,
        url,
        org: '国家统计局',
        pubDate: normalizeDate(dateMatch ? dateMatch[1] : ''),
      }),
    );
  }
  return items;
}

function parseSse(html) {
  const items = [];
  const seen = new Set();
  const regex = /<a[^>]*href="(\/aboutus\/mediacenter\/hotandd\/c\/c_(\d{8})_\d+\.shtml)"[^>]*title="([^"]+)"/gi;
  for (const match of html.matchAll(regex)) {
    const title = collapseSpace(cleanText(match[3]));
    if (!title || seen.has(title)) continue;
    seen.add(title);
    const date = match[2];
    items.push(
      makePolicyItem({
        id: `sse-${match[1].replace(/[^\w]+/g, '-')}`,
        sourceId: 'sse',
        source: '上海证券交易所',
        section: '热点动态',
        title,
        url: `https://www.sse.com.cn${match[1]}`,
        org: '上海证券交易所',
        pubDate: `${date.slice(0, 4)}-${date.slice(4, 6)}-${date.slice(6, 8)}`,
      }),
    );
  }
  return items;
}

function rssText(value) {
  return collapseSpace(
    cleanText(
      String(value || '')
        .replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, '$1')
        .replace(/&lt;[^&]{0,400}?&gt;/g, ' ')
        .replace(/<[^>]{0,400}>/g, ' '),
    ),
  );
}

function parseRss(text) {
  let blocks = [...text.matchAll(/<item\b[\s\S]*?<\/item>/gi)].map((match) => match[0]);
  if (blocks.length === 0) {
    blocks = [...text.matchAll(/<entry\b[\s\S]*?<\/entry>/gi)].map((match) => match[0]);
  }
  const rows = [];
  for (const block of blocks) {
    const pick = (tag) => {
      const match = new RegExp(`<${tag}[^>]*>([\\s\\S]*?)</${tag}>`, 'i').exec(block);
      return match ? rssText(match[1]) : '';
    };
    let link = pick('link');
    if (!link || link.startsWith('<')) {
      const href = /<link[^>]*href=["']([^"']+)["']/i.exec(block);
      link = href ? href[1] : '';
    }
    const title = pick('title');
    if (!title || !link) continue;
    rows.push({
      title,
      link: link.replace(/&amp;/g, '&'),
      description: pick('description') || pick('summary') || pick('content'),
      date:
        normalizeDate(pick('pubDate')) ||
        normalizeDate(pick('published')) ||
        normalizeDate(pick('updated')) ||
        beijingDateKey(new Date()),
    });
  }
  return rows;
}

function mediaScore(text, threshold) {
  let score = 0;
  for (const key of MEDIA_KEYS) if (text.includes(key)) score += 1;
  for (const key of MEDIA_NOISE) if (text.includes(key)) score -= 1.2;
  return score >= threshold;
}

function mediaItem(raw) {
  const title = collapseSpace(cleanText(raw.title || ''));
  const summary = collapseSpace(cleanText(raw.summary || '')).slice(0, 240);
  const text = `${title} ${summary}`;
  if (!title) return null;
  if (!mediaScore(text, raw.threshold || 1.4)) return null;
  return makePolicyItem({
    id: raw.id,
    sourceId: raw.sourceId,
    source: raw.source,
    section: raw.section || '',
    title,
    url: raw.url || '',
    org: raw.org || '',
    pubDate: raw.pubDate || '',
    summary,
    relevance: 3,
    bodyAllowed: false,
  });
}

async function fetchGovLibrary() {
  const items = [];
  for (const page of [1, 2]) {
    const url =
      'https://sousuo.www.gov.cn/search-gov/data?t=zhengcelibrary&q=&timetype=timeqb' +
      `&sort=pubtime&sortType=1&searchfield=title&p=${page}&n=50&type=gwyzcwjk`;
    try {
      const text = await fetchPolicyText(url, {
        accept: 'application/json, text/plain, */*',
        referer: 'https://www.gov.cn/zhengce/zhengceku/',
      });
      items.push(...parseGovLibrary(text));
    } catch (error) {
      if (page === 1) throw error;
    }
  }
  return items;
}

async function fetchPboc() {
  const url =
    'https://sousuo.www.gov.cn/search-gov/data?t=zhengcelibrary&q=' +
    `${encodeURIComponent('中国人民银行')}&timetype=timeqb&sort=pubtime&sortType=1` +
    '&searchfield=title&p=1&n=30&type=gwyzcwjk';
  const text = await fetchPolicyText(url, {
    accept: 'application/json, text/plain, */*',
    referer: 'https://www.gov.cn/zhengce/zhengceku/',
  });
  return parseGovLibrary(text, {
    prefix: 'pboc',
    sourceId: 'pboc',
    sourceName: '中国人民银行（政策文件）',
  }).filter(
    (item) => item.org.includes('中国人民银行') || item.title.includes('中国人民银行'),
  );
}

async function fetchStats() {
  const html = await fetchPolicyText('https://www.stats.gov.cn/sj/zxfb/', {
    referer: 'https://www.stats.gov.cn/',
  });
  return parseStats(html);
}

async function fetchSse() {
  const html = await fetchPolicyText('https://www.sse.com.cn/aboutus/mediacenter/hotandd/', {
    referer: 'https://www.sse.com.cn/',
  });
  return parseSse(html);
}

async function fetchFlashMedia(sourceId) {
  const feed = await getFeed(120);
  const rows = [];
  for (const row of feed.items || []) {
    const provider =
      row.provider === 'eastmoney' ? 'eastmoney' : row.provider === 'sina' ? 'sina' : '';
    if (provider !== sourceId) continue;
    const item = mediaItem({
      id: `media-${row.id}`,
      sourceId: provider,
      source: row.source || '财经快讯',
      section: '快讯',
      title: row.title || row.content || '',
      summary: row.content || '',
      url: row.url || '',
      pubDate: row.time ? beijingDateKey(row.time) : '',
      threshold: 1.4,
    });
    if (item) rows.push(item);
  }
  return rows;
}

async function fetchOschina() {
  const xml = await fetchPolicyText('https://www.oschina.net/news/rss', {
    referer: 'https://www.oschina.net/',
  });
  const rows = parseRss(xml);
  return rows
    .map((row) =>
      mediaItem({
        id: `oschina-${row.link.replace(/[^\w]+/g, '-')}`,
        sourceId: 'oschina',
        source: '开源中国',
        section: '技术资讯',
        title: row.title,
        summary: row.description,
        url: row.link,
        pubDate: row.date,
        threshold: 0.8,
      }),
    )
    .filter(Boolean);
}

async function fetchInfoq() {
  const xml = await fetchPolicyText('https://www.infoq.cn/feed', {
    referer: 'https://www.infoq.cn/',
  });
  const rows = parseRss(xml);
  return rows
    .map((row) =>
      mediaItem({
        id: `infoq-${row.link.replace(/[^\w]+/g, '-')}`,
        sourceId: 'infoq',
        source: 'InfoQ 中国',
        section: '技术资讯',
        title: row.title,
        summary: row.description,
        url: row.link,
        pubDate: row.date,
        threshold: 0.8,
      }),
    )
    .filter(Boolean);
}

async function fetchIthome() {
  const xml = await fetchPolicyText('https://www.ithome.com/rss/', {
    referer: 'https://www.ithome.com/',
  });
  const rows = parseRss(xml);
  return rows
    .map((row) =>
      mediaItem({
        id: `ithome-${row.link.replace(/[^\w]+/g, '-')}`,
        sourceId: 'ithome',
        source: 'IT之家',
        section: '技术资讯',
        title: row.title,
        summary: row.description,
        url: row.link,
        pubDate: row.date,
        threshold: 0.8,
      }),
    )
    .filter(Boolean);
}

const POLICY_SOURCES = [
  { id: 'gov', name: '中国政府网政策库', run: fetchGovLibrary },
  { id: 'pboc', name: '中国人民银行', run: fetchPboc },
  { id: 'stats', name: '国家统计局', run: fetchStats },
  { id: 'sse', name: '上海证券交易所', run: fetchSse },
  { id: 'sina', name: '新浪财经 7×24', run: () => fetchFlashMedia('sina') },
  { id: 'eastmoney', name: '东方财富快讯', run: () => fetchFlashMedia('eastmoney') },
  { id: 'infoq', name: 'InfoQ 中国', run: fetchInfoq },
  { id: 'oschina', name: '开源中国', run: fetchOschina },
  { id: 'ithome', name: 'IT之家', run: fetchIthome },
];

const policyLastGood = new Map();
let policyCache = null;
let policyCachedAt = 0;
let policyInflight = null;
const policyBodyCache = new Map();

async function loadPolicySource(source) {
  const startedAt = Date.now();
  try {
    const raw = await source.run();
    const items = raw
      .filter((item) => item && item.title && item.pubDate)
      .slice(0, 240);
    policyLastGood.set(source.id, items);
    return {
      status: {
        id: source.id,
        name: source.name,
        ok: true,
        count: items.length,
        ms: Date.now() - startedAt,
      },
      items,
    };
  } catch (error) {
    const fallback = policyLastGood.get(source.id) || [];
    return {
      status: {
        id: source.id,
        name: source.name,
        ok: false,
        count: fallback.length,
        stale: fallback.length > 0,
        error: String(error && error.message ? error.message : error),
        ms: Date.now() - startedAt,
      },
      items: fallback,
    };
  }
}

function mergePolicyItems(items) {
  const byKey = new Map();
  for (const item of items) {
    const key = item.title
      .replace(/[\s【】\[\]（）()《》〈〉"'“”‘’·:：,，。.、!！?？\-—_|/\\]/g, '')
      .slice(0, 40);
    if (!key) continue;
    const existing = byKey.get(key);
    if (!existing) {
      byKey.set(key, item);
      continue;
    }
    const rankA = SOURCE_PRIORITY.indexOf(existing.sourceId);
    const rankB = SOURCE_PRIORITY.indexOf(item.sourceId);
    const higher = rankB >= 0 && (rankA < 0 || rankB < rankA) ? item : existing;
    const lower = higher === item ? existing : item;
    higher.summary = higher.summary || lower.summary;
    higher.org = higher.org || lower.org;
    higher.docNo = higher.docNo || lower.docNo;
    higher.url = higher.url || lower.url;
    higher.body = higher.body || lower.body;
    byKey.set(key, higher);
  }
  return [...byKey.values()].sort(
    (a, b) =>
      (b.pubDate || '').localeCompare(a.pubDate || '') || b.strength - a.strength,
  );
}

function statusOf(start, end, todayKey) {
  if (start <= todayKey && end >= todayKey) return '进行中';
  if (end < todayKey) return '已结束';
  return '未召开';
}

function cityOf(text) {
  const cities = ['北京', '上海', '广州', '深圳', '杭州', '福州', '厦门', '成都', '南京', '武汉', '乌镇', '博鳌', '石家庄', '天津', '重庆', '青岛', '大连'];
  return cities.find((city) => text.includes(city)) || '';
}

const RECURRING_MEETINGS = [
  {
    id: 'recurring-cewc',
    name: '中央经济工作会议',
    month: 12,
    day: 15,
    span: 2,
    city: '北京',
    host: '中共中央、国务院',
    agenda: ['定调次年经济政策', '财政与货币政策取向'],
    basis: '历年多在 12 月中旬召开，具体日期以官方通稿为准',
  },
  {
    id: 'recurring-npc',
    name: '全国两会（全国人大、全国政协）',
    month: 3,
    day: 5,
    span: 9,
    city: '北京',
    host: '全国人大、全国政协',
    agenda: ['政府工作报告', '年度经济与社会目标'],
    basis: '历年 3 月上旬开幕，具体日期以官方公告为准',
  },
  {
    id: 'recurring-politburo',
    name: '中央政治局会议（经济形势分析）',
    month: 12,
    day: 8,
    span: 1,
    city: '北京',
    host: '中共中央政治局',
    agenda: ['分析经济形势', '部署次年经济工作'],
    basis: '通常每季度末月召开经济形势分析会议，以官方通稿为准',
  },
  {
    id: 'recurring-g20',
    name: 'G20 领导人峰会',
    month: 11,
    day: 18,
    span: 2,
    city: '轮值主席国',
    host: 'G20',
    agenda: ['全球经济治理', '贸易与供应链'],
    basis: '历年多在 11 月举行，主办国与日期以官方公告为准',
  },
  {
    id: 'recurring-lpr',
    name: 'LPR 报价发布',
    month: 0,
    day: 20,
    span: 0,
    city: '上海',
    host: '全国银行间同业拆借中心',
    agenda: ['1 年期与 5 年期以上贷款市场报价利率'],
    basis: '每月 20 日（遇节假日顺延）9:15 公布，属常规安排',
  },
];

const INDUSTRY_EVENTS = [
  { name: '陆家嘴论坛', city: '上海', month: 6, day: 18, span: 2, sectors: ['银行', '证券', '保险'], site: 'https://www.lujiazui-forum.com/', agenda: ['金融改革与开放', '资本市场制度'] },
  { name: '金融街论坛年会', city: '北京', month: 10, day: 20, span: 3, sectors: ['银行', '证券'], site: 'https://www.financialstreetforum.com/', agenda: ['金融监管', '金融服务实体'] },
  { name: '世界人工智能大会', city: '上海', month: 7, day: 4, span: 3, sectors: ['人工智能', '算力', '机器人'], site: 'https://www.worldaic.com.cn/', agenda: ['大模型', '智能体', '算力基础设施'] },
  { name: '世界机器人大会', city: '北京', month: 8, day: 8, span: 5, sectors: ['机器人', '机械设备'], site: 'https://www.worldrobotconference.com/', agenda: ['人形机器人', '工业自动化'] },
  { name: '世界互联网大会乌镇峰会', city: '乌镇', month: 11, day: 8, span: 3, sectors: ['计算机', '通信'], site: 'https://www.wicwuzhen.cn/', agenda: ['数字治理', '互联网前沿技术'] },
  { name: '数字中国建设峰会', city: '福州', month: 4, day: 27, span: 3, sectors: ['计算机', '数据要素'], site: 'https://www.szzg.gov.cn/', agenda: ['数据要素', '数字政府'] },
  { name: '中国国际服务贸易交易会（服贸会）', city: '北京', month: 9, day: 2, span: 5, sectors: ['社会服务', '商贸零售'], site: 'https://www.ciftis.org/', agenda: ['服务贸易', '数字服务'] },
  { name: '中国国际进口博览会（进博会）', city: '上海', month: 11, day: 5, span: 6, sectors: ['商贸零售', '跨境电商'], site: 'https://www.ciie.org/', agenda: ['进口贸易', '开放合作'] },
  { name: '中国国际高新技术成果交易会（高交会）', city: '深圳', month: 11, day: 14, span: 5, sectors: ['半导体', '计算机'], site: 'https://www.chtf.com/', agenda: ['科技成果转化'] },
  { name: '云栖大会', city: '杭州', month: 9, day: 17, span: 3, sectors: ['算力', '计算机'], site: 'https://www.yunqi.com/', agenda: ['云计算', '大模型'] },
  { name: '华为全联接大会', city: '上海', month: 9, day: 18, span: 3, sectors: ['通信', '算力'], site: 'https://www.huawei.com/cn/events/huaweiconnect', agenda: ['ICT 基础设施', '行业智能化'] },
  { name: '世界 5G 大会', city: '轮换城市', month: 11, day: 20, span: 3, sectors: ['通信', '电子'], site: 'https://www.w5gc.com/', agenda: ['5G-A', '6G 演进'] },
  { name: '中国计算机大会（CNCC）', city: '轮换城市', month: 10, day: 23, span: 4, sectors: ['计算机'], site: 'https://cncc.ccf.org.cn/', agenda: ['计算技术前沿'] },
  { name: '博鳌亚洲论坛年会', city: '博鳌', month: 3, day: 26, span: 4, sectors: ['宏观经济'], site: 'https://www.boaoforum.org/', agenda: ['亚洲经济一体化'] },
  { name: '中国国际工业博览会', city: '上海', month: 9, day: 23, span: 5, sectors: ['机械设备', '电力设备'], site: 'https://www.ciif-expo.com/', agenda: ['工业母机', '智能制造'] },
  { name: '中国国际数字经济博览会', city: '石家庄', month: 10, day: 24, span: 3, sectors: ['计算机', '通信'], site: 'https://www.cidee.org.cn/', agenda: ['数字经济', '算力网络'] },
];

function addDays(dateKey, days) {
  const time = Date.parse(`${dateKey}T00:00:00+08:00`);
  if (!Number.isFinite(time)) return dateKey;
  return beijingDateKey(new Date(time + days * POLICY_DAY_MS));
}

function occurrenceOf(month, day, todayKey) {
  const year = Number(todayKey.slice(0, 4));
  const safeDay = Math.min(day, 28);
  for (const candidateYear of [year, year + 1]) {
    const date = `${candidateYear}-${String(month).padStart(2, '0')}-${String(safeDay).padStart(2, '0')}`;
    if (date >= todayKey) return date;
  }
  return `${year + 1}-${String(month).padStart(2, '0')}-${String(safeDay).padStart(2, '0')}`;
}

function recurrenceFrom(month, day, todayKey) {
  if (month > 0) return occurrenceOf(month, day, todayKey);
  // LPR：每月 20 日，已过则取下月
  const year = Number(todayKey.slice(0, 4));
  const thisMonth = todayKey.slice(0, 7);
  const candidate = `${thisMonth}-${String(day).padStart(2, '0')}`;
  if (candidate >= todayKey) return candidate;
  const nextMonthIndex = Number(todayKey.slice(5, 7)) % 12;
  const nextYear = Number(todayKey.slice(5, 7)) === 12 ? year + 1 : year;
  return `${nextYear}-${String(nextMonthIndex + 1).padStart(2, '0')}-${String(day).padStart(2, '0')}`;
}

function recurringMeetings(todayKey) {
  return RECURRING_MEETINGS.map((event) => {
    const start = recurrenceFrom(event.month, event.day, todayKey);
    const end = addDays(start, event.span);
    return {
      id: event.id,
      type: 'gov',
      name: event.name,
      start,
      end,
      city: event.city,
      host: event.host,
      agenda: event.agenda,
      sectors: [],
      status: statusOf(start, end, todayKey),
      confidence: { label: '惯例推算', basis: event.basis },
      decisions: [],
      reports: [],
      url: '',
    };
  });
}

function meetingMeetings(allItems, todayKey) {
  const groups = new Map();
  for (const item of allItems) {
    if (!/(会议|论坛|峰会|大会|年会|博览会|研讨会|座谈会)/.test(item.title)) continue;
    const key = item.title.replace(/[\s【】《》…：:]/g, '').slice(0, 26);
    if (!groups.has(key)) groups.set(key, []);
    groups.get(key).push(item);
  }
  const meetings = [];
  for (const [key, rows] of groups) {
    const sorted = rows
      .slice()
      .sort((a, b) => (b.pubDate || '').localeCompare(a.pubDate || ''));
    const main = sorted[0];
    const date = main.pubDate || todayKey;
    // 通稿发布即代表会议已经发生；仅标题明确「正在/进行中」时才保留进行中状态。
    const meetingStatus =
      date < todayKey || !/正在|进行中/.test(main.title) ? '已结束' : '进行中';
    meetings.push({
      id: `meeting-${key}`,
      type: 'gov',
      name: main.title,
      start: date,
      end: date,
      city: cityOf(`${main.title} ${main.summary}`),
      host: main.org || main.source,
      agenda: main.tags.slice(0, 3),
      sectors: main.sectors.slice(0, 4),
      status: meetingStatus,
      confidence: {
        label: '已确认',
        basis: `来源于 ${main.source} 公开通稿（${date}）`,
      },
      decisions:
        main.keyPoints.length > 0
          ? main.keyPoints
          : main.summary
            ? [main.summary.slice(0, 120)]
            : [],
      reports: sorted.slice(0, 5).map((row) => ({
        title: row.title,
        url: row.url,
        source: row.source,
        date: row.pubDate,
      })),
      url: main.url,
    });
  }
  return meetings;
}

function industryEvents(allItems, todayKey) {
  const year = Number(todayKey.slice(0, 4));
  const list = [];
  for (const event of INDUSTRY_EVENTS) {
    for (const eventYear of [year, year + 1]) {
      const start = `${eventYear}-${String(event.month).padStart(2, '0')}-${String(Math.min(event.day, 28)).padStart(2, '0')}`;
      const end = addDays(start, event.span);
      const reports = allItems.filter((item) => {
        if (!item.title.includes(event.name.replace(/（.*?）/g, ''))) return false;
        return Math.abs(Date.parse(`${item.pubDate}T00:00:00+08:00`) - Date.parse(`${start}T00:00:00+08:00`)) <= 10 * POLICY_DAY_MS;
      });
      const confirmed = reports.some((item) => /开幕|举行|召开|闭幕|发布/.test(item.title));
      list.push({
        id: `industry-${event.name}-${eventYear}`,
        type: 'industry',
        name: event.name,
        start,
        end,
        city: event.city,
        host: event.site.replace(/^https?:\/\//, '').split('/')[0],
        agenda: event.agenda,
        sectors: event.sectors,
        status: statusOf(start, end, todayKey),
        confidence: confirmed
          ? { label: '已确认', basis: '已有公开报道确认本届会期' }
          : { label: '惯例推算', basis: '按历年举办月份推算，具体会期以官网公告为准' },
        website: event.site,
        decisions: [],
        reports: reports.slice(0, 5).map((item) => ({
          title: item.title,
          url: item.url,
          source: item.source,
          date: item.pubDate,
        })),
      });
    }
  }
  return list.sort((a, b) => {
    const weight = { 进行中: 0, 未召开: 1, 已结束: 2 };
    const diff = weight[a.status] - weight[b.status];
    if (diff !== 0) return diff;
    return a.status === '已结束' ? b.start.localeCompare(a.start) : a.start.localeCompare(b.start);
  });
}

function evidenceOf(items, limit) {
  return items
    .filter((item) => item.url)
    .slice(0, limit)
    .map((item) => ({
      id: item.id,
      title: item.title,
      url: item.url,
      source: item.source,
      date: item.pubDate,
    }));
}

function fieldStatsOf(items) {
  const counts = new Map();
  const sectorCounts = new Map();
  for (const item of items) {
    for (const tag of item.tags) counts.set(tag, (counts.get(tag) || 0) + 1);
    for (const sector of item.sectors) {
      sectorCounts.set(sector, (sectorCounts.get(sector) || 0) + 1);
    }
  }
  const total = [...counts.values()].reduce((sum, value) => sum + value, 0) || 1;
  const fields = [...counts.entries()]
    .sort((a, b) => b[1] - a[1])
    .map(([name, count]) => ({
      name,
      count,
      share: Math.round((count / total) * 1000) / 10,
    }));
  const sectors = [...sectorCounts.entries()]
    .sort((a, b) => b[1] - a[1])
    .map(([name, count]) => ({ name, count }));
  return { fields, sectors };
}

function buildConclusions(items, previous, meetings, events, range, todayKey) {
  const conclusions = [];
  const sorted = items.slice().sort((a, b) => b.strength - a.strength);
  const { fields, sectors } = fieldStatsOf(items);

  const comparable = previous.length >= 20 && previous.length >= items.length * 0.5;
  const delta = comparable
    ? Math.round(((items.length - previous.length) / previous.length) * 1000) / 10
    : null;
  conclusions.push({
    id: 'conclusion-density',
    type: 'density',
    title: '政策发布密度',
    metric: `${items.length} 条`,
    detail: !comparable
      ? `近 ${range} 天共采集 ${items.length} 条决策与会议信息；上期仅 ${previous.length} 条、覆盖不足，暂不做环比。`
      : `近 ${range} 天 ${items.length} 条，上一周期 ${previous.length} 条，环比 ${delta >= 0 ? '+' : ''}${delta}%。`,
    basis: '按发布日期统计已去重的政策、文件与会议通稿条数，媒体快讯已做相关性过滤。',
    confidence: comparable ? '高' : '中',
    evidence: evidenceOf(sorted, 3),
  });

  const topFields = fields.slice(0, 3);
  conclusions.push({
    id: 'conclusion-fields',
    type: 'fields',
    title: '议题集中度',
    metric: topFields.length ? topFields.map((f) => f.name).join('、') : '暂无',
    detail: topFields.length
      ? `Top3 领域为 ${topFields.map((f) => `${f.name}（${f.count} 条，占 ${f.share}%）`).join('、')}。`
      : '当前时间范围内没有可统计的领域标签。',
    basis: '标题与摘要命中领域关键词后打标，单条最多 3 个领域，按命中条数统计占比。',
    confidence: items.length >= 30 ? '高' : '中',
    evidence: evidenceOf(sorted, 3),
  });

  const highLevel = sorted.filter((item) => item.strength >= 4);
  conclusions.push({
    id: 'conclusion-strength',
    type: 'strength',
    title: '最高层级决策',
    metric: `${highLevel.length} 条`,
    detail: highLevel.length
      ? `强度 ≥4 的文件包括：${highLevel.slice(0, 3).map((item) => item.title).join('；')}。`
      : '本期没有强度 ≥4 的国务院层级文件，以部委与地方发布为主。',
    basis: '决策强度按发文机关与文号层级评分：国务院令/国发/国办发为 5，国函为 4，部委文件为 3。',
    confidence: '高',
    evidence: evidenceOf(highLevel, 4),
  });

  const ruleKinds = ['条例', '规定', '办法', '细则', '规划', '纲要', '规则'];
  const execKinds = ['通知', '批复', '意见', '方案', '决定', '公告', '指引', '清单'];
  const ruleCount = items.filter((item) => ruleKinds.includes(item.kind)).length;
  const execCount = items.filter((item) => execKinds.includes(item.kind)).length;
  conclusions.push({
    id: 'conclusion-structure',
    type: 'structure',
    title: '文件结构',
    metric: `规则类 ${ruleCount} / 执行类 ${execCount}`,
    detail: ruleCount + execCount === 0
      ? '当前样本无法区分规则类与执行类文件。'
      : `规则类文件（条例/办法/规划等）${ruleCount} 条，执行类文件（通知/意见/批复等）${execCount} 条，规则类占比 ${Math.round((ruleCount / Math.max(1, ruleCount + execCount)) * 100)}%。`,
    basis: '按标题文种后缀归类：规则类侧重制度约束，执行类侧重落地安排。',
    confidence: '高',
    evidence: evidenceOf(items.filter((item) => ruleKinds.includes(item.kind)), 2),
  });

  const targetItems = items.filter((item) => item.targets.length > 0);
  const targetTotal = targetItems.reduce((sum, item) => sum + item.targets.length, 0);
  const sample = targetItems[0];
  conclusions.push({
    id: 'conclusion-targets',
    type: 'targets',
    title: '可验证量化目标',
    metric: `${targetTotal} 项`,
    detail: targetTotal === 0
      ? '本期未从公开摘要中提取到时间节点、比例或金额类目标。'
      : `从 ${targetItems.length} 条文件中提取 ${targetTotal} 项量化目标，例如：${(sample ? sample.targets.slice(0, 3).map((t) => t.text) : []).join('；')}。`,
    basis: '用正则从标题与摘要中提取时间节点、百分比与金额，仅作线索，具体口径以原文为准。',
    confidence: targetTotal >= 5 ? '中' : '低',
    evidence: evidenceOf(targetItems, 3),
  });

  const ongoing = meetings.filter((item) => item.status === '进行中');
  const upcoming = meetings
    .filter((item) => item.status === '未召开')
    .sort((a, b) => a.start.localeCompare(b.start));
  conclusions.push({
    id: 'conclusion-meetings',
    type: 'meetings',
    title: '进行中的会议 / 下一个关键节点',
    metric: `${ongoing.length} 个进行中`,
    detail: ongoing.length > 0
      ? `进行中：${ongoing.map((item) => `${item.name}（${item.status}）`).join('、')}。`
      : upcoming.length > 0
        ? `当前无进行中会议，下一个节点为 ${upcoming[0].name}（${upcoming[0].start}，${upcoming[0].confidence.label}）。`
        : '时间轴中暂无进行中或待召开的会议。',
    basis: '会议状态由公开通稿日期与官方日程推算，标注“惯例推算”的场次需以官方公告为准。',
    confidence: '中',
    evidence: evidenceOf(sorted.filter((item) => /会议|论坛|峰会|大会/.test(item.title)), 3),
  });

  const horizon = addDays(todayKey, 95);
  const futureEvents = events.filter((item) => item.status !== '已结束');
  const nearEvents = futureEvents.filter((item) => item.start <= horizon);
  conclusions.push({
    id: 'conclusion-events',
    type: 'events',
    title: '未来行业大会',
    metric: `${futureEvents.length} 场`,
    detail: futureEvents.length
      ? `已收录 ${futureEvents.length} 场未开幕行业大会（未来 90 天内 ${nearEvents.length} 场），最近为 ${futureEvents[0].name}（${futureEvents[0].start}，${futureEvents[0].city}）。`
      : '暂未收录未开幕的行业大会场次。',
    basis: '行业大会来自公开年度会议清单，会期按历年月份推算，并已用同源报道做交叉验证。',
    confidence: '中',
    evidence: evidenceOf(
      items.filter((item) => /论坛|峰会|大会|博览/.test(item.title)),
      2,
    ),
  });

  conclusions.push({
    id: 'conclusion-sectors',
    type: 'sectors',
    title: '关联板块热度',
    metric: sectors.length ? `${sectors[0].name} ${sectors[0].count} 次` : '暂无',
    detail: sectors.length
      ? `被提及最多的关联板块：${sectors.slice(0, 3).map((item) => `${item.name}（${item.count} 次）`).join('、')}。仅统计政策文本映射板块，不代表涨跌方向。`
      : '当前时间范围内政策文本未映射到具体板块。',
    basis: '领域标签映射到申万一级/主题板块后统计提及次数，不含行情涨跌。',
    confidence: '中',
    evidence: evidenceOf(sorted, 3),
  });

  return conclusions;
}

const EASING_HINT = /(降准|降息|下调|再贷款|扩大|增加|支持|鼓励|补贴|减税降费|放宽|逆回购|流动性|优惠|贴息|促进|培育|壮大|便利|试点|开放|保障|提质|扩容|减免|奖补)/;
const TIGHTEN_HINT = /(上调|收紧|从严|整治|严查|查处|处罚|问责|整改|清理|取缔|限制|压降|严控|风险防控|去产能|禁止|严禁)/;

function countHits(items, regex) {
  let count = 0;
  for (const item of items) {
    if (regex.test(`${item.title} ${item.summary}`)) count += 1;
  }
  return count;
}

/// 大局观判断：只由已采集条目的关键词、文件层级、结构与会议日程按规则推导，
/// 每条判断都带可核对的数字与证据，不做指数或个股预测。
function buildOutlook(items, previous, meetings, events, fields, sectors, range) {
  const easing = countHits(items, EASING_HINT);
  const tightening = countHits(items, TIGHTEN_HINT);
  const stanceScore = easing - tightening;
  let stance = '中性';
  if (items.length < 15) {
    stance = '样本不足';
  } else if (easing >= tightening * 1.5 && stanceScore >= 5) {
    stance = '偏支持';
  } else if (tightening >= easing * 1.5 && -stanceScore >= 5) {
    stance = '偏约束';
  }

  const highLevel = items.filter((item) => item.strength >= 4).length;
  const highShare = items.length === 0 ? 0 : Math.round((highLevel / items.length) * 100);
  const ruleKinds = ['条例', '规定', '办法', '细则', '规划', '纲要', '规则'];
  const execKinds = ['通知', '批复', '意见', '方案', '决定', '公告', '指引', '清单'];
  const ruleCount = items.filter((item) => ruleKinds.includes(item.kind)).length;
  const execCount = items.filter((item) => execKinds.includes(item.kind)).length;
  const structureLabel = ruleCount >= execCount ? '制度规则为主' : '执行落地为主';
  // 上期样本明显少于本期时，说明历史抓取深度不足，不做环比以免给出误导性增速。
  const comparable = previous.length >= 20 && previous.length >= items.length * 0.5;
  const delta = comparable
    ? Math.round(((items.length - previous.length) / previous.length) * 1000) / 10
    : null;

  const topFields = fields.slice(0, 3);
  const ongoing = meetings.filter((item) => item.status === '进行中');
  const nextNode = [...meetings, ...events]
    .filter((item) => item.status !== '已结束')
    .sort((a, b) => a.start.localeCompare(b.start))[0];

  const headline = stance === '样本不足'
    ? `样本不足：近 ${range} 天仅 ${items.length} 条可用于判断`
    : `${stance}：${topFields.length ? topFields.map((field) => field.name).join('、') : '暂无主导议题'} 是主要抓手，${structureLabel}`;

  const sentences = [];
  sentences.push(
    `近 ${range} 天共采集 ${items.length} 条决策与会议信息` +
      (delta === null ? '（上期样本覆盖不足，暂不做环比）。' : `，环比 ${delta >= 0 ? '+' : ''}${delta}%。`),
  );
  sentences.push(
    `强度≥4 的中央与部委文件 ${highLevel} 条，占 ${highShare}%；规则类 ${ruleCount} 条、执行类 ${execCount} 条，整体处于${structureLabel}的阶段。`,
  );
  if (topFields.length > 0) {
    sentences.push(
      `议题集中在 ${topFields.map((field) => `${field.name}（${field.count} 条，占 ${field.share}%）`).join('、')}` +
        (sectors.length > 0
          ? `，对应板块提及最多的是 ${sectors.slice(0, 2).map((sector) => `${sector.name}（${sector.count} 次）`).join('、')}。`
          : '。'),
    );
  }
  sentences.push(
    `文本中支持类表述命中 ${easing} 条、约束类表述命中 ${tightening} 条（差值 ${stanceScore >= 0 ? '+' : ''}${stanceScore}），据此判断政策取向为${stance}。`,
  );
  if (ongoing.length > 0) {
    sentences.push(`当前有 ${ongoing.length} 个会议正在进行：${ongoing.slice(0, 2).map((item) => item.name).join('、')}。`);
  }
  if (nextNode) {
    sentences.push(`下一个关键节点是 ${nextNode.name}（${nextNode.start}，${nextNode.confidence.label}）。`);
  }
  sentences.push('以上判断由公开文本关键词、文件层级与会议日程按固定规则计算，不预测指数点位与个股涨跌。');

  const drivers = [
    { label: '政策取向', value: `${stance}（${stanceScore >= 0 ? '+' : ''}${stanceScore}）`, note: `支持类 ${easing} 条 / 约束类 ${tightening} 条` },
    { label: '政策力度', value: `${highLevel} 条`, note: `强度≥4，占全部条目 ${highShare}%` },
    { label: '发布节奏', value: delta === null ? '样本不足' : `${delta >= 0 ? '+' : ''}${delta}%`, note: `本期 ${items.length} 条，上期 ${previous.length} 条${delta === null ? '（上期覆盖不足）' : ''}` },
    { label: '文件结构', value: `${ruleCount} / ${execCount}`, note: `规则类 / 执行类，${structureLabel}` },
    { label: '议题焦点', value: topFields.length ? topFields.map((field) => field.name).join('、') : '暂无', note: '按领域关键词命中条数排序' },
    { label: '会议节奏', value: nextNode ? nextNode.start : '暂无', note: nextNode ? `${nextNode.name}（${nextNode.confidence.label}）` : '时间轴暂无待召开节点' },
  ];

  const risks = [];
  if (tightening >= easing * 0.8 && tightening >= 5) {
    risks.push(`约束类表述（${tightening} 条）与支持类接近，监管与整治类文件可能对相关板块形成短期扰动。`);
  }
  if (delta !== null && delta <= -20) {
    risks.push(`发布密度环比下降 ${Math.abs(delta)}%，政策节奏可能处于观察期，需等待下一批文件确认方向。`);
  }
  if (delta === null) {
    risks.push(`上期仅采集到 ${previous.length} 条，覆盖不足，本期不做环比判断，需积累多次同步后再比较。`);
  }
  if (items.length > 0 && highShare < 10) {
    risks.push(`高强度文件占比仅 ${highShare}%，本期以部委与地方落地安排为主，定调信号有限。`);
  }
  if (items.length < 60) {
    risks.push(`样本量 ${items.length} 条偏少，结论置信度有限，随同步次数增加会重新计算。`);
  }
  risks.push('判断仅基于公开文本与规则，未纳入市场定价、预期差与外部冲击。');

  return {
    stance,
    stanceScore,
    easing,
    tightening,
    headline,
    summary: sentences.join(''),
    drivers,
    risks,
    confidence: items.length >= 120 && previous.length >= 30 ? '高' : items.length >= 40 ? '中' : '低',
    basis: '统计口径：对同一时间范围内去重后的政策与会议条目，按标题与摘要命中支持/约束关键词计数；强度按发文机关与文号层级评分；文件结构按标题文种归类；会议节点取自官方通稿与行业大会日程。',
    evidence: evidenceOf(items.slice().sort((a, b) => b.strength - a.strength), 3),
  };
}

function buildPolicyPayload(allItems, sources, range, updatedAt) {
  const todayKey = beijingDateKey(new Date());
  const today = Date.parse(`${todayKey}T00:00:00+08:00`);
  const start = today - (range - 1) * POLICY_DAY_MS;
  const previousStart = start - range * POLICY_DAY_MS;
  const inWindow = (item, from, to) => {
    if (!item.pubDate) return false;
    const time = Date.parse(`${item.pubDate}T00:00:00+08:00`);
    return Number.isFinite(time) && time >= from && time <= to;
  };

  const rangeItems = allItems.filter((item) => inWindow(item, start, today));
  const previousItems = allItems.filter((item) =>
    inWindow(item, previousStart, start - POLICY_DAY_MS),
  );
  const meetings = [...meetingMeetings(allItems, todayKey), ...recurringMeetings(todayKey)].sort(
    (a, b) => {
      const weight = { 进行中: 0, 未召开: 1, 已结束: 2 };
      const diff = weight[a.status] - weight[b.status];
      if (diff !== 0) return diff;
      return a.status === '已结束' ? b.start.localeCompare(a.start) : a.start.localeCompare(b.start);
    },
  );
  const events = industryEvents(allItems, todayKey);
  const { fields, sectors } = fieldStatsOf(rangeItems);
  const agenda = [...meetings, ...events]
    .filter((item) => item.status !== '已结束')
    .sort((a, b) => a.start.localeCompare(b.start))
    .slice(0, 10)
    .map((item) => ({
      id: item.id,
      name: item.name,
      date: item.start,
      end: item.end,
      status: item.status,
      type: item.type,
      confidence: item.confidence.label,
      city: item.city,
    }));

  return {
    updatedAt: new Date().toISOString(),
    cacheUpdatedAt: updatedAt,
    range,
    nextSyncInSeconds: Math.max(
      0,
      Math.round((POLICY_TTL_MS - (Date.now() - policyCachedAt)) / 1000),
    ),
    intervalSeconds: Math.round(POLICY_TTL_MS / 1000),
    sources,
    kpi: {
      decisionCount: rangeItems.length,
      ongoingMeetings: meetings.filter((item) => item.status === '进行中').length,
      upcomingNodes: agenda.length,
      topField: fields.length ? fields[0].name : '暂无',
      highLevel: rangeItems.filter((item) => item.strength >= 4).length,
    },
    items: rangeItems.slice(0, 300),
    meetings,
    industryEvents: events,
    conclusions: buildConclusions(rangeItems, previousItems, meetings, events, range, todayKey),
    outlook: buildOutlook(rangeItems, previousItems, meetings, events, fields, sectors, range),
    fieldStats: fields,
    sectorStats: sectors,
    agenda,
  };
}

async function getPolicyOverview(range, force) {
  const now = Date.now();
  if (!force && policyCache && now - policyCachedAt < POLICY_TTL_MS) {
    return buildPolicyPayload(policyCache.items, policyCache.status, range, policyCache.updatedAt);
  }
  if (!policyInflight) {
    policyInflight = (async () => {
      const results = await Promise.all(POLICY_SOURCES.map(loadPolicySource));
      const merged = mergePolicyItems(results.flatMap((result) => result.items));
      policyCache = {
        items: merged,
        status: results.map((result) => result.status),
        updatedAt: new Date().toISOString(),
      };
      policyCachedAt = Date.now();
      return policyCache;
    })().finally(() => {
      policyInflight = null;
    });
  }
  const cache = await policyInflight;
  return buildPolicyPayload(cache.items, cache.status, range, cache.updatedAt);
}

function extractArticleBody(html) {
  let region = html
    .replace(/<script[\s\S]*?<\/script>/gi, ' ')
    .replace(/<style[\s\S]*?<\/style>/gi, ' ');
  const marker = /id=["'](?:UCAP-CONTENT|zoom|content|article-content|TRS_Editor|detail)["'][^>]*>/i.exec(region);
  if (marker) region = region.slice(marker.index + marker[0].length);
  const stop = region.search(/【?(我要纠错|扫一扫在手机打开当前页|相关稿件|相关阅读|附件[:：])/);
  if (stop > 300) region = region.slice(0, stop);
  return cleanText(region)
    .replace(/[ \t]+/g, ' ')
    .replace(/\n{3,}/g, '\n\n')
    .slice(0, 8000);
}

async function getPolicyDetail(id) {
  if (!policyCache) {
    await getPolicyOverview(30, false);
  }
  const items = (policyCache && policyCache.items) || [];
  const item = items.find((row) => row.id === id);
  if (!item) return null;

  let body = policyBodyCache.get(id) || item.body || '';
  let bodyStatus = body ? 'cached' : 'empty';
  let fetchError = '';
  if (!body && item.bodyAllowed && /^https?:\/\//.test(item.url)) {
    try {
      const html = await fetchPolicyText(item.url, { referer: item.url });
      body = extractArticleBody(html);
      if (body && body.length >= 120) {
        policyBodyCache.set(id, body);
        item.body = body;
        bodyStatus = 'fetched';
      } else {
        body = '';
        bodyStatus = 'failed';
        fetchError = '原文页面未解析到正文，可能为 PDF 附件或需登录';
      }
    } catch (error) {
      bodyStatus = 'failed';
      fetchError = String(error && error.message ? error.message : error);
    }
  } else if (!body) {
    bodyStatus = item.bodyAllowed ? 'empty' : 'restricted';
    fetchError = item.bodyAllowed ? '暂未抓取到正文' : '媒体源仅保存标题、摘要与原文链接';
  }

  return {
    item: { ...item, body },
    body,
    bodyStatus,
    fetchError,
  };
}

// ---------- HTTP ----------

function sendJson(res, status, payload) {
  const body = Buffer.from(JSON.stringify(payload), 'utf8');
  const headers = {
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, HEAD, OPTIONS',
    'Access-Control-Allow-Headers': '*',
    'X-Content-Type-Options': 'nosniff',
  };
  const acceptGzip = /\bgzip\b/.test(res.req && res.req.headers['accept-encoding'] || '');
  if (acceptGzip && body.length > 2048) {
    const compressed = zlib.gzipSync(body, { level: 6 });
    res.writeHead(status, {
      ...headers,
      'Content-Encoding': 'gzip',
      'Content-Length': compressed.length,
      Vary: 'Accept-Encoding',
    });
    res.end(compressed);
    return;
  }
  res.writeHead(status, { ...headers, 'Content-Length': body.length });
  res.end(body);
}

async function serveStatic(req, res, pathname) {
  let relativePath = pathname === '/' ? '/index.html' : pathname;
  try {
    relativePath = decodeURIComponent(relativePath);
  } catch (_) {
    res.writeHead(400).end('Bad Request');
    return;
  }
  if (relativePath.includes('\0')) {
    res.writeHead(400).end('Bad Request');
    return;
  }

  const resolved = path.resolve(PUBLIC_DIR, '.' + relativePath);
  if (resolved !== PUBLIC_DIR && !resolved.startsWith(PUBLIC_DIR + path.sep)) {
    res.writeHead(403).end('Forbidden');
    return;
  }

  let filePath = resolved;
  let stat = null;
  try {
    stat = await fsp.stat(filePath);
    if (stat.isDirectory()) {
      filePath = path.join(filePath, 'index.html');
      stat = await fsp.stat(filePath);
    }
  } catch (_) {
    // 无扩展名的前端路由回退到 index.html
    if (path.extname(filePath) === '') {
      filePath = path.join(PUBLIC_DIR, 'index.html');
      try {
        stat = await fsp.stat(filePath);
      } catch (_) {
        res.writeHead(404).end('Not Found');
        return;
      }
    } else {
      res.writeHead(404).end('Not Found');
      return;
    }
  }

  const ext = path.extname(filePath).toLowerCase();
  const contentType = MIME[ext] || 'application/octet-stream';
  const etag = `W/"${stat.size}-${Math.floor(stat.mtimeMs)}"`;
  const immutable = ['.wasm', '.ttf', '.otf', '.woff', '.woff2', '.png', '.jpg', '.svg', '.ico'].includes(ext);
  const cacheControl = immutable ? 'public, max-age=86400' : 'no-cache';

  const baseHeaders = {
    'Content-Type': contentType,
    'Cache-Control': cacheControl,
    ETag: etag,
    'Accept-Ranges': 'bytes',
    'X-Content-Type-Options': 'nosniff',
  };

  if (req.headers['if-none-match'] === etag) {
    res.writeHead(304, baseHeaders).end();
    return;
  }

  const range = req.headers.range;
  if (range) {
    const match = /^bytes=(\d*)-(\d*)$/.exec(range);
    if (match) {
      let start = match[1] === '' ? null : Number(match[1]);
      let end = match[2] === '' ? null : Number(match[2]);
      if (start === null && end !== null) {
        start = Math.max(0, stat.size - end);
        end = stat.size - 1;
      }
      start = start === null ? 0 : start;
      end = end === null ? stat.size - 1 : Math.min(end, stat.size - 1);
      if (start <= end && start < stat.size) {
        res.writeHead(206, {
          ...baseHeaders,
          'Content-Range': `bytes ${start}-${end}/${stat.size}`,
          'Content-Length': end - start + 1,
        });
        fs.createReadStream(filePath, { start, end }).pipe(res);
        return;
      }
      res.writeHead(416, { 'Content-Range': `bytes */${stat.size}` }).end();
      return;
    }
  }

  if (req.method === 'HEAD') {
    res.writeHead(200, { ...baseHeaders, 'Content-Length': stat.size });
    res.end();
    return;
  }

  const compressible = ['.json', '.js', '.mjs', '.html', '.css', '.svg', '.txt', '.map'].includes(ext);
  const acceptGzip = /\bgzip\b/.test(req.headers['accept-encoding'] || '');
  if (compressible && acceptGzip) {
    // 行情数据包较大，按需压缩，显著减少首次加载体积
    res.writeHead(200, {
      ...baseHeaders,
      'Content-Encoding': 'gzip',
      Vary: 'Accept-Encoding',
    });
    fs.createReadStream(filePath).pipe(zlib.createGzip({ level: 6 })).pipe(res);
    return;
  }

  res.writeHead(200, { ...baseHeaders, 'Content-Length': stat.size });
  fs.createReadStream(filePath).pipe(res);
}

const server = http.createServer(async (req, res) => {
  const startedAt = Date.now();
  let pathname = '/';
  let search = null;
  try {
    const url = new URL(req.url, `http://${req.headers.host || 'localhost'}`);
    pathname = url.pathname;
    search = url.searchParams;
  } catch (_) {
    res.writeHead(400).end('Bad Request');
    return;
  }

  if (req.method === 'OPTIONS') {
    res.writeHead(204, {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Methods': 'GET, HEAD, OPTIONS',
      'Access-Control-Allow-Headers': '*',
      'Access-Control-Max-Age': '86400',
    }).end();
    return;
  }

  if (pathname === '/api/health') {
    sendJson(res, 200, {
      ok: true,
      uptime: Math.round(process.uptime()),
      cachedAt: cachedAt ? new Date(cachedAt).toISOString() : null,
      sources: lastStatus,
    });
    return;
  }

  if (pathname === '/api/market/overview') {
    try {
      const market = await getMarket(search.get('force') === '1');
      sendJson(res, 200, { ...market, tookMs: Date.now() - startedAt });
    } catch (error) {
      sendJson(res, 502, {
        error: 'market_unavailable',
        message: String(error && error.message ? error.message : error),
      });
    }
    return;
  }

  if (pathname === '/api/market/sentiment/trend') {
    try {
      const market = await getMarket(search.get('force') === '1');
      recordSentiment(market);
      sendJson(res, 200, {
        asOf: market.asOf,
        source: market.source,
        intervalSeconds: Math.round(SENTIMENT_INTERVAL_MS / 1000),
        total: market.stockCount,
        points: sentimentPoints,
        tookMs: Date.now() - startedAt,
      });
    } catch (error) {
      sendJson(res, 502, {
        error: 'sentiment_unavailable',
        message: String(error && error.message ? error.message : error),
      });
    }
    return;
  }

  if (pathname === '/api/market/sector') {
    const code = search.get('code') || '';
    if (!/^new_[a-z0-9]+$/i.test(code)) {
      sendJson(res, 400, { error: 'invalid_sector', message: '无效的板块代码' });
      return;
    }
    try {
      const result = await getSectorStocks(code);
      if (!result) {
        sendJson(res, 404, { error: 'sector_not_found', message: '板块不存在' });
        return;
      }
      sendJson(res, 200, { ...result, tookMs: Date.now() - startedAt });
    } catch (error) {
      sendJson(res, 502, {
        error: 'sector_unavailable',
        message: String(error && error.message ? error.message : error),
      });
    }
    return;
  }

  if (pathname === '/api/market/intraday') {
    const code = (search.get('code') || '').trim();
    if (!/^\d{6}$/.test(code)) {
      sendJson(res, 400, { error: 'invalid_code' });
      return;
    }
    const symbol = code.startsWith('6')
      ? `sh${code}`
      : /^[489]/.test(code)
        ? `bj${code}`
        : `sz${code}`;
    try {
      const body = await fetchText(
        `https://web.ifzq.gtimg.cn/appstock/app/minute/query?code=${symbol}`,
        'https://quote.eastmoney.com/',
      );
      res.writeHead(200, {
        'Content-Type': 'application/json; charset=utf-8',
        'Cache-Control': 'no-store',
        'Access-Control-Allow-Origin': '*',
        'X-Content-Type-Options': 'nosniff',
      });
      res.end(body);
    } catch (error) {
      sendJson(res, 502, {
        error: 'intraday_unavailable',
        message: String(error && error.message ? error.message : error),
      });
    }
    return;
  }

  if (pathname === '/api/news/today') {
    try {
      const feed = await getTodayFeed();
      sendJson(res, 200, {
        asOf: new Date().toISOString(),
        ...feed,
        tookMs: Date.now() - startedAt,
      });
    } catch (error) {
      sendJson(res, 502, {
        error: 'news_unavailable',
        message: String(error && error.message ? error.message : error),
      });
    }
    return;
  }

  if (pathname === '/api/flash') {
    const requested = Number(search.get('limit') || 60);
    const limit = Number.isFinite(requested) ? Math.min(Math.max(Math.trunc(requested), 1), 120) : 60;
    try {
      const feed = await getFeed(limit);
      sendJson(res, 200, { ...feed, tookMs: Date.now() - startedAt });
    } catch (error) {
      sendJson(res, 502, {
        error: 'upstream_unavailable',
        message: String(error && error.message ? error.message : error),
        sources: lastStatus,
      });
    }
    return;
  }

  if (pathname === '/api/policy/overview') {
    const requested = Number(search.get('range') || 30);
    const range = [7, 30, 90].includes(requested) ? requested : 30;
    try {
      const payload = await getPolicyOverview(range, search.get('force') === '1');
      sendJson(res, 200, { ...payload, tookMs: Date.now() - startedAt });
    } catch (error) {
      sendJson(res, 502, {
        error: 'policy_unavailable',
        message: String(error && error.message ? error.message : error),
      });
    }
    return;
  }

  if (pathname === '/api/policy/detail') {
    const id = (search.get('id') || '').trim();
    if (!/^[\w\-:.]{3,180}$/.test(id)) {
      sendJson(res, 400, { error: 'invalid_id', message: '无效的条目 ID' });
      return;
    }
    try {
      const detail = await getPolicyDetail(id);
      if (!detail) {
        sendJson(res, 404, { error: 'policy_not_found', message: '条目不存在或已过期' });
        return;
      }
      sendJson(res, 200, { ...detail, tookMs: Date.now() - startedAt });
    } catch (error) {
      sendJson(res, 502, {
        error: 'policy_detail_failed',
        message: String(error && error.message ? error.message : error),
      });
    }
    return;
  }

  if (pathname.startsWith('/api/')) {
    sendJson(res, 404, { error: 'not_found' });
    return;
  }

  if (req.method !== 'GET' && req.method !== 'HEAD') {
    res.writeHead(405, { Allow: 'GET, HEAD' }).end('Method Not Allowed');
    return;
  }

  await serveStatic(req, res, pathname).catch(() => {
    if (!res.headersSent) res.writeHead(500).end('Internal Server Error');
  });
});

server.listen(PORT, HOST, () => {
  // 启动日志便于平台侧排查
  console.log(`[liank-api] listening on http://${HOST}:${PORT}`);
  // 预热政策聚合缓存，避免首个页面请求等待全部公开源
  setTimeout(() => {
    getPolicyOverview(30, false).catch(() => {});
  }, 800);
});

function shutdown() {
  server.close(() => process.exit(0));
  setTimeout(() => process.exit(0), 5000).unref();
}
process.on('SIGTERM', shutdown);
process.on('SIGINT', shutdown);
