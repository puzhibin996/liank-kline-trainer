# -*- coding: utf-8 -*-
"""通过 iTick REST API 采集美股数据。

用法：
    set ITICK_TOKEN=你的APIKey
    python tools/itick_us_collect.py

    # 或
    python tools/itick_us_collect.py --token 你的APIKey --top 20

产出（默认写入 assets/data/）：
    itick_us_snapshot.json  三大指数 + 样本个股实时快照
    itick_us_klines.json    指数 + 个股前复权日线（最多 720 根）

说明：
    - 美股行情接口：GET /stock/quote(s)、/stock/kline，region=US
    - 指数行情接口：GET /indices/quote、/indices/kline，region=GB（iTick 约定）
    - 请求头认证：token: <API Key>，Key 在 https://itick.org/en/dashboard 获取
"""
import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone
from zoneinfo import ZoneInfo

DEFAULT_BASE = "https://api.itick.org"
FREE_BASE = "https://api-free.itick.org"
NYSE_TZ = ZoneInfo("America/New_York")

# 美股样本池（按市值/关注度挑选，可按需增删）
US_STOCKS = [
    "AAPL", "MSFT", "NVDA", "GOOGL", "GOOG", "AMZN", "META", "AVGO",
    "TSLA", "LLY", "JPM", "V", "WMT", "MA", "ORCL", "MU",
    "NFLX", "COST", "HD", "PG", "JNJ", "ABBV", "BAC", "KO",
    "CVX", "XOM", "MRK", "CSCO", "AMD", "ADBE", "CRM", "INTC",
    "QCOM", "TXN", "DIS", "UNH", "PFE", "PEP", "TMO", "GE",
]

# iTick 指数代码（region=GB）
US_INDICES = [
    ("SPX", "标普500"),
    ("DJI", "道琼斯"),
    ("IXIC", "纳斯达克综合"),
]

KLINE_LIMIT = 720
KLINE_TYPE_DAY = "8"


def http_json(url, token, retries=3):
    for attempt in range(retries):
        try:
            req = urllib.request.Request(
                url,
                headers={"accept": "application/json", "token": token},
            )
            with urllib.request.urlopen(req, timeout=25) as resp:
                return json.loads(resp.read().decode("utf-8"))
        except urllib.error.HTTPError as exc:
            body = exc.read().decode("utf-8", "ignore")
            if exc.code in (401, 403):
                raise SystemExit(
                    f"iTick 鉴权失败（HTTP {exc.code}）：{body}\n"
                    "请确认 ITICK_TOKEN / --token 是 iTick 控制台里的有效 API Key。"
                ) from exc
            if attempt == retries - 1:
                raise RuntimeError(f"HTTP {exc.code} {url} -> {body}") from exc
        except Exception as exc:  # noqa: BLE001
            if attempt == retries - 1:
                raise RuntimeError(f"请求失败 {url} -> {exc}") from exc
        time.sleep(1.0 * (attempt + 1))
    raise RuntimeError(f"请求失败 {url}")


def api_get(base, path, token, **params):
    query = urllib.parse.urlencode({k: v for k, v in params.items() if v not in (None, "")})
    return http_json(f"{base}{path}?{query}", token)


def norm(value):
    return None if value in (None, "", "-") else float(value)


def to_date(ts_ms):
    """毫秒时间戳 -> 美东日期（日线归属日）。"""
    return datetime.fromtimestamp(ts_ms / 1000, tz=NYSE_TZ).strftime("%Y-%m-%d")


def fetch_symbol_names(base, token):
    """拉取美股产品列表，建立 code -> (name, exchange) 映射；失败则返回空表。"""
    try:
        data = api_get(base, "/symbol/list", token, type="stock", region="US")
        rows = data.get("data") or []
        return {r["c"]: (r.get("n") or r["c"], r.get("e") or "") for r in rows if r.get("c")}
    except SystemExit:
        raise
    except Exception as exc:  # noqa: BLE001
        print(f"  [warn] 产品列表拉取失败，使用内置名称：{exc}")
        return {}


def fetch_index_quotes(base, token):
    out = []
    for code, name in US_INDICES:
        try:
            data = api_get(base, "/indices/quote", token, region="GB", code=code)
            d = data.get("data") or {}
            if not d:
                print(f"  [warn] 指数 {code} 无数据")
                continue
            out.append({
                "code": d.get("s") or code,
                "name": name,
                "secid": code,
                "price": norm(d.get("ld")),
                "changePct": norm(d.get("chp")),
                "change": norm(d.get("ch")),
                "open": norm(d.get("o")),
                "high": norm(d.get("h")),
                "low": norm(d.get("l")),
                "prevClose": norm(d.get("p")),
                "volume": norm(d.get("v")),
                "amount": norm(d.get("tu")),
                "ts": d.get("t"),
            })
            print(f"  指数 {code} {out[-1]['price']} ({out[-1]['changePct']}%)")
        except SystemExit:
            raise
        except Exception as exc:  # noqa: BLE001
            print(f"  [warn] 指数 {code} 采集失败：{exc}")
        time.sleep(0.3)
    return out


def fetch_stock_quotes(base, token, codes):
    """批量实时报价，单次最多 50 个代码。"""
    out = []
    for i in range(0, len(codes), 50):
        chunk = codes[i:i + 50]
        data = api_get(base, "/stock/quotes", token, region="US", codes=",".join(chunk))
        payload = data.get("data") or {}
        for code in chunk:
            d = payload.get(code)
            if not d:
                print(f"  [warn] {code} 无报价")
                continue
            out.append({
                "code": code,
                "name": code,
                "price": norm(d.get("ld")),
                "changePct": norm(d.get("chp")),
                "change": norm(d.get("ch")),
                "open": norm(d.get("o")),
                "high": norm(d.get("h")),
                "low": norm(d.get("l")),
                "prevClose": norm(d.get("p")),
                "volume": norm(d.get("v")),
                "amount": norm(d.get("tu")),
                "ts": d.get("t"),
                "tradingStatus": d.get("ts"),
            })
        time.sleep(0.3)
    return out


def fetch_stock_klines(base, token, code, limit):
    data = api_get(
        base, "/stock/kline", token,
        region="US", code=code, kType=KLINE_TYPE_DAY, limit=limit,
    )
    rows = data.get("data") or []
    bars = []
    for r in sorted(rows, key=lambda x: x.get("t") or 0):
        bars.append([
            to_date(r["t"]),
            norm(r.get("o")), norm(r.get("c")), norm(r.get("h")), norm(r.get("l")),
            norm(r.get("v")), norm(r.get("tu")), 0.0,
        ])
    return bars


def fetch_index_klines(base, token, code, limit):
    data = api_get(
        base, "/indices/kline", token,
        region="GB", code=code, kType=KLINE_TYPE_DAY, limit=limit,
    )
    rows = data.get("data") or []
    bars = []
    for r in sorted(rows, key=lambda x: x.get("t") or 0):
        bars.append([
            to_date(r["t"]),
            norm(r.get("o")), norm(r.get("c")), norm(r.get("h")), norm(r.get("l")),
            norm(r.get("v")), norm(r.get("tu")), 0.0,
        ])
    return bars


def main():
    parser = argparse.ArgumentParser(description="iTick 美股数据采集")
    parser.add_argument("--token", default=os.environ.get("ITICK_TOKEN") or os.environ.get("ITICK_API_KEY"),
                        help="iTick API Key（也可用环境变量 ITICK_TOKEN）")
    parser.add_argument("--base", default=os.environ.get("ITICK_BASE", DEFAULT_BASE),
                        help=f"REST 基地址，默认 {DEFAULT_BASE}；试用环境可用 {FREE_BASE}")
    parser.add_argument("--top", type=int, default=40, help="采集日线的个股数量（默认 40）")
    parser.add_argument("--limit", type=int, default=KLINE_LIMIT, help="每只标的日线根数（默认 720）")
    parser.add_argument("--out-dir", default="assets/data", help="输出目录")
    args = parser.parse_args()

    token = (args.token or "").strip()
    if not token:
        print("缺少 iTick API Key。\n"
              "1) 登录 https://itick.org/en/dashboard 复制 API Key\n"
              "2) set ITICK_TOKEN=你的Key  然后重新运行；或加参数 --token 你的Key",
              file=sys.stderr)
        return 2

    base = args.base.rstrip("/")
    codes = US_STOCKS[: max(1, args.top)]
    limit = max(1, args.limit)
    now = datetime.now(timezone(timedelta(hours=8))).isoformat(timespec="seconds")

    print(f"[1/4] 产品列表（{base}）...")
    names = fetch_symbol_names(base, token)
    print(f"      {len(names)} 个美股产品")

    print("[2/4] 指数快照 ...")
    indices = fetch_index_quotes(base, token)

    print(f"[3/4] 个股快照（{len(codes)} 只）...")
    stocks = fetch_stock_quotes(base, token, codes)
    for s in stocks:
        name, exchange = names.get(s["code"], (s["code"], ""))
        s["name"] = name
        s["exchange"] = exchange
    print(f"      {len(stocks)} 只成功")

    print(f"[4/4] 日线（指数 {len(US_INDICES)} + 个股 {len(codes)}，每只最多 {limit} 根）...")
    symbols = {}
    for code, _ in US_INDICES:
        try:
            bars = fetch_index_klines(base, token, code, limit)
            symbols[code] = {"type": "index", "bars": bars}
            print(f"      {code:6s} {len(bars):4d} 根")
        except SystemExit:
            raise
        except Exception as exc:  # noqa: BLE001
            print(f"      [warn] 指数 {code} 日线失败：{exc}")
        time.sleep(0.25)
    for idx, code in enumerate(codes, 1):
        try:
            bars = fetch_stock_klines(base, token, code, limit)
            symbols[code] = {"type": "stock", "bars": bars}
            print(f"      {idx:02d}/{len(codes)} {code:6s} {len(bars):4d} 根")
        except SystemExit:
            raise
        except Exception as exc:  # noqa: BLE001
            print(f"      [warn] {code} 日线失败：{exc}")
        time.sleep(0.25)

    snapshot = {
        "source": "itick",
        "market": "US",
        "collectedAt": now,
        "currency": "USD",
        "indices": indices,
        "stocks": stocks,
    }
    klines = {
        "source": "itick",
        "market": "US",
        "collectedAt": now,
        "period": "1d",
        "columns": ["date", "open", "close", "high", "low", "volume", "amount", "amplitude"],
        "symbols": symbols,
    }

    os.makedirs(args.out_dir, exist_ok=True)
    snap_path = os.path.join(args.out_dir, "itick_us_snapshot.json")
    kline_path = os.path.join(args.out_dir, "itick_us_klines.json")
    with open(snap_path, "w", encoding="utf-8") as f:
        json.dump(snapshot, f, ensure_ascii=False, indent=2)
    with open(kline_path, "w", encoding="utf-8") as f:
        json.dump(klines, f, ensure_ascii=False, separators=(",", ":"))

    print(f"完成：{snap_path} / {kline_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
