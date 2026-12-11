"""多年行情采集：BaoStock（日线 2019→ + 5分钟 2023→）+ AKShare（日线交叉源）。

运行：
    python tools/collect_history_market.py

输出：
    data/market_history.db
    data/market_history_summary.json
"""
from __future__ import annotations

import json
import sqlite3
import sys
import time
from datetime import date, datetime
from pathlib import Path

import akshare as ak
import baostock as bs

ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = ROOT / "data"
DB_PATH = DATA_DIR / "market_history.db"
SUMMARY_PATH = DATA_DIR / "market_history_summary.json"

STOCKS = [
    ("600519", "贵州茅台", "sh.600519"),
    ("000001", "平安银行", "sz.000001"),
    ("002594", "比亚迪", "sz.002594"),
    ("300750", "宁德时代", "sz.300750"),
    ("601318", "中国平安", "sh.601318"),
    ("000858", "五粮液", "sz.000858"),
]

DAILY_START = date(2019, 1, 1)
MINUTE_START = date(2023, 1, 1)
END_DATE = datetime.now().date()
MINUTE_FREQ = 5
BARS_PER_DAY = 48


def log(msg: str) -> None:
    print(msg, flush=True)


def init_db() -> sqlite3.Connection:
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(DB_PATH)
    conn.execute("PRAGMA journal_mode=WAL")
    conn.executescript(
        """
        CREATE TABLE IF NOT EXISTS instruments (
            code TEXT PRIMARY KEY, name TEXT NOT NULL, exchange TEXT NOT NULL
        );
        CREATE TABLE IF NOT EXISTS daily_bars (
            code TEXT NOT NULL, trade_date TEXT NOT NULL,
            open REAL, high REAL, low REAL, close REAL,
            volume REAL, amount REAL,
            adjust TEXT NOT NULL, source TEXT NOT NULL,
            PRIMARY KEY (code, trade_date, adjust, source)
        );
        CREATE TABLE IF NOT EXISTS minute_bars (
            code TEXT NOT NULL, dt TEXT NOT NULL, freq INTEGER NOT NULL,
            open REAL, high REAL, low REAL, close REAL,
            volume REAL, amount REAL,
            adjust TEXT NOT NULL, source TEXT NOT NULL,
            PRIMARY KEY (code, dt, freq, source)
        );
        CREATE INDEX IF NOT EXISTS idx_minute_code_freq_dt
            ON minute_bars(code, freq, dt);
        """
    )
    return conn


def fetch_bs_daily(code: str) -> list[list[str]]:
    rs = bs.query_history_k_data_plus(
        code, "date,code,open,high,low,close,volume,amount,adjustflag",
        start_date=DAILY_START.isoformat(), end_date=END_DATE.isoformat(),
        frequency="d", adjustflag="2")
    if rs.error_code != "0":
        raise RuntimeError(f"BaoStock 日线失败 {code}: {rs.error_msg}")
    rows = []
    while rs.next():
        rows.append(rs.get_row_data())
    return rows


def fetch_bs_minute_year(code: str, year: int) -> list[list[str]]:
    start = max(MINUTE_START, date(year, 1, 1))
    end = min(END_DATE, date(year, 12, 31))
    if start > end:
        return []
    rs = bs.query_history_k_data_plus(
        code, "date,time,code,open,high,low,close,volume,amount,adjustflag",
        start_date=start.isoformat(), end_date=end.isoformat(),
        frequency="5", adjustflag="3")
    if rs.error_code != "0":
        raise RuntimeError(f"BaoStock 5分钟失败 {code} {year}: {rs.error_msg}")
    rows = []
    while rs.next():
        rows.append(rs.get_row_data())
    return rows


def insert_daily(conn, code, rows, source, adjust) -> int:
    payload = []
    for r in rows:
        try:
            payload.append((code, r[0], float(r[2]), float(r[3]), float(r[4]),
                            float(r[5]), float(r[6] or 0), float(r[7] or 0),
                            adjust, source))
        except (ValueError, IndexError):
            continue
    conn.executemany(
        "INSERT OR REPLACE INTO daily_bars VALUES(?,?,?,?,?,?,?,?,?,?)", payload)
    conn.commit()
    return len(payload)


def parse_minute_time(raw: str) -> str | None:
    if len(raw) < 14:
        return None
    return f"{raw[0:4]}-{raw[4:6]}-{raw[6:8]} {raw[8:10]}:{raw[10:12]}:{raw[12:14]}"


def insert_minute(conn, code, rows) -> int:
    payload = []
    for r in rows:
        dt = parse_minute_time(r[1])
        if not dt:
            continue
        try:
            payload.append((code, dt, MINUTE_FREQ,
                            float(r[3]), float(r[4]), float(r[5]), float(r[6]),
                            float(r[7] or 0), float(r[8] or 0),
                            "none", "baostock"))
        except (ValueError, IndexError):
            continue
    conn.executemany(
        "INSERT OR REPLACE INTO minute_bars VALUES(?,?,?,?,?,?,?,?,?,?,?)", payload)
    conn.commit()
    return len(payload)


def insert_daily_ak(conn, code, rows) -> int:
    payload = []
    for d, o, h, l, c, v, amt in rows:
        payload.append((code, d, o, h, l, c, v, amt, "qfq", "akshare"))
    conn.executemany(
        "INSERT OR REPLACE INTO daily_bars VALUES(?,?,?,?,?,?,?,?,?,?)", payload)
    conn.commit()
    return len(payload)


def fetch_ak_daily(bs_code: str) -> list[tuple]:
    last_err = ""
    for _ in range(3):
        try:
            df = ak.stock_zh_a_hist_tx(
                symbol=bs_code.replace(".", ""),
                start_date=DAILY_START.strftime("%Y%m%d"),
                end_date=END_DATE.strftime("%Y%m%d"),
                adjust="qfq",
            )
            out = []
            for _, row in df.iterrows():
                try:
                    out.append((str(row["date"])[:10], float(row["open"]),
                                float(row["high"]), float(row["low"]),
                                float(row["close"]), float(row["volume"]),
                                float(row["amount"])))
                except Exception:
                    continue
            return out
        except Exception as exc:  # noqa: BLE001
            last_err = str(exc)
            time.sleep(2)
    raise RuntimeError(last_err)


def main() -> int:
    log(f"日线区间：{DAILY_START} → {END_DATE}")
    log(f"5分钟区间：{MINUTE_START} → {END_DATE}")
    conn = init_db()

    lg = bs.login()
    if lg.error_code != "0":
        log(f"BaoStock 登录失败：{lg.error_msg}")
        return 1
    log("BaoStock 匿名登录成功")

    summary = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "database": str(DB_PATH),
        "daily_range": {"start": DAILY_START.isoformat(), "end": END_DATE.isoformat()},
        "minute_range": {"start": MINUTE_START.isoformat(), "end": END_DATE.isoformat()},
        "stocks": [],
    }

    for code, name, bs_code in STOCKS:
        log(f"\n=== {code} {name} ===")
        conn.execute("INSERT OR REPLACE INTO instruments VALUES(?,?,?)",
                     (code, name, bs_code.split(".")[0]))

        bs_daily = fetch_bs_daily(bs_code)
        n_bs = insert_daily(conn, code, bs_daily, "baostock", "qfq")
        log(f"BaoStock 日线：{n_bs} 根")

        total_min = 0
        for year in range(MINUTE_START.year, END_DATE.year + 1):
            rows = fetch_bs_minute_year(bs_code, year)
            n = insert_minute(conn, code, rows)
            total_min += n
            log(f"  5分钟 {year}：{n} 根")
        log(f"5分钟合计：{total_min} 根")

        ak_rows = []
        ak_error = ""
        try:
            ak_rows = fetch_ak_daily(bs_code)
            n_ak = insert_daily_ak(conn, code, ak_rows)
            log(f"AKShare 日线：{n_ak} 根")
        except Exception as exc:  # noqa: BLE001
            ak_error = str(exc)
            n_ak = 0
            log(f"AKShare 日线失败：{ak_error[:160]}")
        time.sleep(0.6)

        d = conn.execute(
            "SELECT COUNT(*), MIN(trade_date), MAX(trade_date) FROM daily_bars "
            "WHERE code=? AND source='baostock'", (code,)).fetchone()
        m = conn.execute(
            "SELECT COUNT(*), COUNT(DISTINCT substr(dt,1,10)), "
            "MIN(dt), MAX(dt) FROM minute_bars "
            "WHERE code=? AND freq=? AND source='baostock'",
            (code, MINUTE_FREQ)).fetchone()
        worst = conn.execute(
            "SELECT substr(dt,1,10) d, COUNT(*) c FROM minute_bars "
            "WHERE code=? AND freq=? AND source='baostock' GROUP BY d "
            "ORDER BY c ASC LIMIT 1", (code, MINUTE_FREQ)).fetchone()
        best = conn.execute(
            "SELECT COUNT(*) c FROM minute_bars "
            "WHERE code=? AND freq=? AND source='baostock' GROUP BY substr(dt,1,10) "
            "ORDER BY c DESC LIMIT 1", (code, MINUTE_FREQ)).fetchone()

        summary["stocks"].append({
            "code": code,
            "name": name,
            "daily_baostock": d[0],
            "daily_start": d[1],
            "daily_end": d[2],
            "daily_akshare": n_ak,
            "minute_rows": m[0],
            "minute_days": m[1],
            "minute_start": m[2],
            "minute_end": m[3],
            "min_bars_in_day": worst[1] if worst else 0,
            "max_bars_in_day": best[0] if best else 0,
            "akshare_error": ak_error,
        })
        log(f"入库汇总：日线 {d[0]}，5分钟 {m[0]}（{m[1]} 天）")

    bs.logout()
    conn.commit()
    conn.execute("VACUUM")
    conn.close()

    SUMMARY_PATH.write_text(json.dumps(summary, ensure_ascii=False, indent=2),
                             encoding="utf-8")
    log(f"\n数据库：{DB_PATH}（{DB_PATH.stat().st_size / 1024 / 1024:.2f} MB）")
    log(f"摘要：{SUMMARY_PATH}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
