# -*- coding: utf-8 -*-
"""采集美股市场行情与美股新闻（东方财富公开接口，无需 token）。

产出（默认 assets/data/）：
    us_market_snapshot.json  三大指数 + 市值前 100 个股实时快照
    us_klines.json           指数 + 前 40 只个股的前复权日线（最多 720 根）
    us_news.json             美股相关新闻（搜索文章 + 7x24 快讯）

用法：
    python tools/us_market_collect.py
    python tools/us_market_collect.py --skip-klines --news-pages 2
"""
import argparse
import json
import os
import re
import sys
import time
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone

BASE = "https://push2.eastmoney.com"
NEWS_LIST = "https://np-listapi.eastmoney.com/comm/web/getFastNewsList"
NEWS_SEARCH = "https://search-api-web.eastmoney.com/search/jsonp"
SINA_KLINE = "https://stock.finance.sina.com.cn/usstock/api/jsonp.php/var%20t=/US_MinKService.getDailyK"
HEADERS = {
    "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
                  "(KHTML, like Gecko) Chrome/128.0 Safari/537.36",
    "Referer": "https://quote.eastmoney.com/",
    "Accept": "application/json, text/plain, */*",
}

INDEX_SECIDS = ["100.DJIA", "100.NDX", "100.SPX"]
# 新浪美股指数代码（.IXIC 与东财 NDX 同为纳斯达克综合指数）
SINA_INDEX_CODE = {"DJIA": ".DJI", "NDX": ".IXIC", "SPX": ".INX"}
STOCK_FS = "m:105,m:106,m:107"  # 105 纳斯达克 106 纽交所 107 美交所
TOP_N = 40
KLINE_LIMIT = 720
CN_TZ = timezone(timedelta(hours=8))

# 快讯标题命中这些词视为美股相关
US_KEYWORDS = re.compile(
    "美股|纳斯达克|纳指|标普|道指|道琼斯|美联储|英伟达|特斯拉|苹果公司|微软|"
    "亚马逊|谷歌|Meta|美光|博通|台积电|阿斯麦|超威|英特尔|甲骨文|沃尔玛|伯克希尔"
)


def get_json(url, retries=3):
    last = None
    for i in range(retries):
        try:
            req = urllib.request.Request(url, headers=HEADERS)
            with urllib.request.urlopen(req, timeout=25) as resp:
                return json.loads(resp.read().decode("utf-8"))
        except Exception as exc:  # noqa: BLE001
            last = exc
            time.sleep(1.0 * (i + 1))
    raise RuntimeError(f"请求失败 {url} -> {last}")


def get_text(url, retries=3):
    last = None
    for i in range(retries):
        try:
            req = urllib.request.Request(url, headers=HEADERS)
            with urllib.request.urlopen(req, timeout=25) as resp:
                return resp.read().decode("utf-8", "ignore")
        except Exception as exc:  # noqa: BLE001
            last = exc
            time.sleep(1.0 * (i + 1))
    raise RuntimeError(f"请求失败 {url} -> {last}")


def num(v):
    return None if v in (None, "-", "") else float(v)


def fetch_indices():
    fields = "f12,f13,f14,f2,f3,f4,f5,f6,f15,f16,f17,f18"
    data = get_json(f"{BASE}/api/qt/ulist.np/get?secids={','.join(INDEX_SECIDS)}&fields={fields}")
    out = []
    for d in (data.get("data") or {}).get("diff") or []:
        out.append({
            "code": d["f12"],
            "name": d["f14"],
            "secid": f"{d['f13']}.{d['f12']}",
            "price": round(num(d["f2"]) / 100, 2),
            "changePct": round(num(d["f3"]) / 100, 2),
            "change": round(num(d["f4"]) / 100, 2),
            "volume": num(d["f5"]),
            "amount": num(d["f6"]),
            "high": round(num(d["f15"]) / 100, 2),
            "low": round(num(d["f16"]) / 100, 2),
            "open": round(num(d["f17"]) / 100, 2),
            "prevClose": round(num(d["f18"]) / 100, 2),
        })
    return out


def fetch_top_stocks():
    fields = "f12,f13,f14,f2,f3,f4,f5,f6,f15,f16,f17,f18,f20,f21"
    url = (f"{BASE}/api/qt/clist/get?pn=1&pz=100&po=1&np=1&fltt=2&invt=2"
           f"&fid=f20&fs={STOCK_FS}&fields={fields}")
    data = get_json(url)
    out = []
    for d in (data.get("data") or {}).get("diff") or []:
        out.append({
            "code": d["f12"],
            "name": d["f14"],
            "secid": f"{d['f13']}.{d['f12']}",
            "market": {105: "NASDAQ", 106: "NYSE", 107: "AMEX"}.get(d["f13"], str(d["f13"])),
            "price": num(d["f2"]),
            "changePct": num(d["f3"]),
            "change": num(d["f4"]),
            "volume": num(d["f5"]),
            "amount": num(d["f6"]),
            "high": num(d["f15"]),
            "low": num(d["f16"]),
            "open": num(d["f17"]),
            "prevClose": num(d["f18"]),
            "marketCap": num(d.get("f20")),
            "floatCap": num(d.get("f21")),
        })
    return out


def fetch_klines(code, kind, limit):
    """新浪美股日线：返回 [date, open, close, high, low, volume, amount, amplitude]。"""
    symbol = SINA_INDEX_CODE.get(code, code) if kind == "index" else code.replace("_", ".")
    url = f"{SINA_KLINE}?symbol={urllib.parse.quote(symbol)}&___qn=3&_={int(time.time() * 1000)}"
    text = get_text(url)
    match = re.search(r"=\((\[.*\])\)", text, re.S)
    if not match:
        raise RuntimeError(f"日线响应解析失败 symbol={symbol}")
    rows = json.loads(match.group(1))
    bars = []
    for r in rows[-limit:]:
        o, h, l, c = num(r.get("o")), num(r.get("h")), num(r.get("l")), num(r.get("c"))
        v = num(r.get("v")) or 0.0
        amp = round((h - l) / o * 100, 2) if o else 0.0
        bars.append([r.get("d"), o, c, h, l, v, 0.0, amp])
    return symbol, bars


def search_news(keyword, pages, page_size=50):
    """东方财富搜索接口（JSONP），按时间倒序分页。"""
    items, seen = [], set()
    for page in range(1, pages + 1):
        param = {
            "uid": "", "keyword": keyword, "type": ["cmsArticleWebOld"],
            "client": "web", "clientType": "web", "clientVersion": "curr",
            "param": {"cmsArticleWebOld": {
                "searchScope": "default", "sort": "time",
                "pageIndex": page, "pageSize": page_size,
                "preTag": "", "postTag": "",
            }},
        }
        query = urllib.parse.quote(json.dumps(param, ensure_ascii=False, separators=(",", ":")))
        text = get_text(f"{NEWS_SEARCH}?cb=cb&param={query}")
        match = re.match(r"^cb\((.*)\)\s*;?\s*$", text, re.S)
        if not match:
            raise RuntimeError(f"搜索响应解析失败（第 {page} 页）")
        payload = json.loads(match.group(1))
        rows = ((payload.get("result") or {}).get("cmsArticleWebOld") or [])
        for r in rows:
            code = r.get("code")
            if not code or code in seen:
                continue
            seen.add(code)
            items.append({
                "code": code,
                "title": (r.get("title") or "").strip(),
                "summary": (r.get("content") or "").strip(),
                "time": r.get("date"),
                "media": r.get("mediaName"),
                "url": r.get("url"),
                "keyword": keyword,
            })
        if len(rows) < page_size:
            break
        time.sleep(0.4)
    return items


def fetch_flash_news(page_size=300):
    """7x24 全球快讯，按标题关键词筛出美股相关。"""
    ts = int(time.time() * 1000)
    url = (f"{NEWS_LIST}?client=web&biz=web_724&fastColumn=102"
           f"&sortEnd=&pageSize={page_size}&req_trace={ts}")
    data = get_json(url)
    out = []
    for r in (data.get("data") or {}).get("fastNewsList") or []:
        title = (r.get("title") or "").strip()
        summary = (r.get("summary") or "").strip()
        if not (US_KEYWORDS.search(title) or US_KEYWORDS.search(summary)):
            continue
        out.append({
            "code": r.get("code"),
            "title": title,
            "summary": summary,
            "time": r.get("showTime"),
            "url": f"https://kuaixun.eastmoney.com/7_24.html",
            "stockList": r.get("stockList") or [],
        })
    return out


def main():
    parser = argparse.ArgumentParser(description="美股行情 + 新闻采集")
    parser.add_argument("--top", type=int, default=TOP_N, help="采集日线的个股数量")
    parser.add_argument("--skip-klines", action="store_true", help="跳过日线采集")
    parser.add_argument("--news-pages", type=int, default=4, help="新闻搜索页数（每页 50 条）")
    parser.add_argument("--out-dir", default="assets/data", help="输出目录")
    args = parser.parse_args()

    os.makedirs(args.out_dir, exist_ok=True)
    now = datetime.now(CN_TZ).isoformat(timespec="seconds")

    print("[1/4] 指数快照 ...")
    indices = fetch_indices()
    print("      " + " | ".join(f"{i['name']} {i['price']} ({i['changePct']:+}%)" for i in indices))

    print("[2/4] 个股快照（市值前 100）...")
    stocks = fetch_top_stocks()
    up = sum(1 for s in stocks if (s["changePct"] or 0) > 0)
    down = sum(1 for s in stocks if (s["changePct"] or 0) < 0)
    print(f"      {len(stocks)} 只，涨 {up} / 跌 {down}")

    snapshot = {
        "source": "eastmoney", "market": "US", "collectedAt": now,
        "currency": "USD", "indices": indices, "stocks": stocks,
    }
    snap_path = os.path.join(args.out_dir, "us_market_snapshot.json")
    with open(snap_path, "w", encoding="utf-8") as f:
        json.dump(snapshot, f, ensure_ascii=False, indent=2)
    print(f"      -> {snap_path}")

    if not args.skip_klines:
        print("[3/4] 日线 ...")
        symbols = {}
        targets = [(i["code"], "index") for i in indices] + \
                  [(s["code"], "stock") for s in stocks[: args.top]]
        for idx, (code, kind) in enumerate(targets, 1):
            try:
                symbol, bars = fetch_klines(code, kind, KLINE_LIMIT)
                symbols[code] = {"secid": symbol, "type": kind, "bars": bars}
                print(f"      {idx:02d}/{len(targets)} {code:6s} {len(bars):4d} 根")
            except Exception as exc:  # noqa: BLE001
                print(f"      [warn] {code} 失败：{exc}")
            time.sleep(0.35)

        kline_doc = {
            "source": "sina", "market": "US", "collectedAt": now,
            "period": "1d", "adjust": "default",
            "columns": ["date", "open", "close", "high", "low", "volume", "amount", "amplitude"],
            "symbols": symbols,
        }
        kline_path = os.path.join(args.out_dir, "us_klines.json")
        with open(kline_path, "w", encoding="utf-8") as f:
            json.dump(kline_doc, f, ensure_ascii=False, separators=(",", ":"))
        print(f"      -> {kline_path}（{len(symbols)} 个标的）")
    else:
        print("[3/4] 已跳过日线")

    print(f"[4/4] 美股新闻（搜索 {args.news_pages} 页 + 7x24 快讯）...")
    articles = search_news("美股", args.news_pages)
    articles.sort(key=lambda x: x.get("time") or "", reverse=True)
    print(f"      文章 {len(articles)} 条")
    flashes = fetch_flash_news()
    print(f"      快讯 {len(flashes)} 条")

    news_doc = {
        "source": "eastmoney", "market": "US", "collectedAt": now,
        "keyword": "美股", "articles": articles, "flashes": flashes,
    }
    news_path = os.path.join(args.out_dir, "us_news.json")
    with open(news_path, "w", encoding="utf-8") as f:
        json.dump(news_doc, f, ensure_ascii=False, indent=2)
    print(f"      -> {news_path}")

    if articles:
        print("最新新闻：")
        for a in articles[:3]:
            print(f"  {a['time']} [{a['media']}] {a['title']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
