"""免费行情样例采集：BaoStock（日线 + 5分钟）+ AKShare（日线交叉校验）。

无需注册/API Key。运行：
    python tools/collect_free_market.py

输出：
    data/market_free_sample.db
    data/market_free_sample_summary.json
"""
from __future__ import annotations

import json
import os
import sqlite3
import sys
import time
from datetime import datetime, timedelta
from pathlib import Path

import akshare as ak
import baostock as bs

ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = ROOT / "data"
DB_PATH = DATA_DIR / "market_free_sample.db"
SUMMARY_PATH = DATA_DIR / "market_free_sample_summary.json"

STOCKS = [
    ("600519", "贵州茅台", "sh.600519"),
    ("000001", "平安银行", "sz.000001"),
    ("002594", "比亚迪", "sz.002594"),
    ("300750", "宁德时代", "sz.300750"),
    ("601318", "中国平安", "sh.601318"),
    ("000858", "五粮液", "sz.000858"),
]

DAILY_DAYS = 180
MINUTE_FREQ = 5
END_DATE = datetime.now().date()
# 多取一些自然日，确保能覆盖 180 个交易日
START_DATE = END_DATE - timedelta(days=330)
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
            code TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            exchange TEXT NOT NULL
        );
        CREATE TABLE IF NOT EXISTS daily_bars (
            code TEXT NOT NULL,
            trade_date TEXT NOT NULL,
            open REAL, high REAL, low REAL, close REAL,
            volume REAL, amount REAL,
            adjust TEXT NOT NULL,
            source TEXT NOT NULL,
            PRIMARY KEY (code, trade_date, adjust, source)
        );
        CREATE TABLE IF NOT EXISTS minute_bars (
            code TEXT NOT NULL,
            dt TEXT NOT NULL,
            freq INTEGER NOT NULL,
            open REAL, high REAL, low REAL, close REAL,
            volume REAL, amount REAL,
            adjust TEXT NOT NULL,
            source TEXT NOT NULL,
            PRIMARY KEY (code, dt, freq, source)
        );
        CREATE TABLE IF NOT EXISTS collector_runs (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            source TEXT, status TEXT, rows INTEGER,
            started_at TEXT, ended_at TEXT, message TEXT
        );
        CREATE INDEX IF NOT EXISTS idx_minute_code_freq_dt
            ON minute_bars(code, freq, dt);
        """
    )
    return conn


def run_record(conn, source, status, rows, started, message="") -> None:
    conn.execute(
        "INSERT INTO collector_runs(source,status,rows,started_at,ended_at,message) VALUES(?,?,?,?,?,?)",
        (source, status, rows, started.isoformat(timespec="seconds"),
         datetime.now().isoformat(timespec="seconds"), message),
    )
    conn.commit()


def baostock_daily(code: str) -> list[list[str]]:
    fields = "date,code,open,high,low,close,volume,amount,adjustflag"
    rs = bs.query_history_k_data_plus(
        code, fields,
        start_date=START_DATE.isoformat(), end_date=END_DATE.isoformat(),
        frequency="d", adjustflag="2",
    )
    if rs.error_code != "0":
        raise RuntimeError(f"BaoStock 日线失败 {code}: {rs.error_msg}")
    rows = []
    while rs.next():
        rows.append(rs.get_row_data())
    return rows


def baostock_minute(code: str) -> list[list[str]]:
    fields = "date,time,code,open,high,low,close,volume,amount,adjustflag"
    rs = bs.query_history_k_data_plus(
        code, fields,
        start_date=START_DATE.isoformat(), end_date=END_DATE.isoformat(),
        frequency="5", adjustflag="3",
    )
    if rs.error_code != "0":
        raise RuntimeError(f"BaoStock 5分钟失败 {code}: {rs.error_msg}")
    rows = []
    while rs.next():
        rows.append(rs.get_row_data())
    return rows


def insert_daily(conn, code, rows, source, adjust) -> int:
    payload = []
    for r in rows:
        try:
            payload.append((code, r[0], float(r[2]), float(r[3]), float(r[4]),
                            float(r[5]), float(r[6] or 0), float(r[7] or 0), adjust, source))
        except (ValueError, IndexError):
            continue
    conn.executemany(
        "INSERT OR REPLACE INTO daily_bars VALUES(?,?,?,?,?,?,?,?,?,?)", payload)
    return len(payload)


def parse_bs_minute_time(raw: str) -> str | None:
    # 20260305093500000 -> 2026-03-05 09:35:00
    if len(raw) < 14:
        return None
    return f"{raw[0:4]}-{raw[4:6]}-{raw[6:8]} {raw[8:10]}:{raw[10:12]}:{raw[12:14]}"


def insert_minute(conn, code, rows, keep_dates: set[str]) -> int:
    payload = []
    for r in rows:
        dt = parse_bs_minute_time(r[1])
        if not dt or dt[:10] not in keep_dates:
            continue
        try:
            payload.append((code, dt, MINUTE_FREQ,
                            float(r[3]), float(r[4]), float(r[5]), float(r[6]),
                            float(r[7] or 0), float(r[8] or 0), "none", "baostock"))
        except (ValueError, IndexError):
            continue
    conn.executemany(
        "INSERT OR REPLACE INTO minute_bars VALUES(?,?,?,?,?,?,?,?,?,?,?)", payload)
    return len(payload)


def akshare_daily(bs_code: str) -> list[tuple]:
    # 东财接口容易被限流，这里用 AKShare 的腾讯日线接口（同为免费源）
    df = ak.stock_zh_a_hist_tx(
        symbol=bs_code.replace(".", ""),
        start_date=START_DATE.strftime("%Y%m%d"),
        end_date=END_DATE.strftime("%Y%m%d"),
        adjust="qfq",
    )
    out = []
    for _, row in df.iterrows():
        try:
            out.append((
                str(row["date"])[:10],
                float(row["open"]), float(row["high"]), float(row["low"]),
                float(row["close"]), float(row["volume"]), float(row["amount"]),
            ))
        except Exception:
            continue
    return out


def main() -> int:
    log(f"数据区间：{START_DATE} → {END_DATE}")
    conn = init_db()

    lg = bs.login()
    if lg.error_code != "0":
        log(f"BaoStock 登录失败：{lg.error_msg}")
        return 1
    log("BaoStock 匿名登录成功")

    summary = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "database": str(DB_PATH),
        "range": {"start": START_DATE.isoformat(), "end": END_DATE.isoformat()},
        "stocks": [],
    }

    for code, name, bs_code in STOCKS:
        log(f"\n=== {code} {name} ===")
        started = datetime.now()
        conn.execute("INSERT OR REPLACE INTO instruments VALUES(?,?,?)",
                     (code, name, bs_code.split(".")[0]))

        # 1) BaoStock 日线（前复权）
        daily_rows = baostock_daily(bs_code)
        daily_rows.sort(key=lambda r: r[0])
        if len(daily_rows) > DAILY_DAYS:
            daily_rows = daily_rows[-DAILY_DAYS:]
        n_daily = insert_daily(conn, code, daily_rows, "baostock", "qfq")
        trade_dates = {r[0] for r in daily_rows}
        log(f"日线：{n_daily} 根，{trade_dates and min(trade_dates)} → {trade_dates and max(trade_dates)}")
        run_record(conn, "baostock_daily", "ok", n_daily, started, name)

        # 2) BaoStock 5 分钟（未复权），只保留这 180 个交易日
        started = datetime.now()
        minute_rows = baostock_minute(bs_code)
        minute_rows.sort(key=lambda r: r[1])
        n_minute = insert_minute(conn, code, minute_rows, trade_dates)
        log(f"5分钟：{n_minute} 根，原始 {len(minute_rows)} 根")
        run_record(conn, "baostock_5min", "ok", n_minute, started, name)

        # 3) AKShare 日线（前复权）交叉校验
        started = datetime.now()
        ak_rows = []
        ak_error = ""
        for attempt in range(3):
            try:
                ak_rows = akshare_daily(bs_code)
                break
            except Exception as exc:  # noqa: BLE001
                ak_error = str(exc)
                time.sleep(1.5 * (attempt + 1))
        n_ak = 0
        if ak_rows:
            payload = []
            for d, o, h, l, c, v, amt in ak_rows:
                if d not in trade_dates:
                    continue
                payload.append((code, d, o, h, l, c, v, amt, "qfq", "akshare"))
            conn.executemany(
                "INSERT OR REPLACE INTO daily_bars VALUES(?,?,?,?,?,?,?,?,?,?)", payload)
            n_ak = len(payload)
            log(f"AKShare 日线：{n_ak} 根")
            run_record(conn, "akshare_daily", "ok", n_ak, started, name)
        else:
            log(f"AKShare 日线失败：{ak_error[:160]}")
            run_record(conn, "akshare_daily", "error", 0, started, ak_error[:500])
        conn.commit()
        time.sleep(0.6)

        # 4) 统计
        cur = conn.execute(
            "SELECT COUNT(*), MIN(trade_date), MAX(trade_date) FROM daily_bars "
            "WHERE code=? AND source='baostock'", (code,))
        d_count, d_min, d_max = cur.fetchone()
        cur = conn.execute(
            "SELECT COUNT(*), COUNT(DISTINCT substr(dt,1,10)) FROM minute_bars "
            "WHERE code=? AND freq=? AND source='baostock'", (code, MINUTE_FREQ))
        m_count, m_days = cur.fetchone()
        cur = conn.execute(
            "SELECT substr(dt,1,10) d, COUNT(*) c FROM minute_bars "
            "WHERE code=? AND freq=? AND source='baostock' GROUP BY d "
            "ORDER BY c ASC LIMIT 1", (code, MINUTE_FREQ))
        worst = cur.fetchone()
        summary["stocks"].append({
            "code": code,
            "name": name,
            "daily_rows": d_count,
            "daily_start": d_min,
            "daily_end": d_max,
            "minute_rows": m_count,
            "minute_days": m_days,
            "bars_per_day": BARS_PER_DAY,
            "min_bars_in_a_day": worst[1] if worst else 0,
            "min_bars_day": worst[0] if worst else None,
            "akshare_daily_rows": n_ak,
        })
        log(f"入库：日线 {d_count}，5分钟 {m_count}，覆盖 {m_days} 天")

    bs.logout()
    conn.commit()
    conn.execute("VACUUM")
    conn.close()

    SUMMARY_PATH.write_text(json.dumps(summary, ensure_ascii=False, indent=2), encoding="utf-8")
    log(f"\n数据库：{DB_PATH}")
    log(f"摘要：{SUMMARY_PATH}")
    log(f"数据库大小：{DB_PATH.stat().st_size / 1024 / 1024:.2f} MB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
