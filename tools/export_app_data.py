"""把 SQLite 样例库导出为 App 可加载的 JSON 数据包。

运行：
    python tools/export_app_data.py

输出到 assets/data/：
    manifest.json
    daily_<code>.json
    min5_<code>.json
"""
from __future__ import annotations

import json
import sqlite3
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DB_PATH = ROOT / "data" / "market_free_sample.db"
OUT_DIR = ROOT / "assets" / "data"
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
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    con = sqlite3.connect(DB_PATH)
    con.row_factory = sqlite3.Row

    manifest = {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "daily_source": "baostock/qfq",
        "minute_source": "baostock/5min",
        "freq": 5,
        "stocks": [],
    }

    for code, name in STOCKS:
        daily = con.execute(
            "SELECT trade_date,open,high,low,close,volume,amount FROM daily_bars "
            "WHERE code=? AND source='baostock' ORDER BY trade_date",
            (code,),
        ).fetchall()
        minute = con.execute(
            "SELECT dt,open,high,low,close,volume,amount FROM minute_bars "
            "WHERE code=? AND freq=5 AND source='baostock' ORDER BY dt",
            (code,),
        ).fetchall()

        daily_bars = [
            [r["trade_date"], round(r["open"], 3), round(r["high"], 3),
             round(r["low"], 3), round(r["close"], 3),
             round(r["volume"], 2), round(r["amount"], 2)]
            for r in daily
        ]
        minute_bars = [
            [r["dt"], round(r["open"], 3), round(r["high"], 3),
             round(r["low"], 3), round(r["close"], 3),
             round(r["volume"], 2), round(r["amount"], 2)]
            for r in minute
        ]

        (OUT_DIR / f"daily_{code}.json").write_text(
            json.dumps({
                "code": code, "name": name, "source": "本地真实数据 · 日线",
                "bars": daily_bars,
            }, ensure_ascii=False, separators=(",", ":")),
            encoding="utf-8",
        )
        (OUT_DIR / f"min5_{code}.json").write_text(
            json.dumps({
                "code": code, "name": name, "freq": 5,
                "source": "本地真实数据 · 5分钟",
                "bars": minute_bars,
            }, ensure_ascii=False, separators=(",", ":")),
            encoding="utf-8",
        )

        days = len(minute_bars) // PER_DAY if minute_bars else 0
        manifest["stocks"].append({
            "code": code,
            "name": name,
            "daily_bars": len(daily_bars),
            "minute_bars": len(minute_bars),
            "minute_days": days,
            "start": daily_bars[0][0] if daily_bars else None,
            "end": daily_bars[-1][0] if daily_bars else None,
            "first_minute": minute_bars[0][0] if minute_bars else None,
            "last_minute": minute_bars[-1][0] if minute_bars else None,
        })
        print(f"{code} {name}: 日线 {len(daily_bars)}，5分钟 {len(minute_bars)}（{days} 天）")

    (OUT_DIR / "manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")

    total = sum(p.stat().st_size for p in OUT_DIR.glob("*.json"))
    print(f"\n输出目录：{OUT_DIR}")
    print(f"JSON 总大小：{total / 1024 / 1024:.2f} MB")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
