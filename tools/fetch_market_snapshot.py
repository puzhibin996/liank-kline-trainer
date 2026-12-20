"""采集真实板块行情 / 资金流 / 龙头数据，生成小程序行情快照。

数据源（公开、免鉴权）：
- 新浪行业板块：vip.stock.finance.sina.com.cn/q/view/newSinaHy.php（GBK）
- 腾讯实时报价：qt.gtimg.cn/q=sh600519（GBK）
- 新浪个股资金流：MoneyFlow.ssi_ssfx_flzjtj?daima=sh600519
- 腾讯日K：web.ifzq.gtimg.cn/appstock/app/fqkline/get

输出：liank-miniapp/src/data/marketSnapshot.ts
"""
import json
import os
import re
import time
import urllib.parse
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "liank-miniapp", "src", "data", "marketSnapshot.ts")

UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 " \
     "(KHTML, like Gecko) Chrome/120.0 Safari/537.36"


def fetch(url, referer="https://finance.sina.com.cn/", encoding="utf-8", retry=3):
    for i in range(retry):
        try:
            req = urllib.request.Request(url, headers={
                "User-Agent": UA,
                "Referer": referer,
                "Accept": "*/*",
            })
            with urllib.request.urlopen(req, timeout=25) as r:
                return r.read().decode(encoding, errors="replace")
        except Exception as e:
            if i == retry - 1:
                raise
            time.sleep(1.5)


def num(s, default=0.0):
    try:
        return float(s)
    except Exception:
        return default


# ---------- 1. 行业板块 ----------
def fetch_sectors():
    txt = fetch("https://vip.stock.finance.sina.com.cn/q/view/newSinaHy.php", encoding="gbk")
    m = re.search(r"=\s*(\{.*\})\s*;?\s*$", txt.strip(), re.S)
    if not m:
        raise RuntimeError("板块数据解析失败")
    raw = json.loads(m.group(1))
    rows = []
    for key, val in raw.items():
        f = val.split(",")
        if len(f) < 13:
            continue
        rows.append({
            "code": f[0],
            "name": f[1],
            "count": int(num(f[2])),
            "avgPrice": num(f[3]),
            "change": num(f[4]),
            "changePct": num(f[5]),
            "volume": int(num(f[6])),
            "turnover": num(f[7]),
            "leaderCode": f[8],
            "leaderPct": num(f[9]),
            "leaderPrice": num(f[10]),
            "leaderChange": num(f[11]),
            "leaderName": f[12],
        })
    rows.sort(key=lambda r: r["changePct"], reverse=True)
    return rows


# ---------- 2. 腾讯实时报价 ----------
def fetch_quotes(codes):
    """codes: ['sh600519', ...] → {code: {...}}"""
    out = {}
    for i in range(0, len(codes), 20):
        batch = codes[i:i + 20]
        txt = fetch("https://qt.gtimg.cn/q=" + ",".join(batch),
                    referer="https://gu.qq.com/", encoding="gbk")
        for line in txt.strip().split(";"):
            line = line.strip()
            if not line.startswith("v_"):
                continue
            head, _, body = line.partition("=")
            code = head[2:]
            f = body.strip().strip('"').split("~")
            if len(f) < 40:
                continue
            out[code] = {
                "code": code,
                "name": f[1],
                "price": num(f[3]),
                "prevClose": num(f[4]),
                "open": num(f[5]),
                "volume": num(f[6]),
                "high": num(f[33]) if f[33] else num(f[33]),
                "low": num(f[34]),
                "turnover": num(f[37]) * 1e4,   # 成交额（万元 → 元）
                "changePct": num(f[32]),
                "turnoverRate": num(f[38]),
            }
    return out


# ---------- 3. 个股资金流 ----------
def fetch_flow(code):
    try:
        txt = fetch(
            "https://vip.stock.finance.sina.com.cn/quotes_service/api/json_v2.php/"
            f"MoneyFlow.ssi_ssfx_flzjtj?daima={code}")
        d = json.loads(txt)
        r0 = num(d.get("r0_in")) - num(d.get("r0_out"))
        r1 = num(d.get("r1_in")) - num(d.get("r1_out"))
        total = num(d.get("r0")) + num(d.get("r1")) + num(d.get("r2")) + num(d.get("r3"))
        main = r0 + r1
        return {
            "mainNet": main,
            "superNet": r0,
            "bigNet": r1,
            "mainNetPct": (main / total * 100) if total > 0 else 0.0,
        }
    except Exception as e:
        print("  flow miss", code, e)
        return None


# ---------- 4. 腾讯日K ----------
def fetch_kline(code, days=20):
    try:
        txt = fetch(
            "https://web.ifzq.gtimg.cn/appstock/app/fqkline/get"
            f"?param={code},day,,,{days},qfq",
            referer="https://gu.qq.com/")
        d = json.loads(txt)
        node = d["data"][code]
        arr = node.get("qfqday") or node.get("day") or []
        return [{"date": r[0], "close": num(r[2])} for r in arr][-days:]
    except Exception as e:
        print("  kline miss", code, e)
        return []


def fmt_num(v, digits=2):
    s = f"{v:.{digits}f}"
    return s


def main():
    print("拉取行业板块…")
    sectors = fetch_sectors()
    print(f"  板块 {len(sectors)} 个；领涨：{sectors[0]['name']} {sectors[0]['changePct']}%")

    top_sectors = sectors[:12]
    # 龙头股：各板块领涨股
    leader_codes = []
    for s in top_sectors:
        lc = s["leaderCode"]
        if lc and lc not in leader_codes:
            leader_codes.append(lc)
    # 内置 6 只标的
    own = ["sz000001", "sz000858", "sz002594", "sz300750", "sh600519", "sh601318"]
    quote_codes = list(dict.fromkeys(own + leader_codes))

    print(f"拉取报价 {len(quote_codes)} 只…")
    quotes = fetch_quotes(quote_codes)

    print("拉取资金流…")
    flows = []
    for c in quote_codes:
        q = quotes.get(c)
        if not q:
            continue
        fl = fetch_flow(c)
        if not fl:
            continue
        flows.append({
            "code": c, "name": q["name"], "price": q["price"],
            "changePct": q["changePct"], "turnover": q["turnover"],
            "mainNet": fl["mainNet"], "mainNetPct": fl["mainNetPct"],
        })
        time.sleep(0.12)
    flows.sort(key=lambda x: x["mainNet"], reverse=True)

    print("拉取龙头日K…")
    leaders = []
    for s in top_sectors:
        c = s["leaderCode"]
        q = quotes.get(c, {})
        fl = next((f for f in flows if f["code"] == c), None)
        kl = fetch_kline(c, 20)
        if not kl:
            continue
        leaders.append({
            "code": c,
            "name": s["leaderName"] or q.get("name", c),
            "sectorName": s["name"],
            "sectorPct": s["changePct"],
            "changePct": s["leaderPct"],
            "price": s["leaderPrice"] or q.get("price", 0),
            "mainNet": fl["mainNet"] if fl else 0.0,
            "kline": kl,
        })
        time.sleep(0.12)

    # 数据时间：取报价接口的时间戳
    as_of = time.strftime("%Y-%m-%d %H:%M")
    try:
        txt = fetch("https://qt.gtimg.cn/q=sh000001", referer="https://gu.qq.com/", encoding="gbk")
        f = txt.split("~")
        ts = f[30] if len(f) > 30 else ""
        if len(ts) >= 14:
            as_of = f"{ts[0:4]}-{ts[4:6]}-{ts[6:8]} {ts[8:10]}:{ts[10:12]}"
    except Exception:
        pass

    # ---------- 输出 TS ----------
    lines = []
    lines.append("// 由 tools/fetch_market_snapshot.py 自动生成，数据来自新浪/腾讯公开行情接口")
    lines.append("// 请勿手工修改；如需更新快照请重新运行脚本")
    lines.append("import type { SectorRow, FlowRow, LeaderRow } from '../types'")
    lines.append("")
    lines.append(f"export const asOf = '{as_of}'")
    lines.append(f"export const source = '新浪财经 / 腾讯证券'")
    lines.append("")
    lines.append("export const sectors: SectorRow[] = [")
    for s in sectors:
        lines.append(
            "  { code: '%s', name: '%s', count: %d, changePct: %s, turnover: %d, "
            "leaderCode: '%s', leaderName: '%s', leaderPct: %s }," % (
                s["code"], s["name"], s["count"], fmt_num(s["changePct"]),
                int(s["turnover"]), s["leaderCode"], s["leaderName"], fmt_num(s["leaderPct"])))
    lines.append("]")
    lines.append("")
    lines.append("export const flows: FlowRow[] = [")
    for f in flows:
        lines.append(
            "  { code: '%s', name: '%s', price: %s, changePct: %s, turnover: %d, "
            "mainNet: %d, mainNetPct: %s }," % (
                f["code"], f["name"], fmt_num(f["price"]), fmt_num(f["changePct"]),
                int(f["turnover"]), int(f["mainNet"]), fmt_num(f["mainNetPct"])))
    lines.append("]")
    lines.append("")
    lines.append("export const leaders: LeaderRow[] = [")
    for l in leaders:
        ps = ",".join(fmt_num(k["close"]) for k in l["kline"])
        ds = ",".join("'%s'" % k["date"][5:].replace("-", "/") for k in l["kline"])
        lines.append(
            "  { code: '%s', name: '%s', sectorName: '%s', sectorPct: %s, "
            "changePct: %s, price: %s, mainNet: %d, kline: [%s], dates: [%s] }," % (
                l["code"], l["name"], l["sectorName"], fmt_num(l["sectorPct"]),
                fmt_num(l["changePct"]), fmt_num(l["price"]), int(l["mainNet"]), ps, ds))
    lines.append("]")
    lines.append("")

    with open(OUT, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    size = os.path.getsize(OUT)
    print(f"\n写出 {OUT}  {size//1024}KB")
    print(f"asOf={as_of}  sectors={len(sectors)}  flows={len(flows)}  leaders={len(leaders)}")


if __name__ == "__main__":
    main()
