'use strict';

const http = require('node:http');
const fs = require('node:fs');
const fsp = require('node:fs/promises');
const path = require('node:path');
const zlib = require('node:zlib');

const PORT = Number(process.env.PORT || 8000);
const HOST = '0.0.0.0';
const PUBLIC_DIR = path.join(__dirname, 'public');

const CACHE_TTL_MS = 20000;
const FETCH_TIMEOUT_MS = 7000;
const PER_SOURCE_LIMIT = 80;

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

async function fetchText(url, referer) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), FETCH_TIMEOUT_MS);
  try {
    const response = await fetch(url, {
      signal: controller.signal,
      headers: referer ? { ...HEADERS, Referer: referer } : HEADERS,
    });
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    return await response.text();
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

// ---------- HTTP ----------

function sendJson(res, status, payload) {
  const body = Buffer.from(JSON.stringify(payload), 'utf8');
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': body.length,
    'Cache-Control': 'no-store',
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, HEAD, OPTIONS',
    'Access-Control-Allow-Headers': '*',
    'X-Content-Type-Options': 'nosniff',
  });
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
});

function shutdown() {
  server.close(() => process.exit(0));
  setTimeout(() => process.exit(0), 5000).unref();
}
process.on('SIGTERM', shutdown);
process.on('SIGINT', shutdown);
