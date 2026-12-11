"""导出多年行情到 App 资源目录 assets/market/。"""
from __future__ import annotations

import json
import shutil
import sqlite3
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DB_PATH = ROOT / "data" / "market_history.db"
OUT_DIR = ROOT / "assets" / "market"
PER_DAY = 48

STOCKS = [
    ("600519", "贵州茅台"),
    ("000001", "平安银行"),
    ("002594", "比亚迪"),
    ("300750", "宁德时代"),
    ("601318", "中国平安"),
    ("000858", "五粮液"),
]


def main() -> int:
    if not DB_PATH.exists():
        raise SystemExit(f"数据库不存在：{DB_PATH}")
    if OUT_DIR.exists():
        shutil.rmtree(OUT_DIR)
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    con = sqlite3.connect(DB_PATH)
    con.row_factory = sqlite3.Row

    manifest = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "freq": 5,
        "bars_per_day": PER_DAY,
        "sources": {
            "daily": ["BaoStock", "AKShare"],
            "intraday": ["BaoStock"],
        },
        "stocks": [],
    }

    for code, name in STOCKS:
        bs_daily = con.execute(
            "SELECT trade_date,open,high,low,close,volume,amount FROM daily_bars "
            "WHERE code=? AND source='baostock' ORDER BY trade_date", (code,)).fetchall()
        ak_daily = con.execute(
            "SELECT trade_date,open,high,low,close,volume,amount FROM daily_bars "
            "WHERE code=? AND source='akshare' ORDER BY trade_date", (code,)).fetchall()
        minute = con.execute(
            "SELECT dt,open,high,low,close,volume,amount FROM minute_bars "
            "WHERE code=? AND freq=5 AND source='baostock' ORDER BY dt", (code,)).fetchall()

        def bars(rows):
            return [
                [r[0], round(r[1], 3), round(r[2], 3), round(r[3], 3),
                 round(r[4], 3), round(r[5], 2), round(r[6], 2)]
                for r in rows
            ]

        bs_bars = bars(bs_daily)
        ak_bars = bars(ak_daily)
        min_bars = bars(minute)

        (OUT_DIR / f"daily_{code}.json").write_text(json.dumps({
            "code": code, "name": name, "source": "本地真实数据 · 日线（BaoStock）",
            "bars": bs_bars,
        }, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")

        (OUT_DIR / f"daily_ak_{code}.json").write_text(json.dumps({
            "code": code, "name": name, "source": "本地真实数据 · 日线（AKShare）",
            "bars": ak_bars,
        }, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")

        (OUT_DIR / f"min5_{code}.json").write_text(json.dumps({
            "code": code, "name": name, "freq": 5,
            "source": "本地真实数据 · 5分钟（BaoStock）",
            "bars": min_bars,
        }, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")

        days = len(min_bars) // PER_DAY if min_bars else 0
        manifest["stocks"].append({
            "code": code,
            "name": name,
            "daily_baostock": len(bs_bars),
            "daily_akshare": len(ak_bars),
            "daily_start": bs_bars[0][0] if bs_bars else None,
            "daily_end": bs_bars[-1][0] if bs_bars else None,
            "minute_bars": len(min_bars),
            "minute_days": days,
            "minute_start": min_bars[0][0] if min_bars else None,
            "minute_end": min_bars[-1][0] if min_bars else None,
        })
        print(f"{code} {name}: 日线(BaoStock) {len(bs_bars)}，日线(AKShare) {len(ak_bars)}，"
              f"5分钟 {len(min_bars)}（{days} 天）")

    (OUT_DIR / "manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    total = sum(p.stat().st_size for p in OUT_DIR.glob("*.json"))
    print(f"\n输出：{OUT_DIR}，共 {total / 1024 / 1024:.2f} MB")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
