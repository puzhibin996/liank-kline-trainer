"""把 Flutter 版内置的真实历史日线数据，精简导出为小程序 Taro 数据文件。

输出到 liank-miniapp/src/data/klines/<code>.ts，字段去掉 amount、volume 取整，
保持真实历史行情（BaoStock/AKShare），用于小程序端 K 线训练回放。
"""
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets", "market")
OUT = os.path.join(ROOT, "liank-miniapp", "src", "data", "klines")
os.makedirs(OUT, exist_ok=True)

CODES = ["000001", "000858", "002594", "300750", "600519", "601318"]


def fmt(x):
    # 价格最多 3 位小数，去掉多余的 0
    s = f"{x:.3f}".rstrip("0").rstrip(".")
    return s if s else "0"


def main():
    index_entries = []
    for code in CODES:
        with open(os.path.join(SRC, f"daily_{code}.json"), encoding="utf-8") as f:
            data = json.load(f)
        name = data["name"]
        bars = data["bars"]
        lines = []
        for b in bars:
            date, o, h, l, c, vol = b[0], b[1], b[2], b[3], b[4], b[5]
            lines.append(
                f"  ['{date}',{fmt(o)},{fmt(h)},{fmt(l)},{fmt(c)},{int(vol)}],"
            )
        body = "\n".join(lines)
        content = (
            f"// {name}（{code}）真实历史日线 · 共 {len(bars)} 根 · {bars[0][0]} ~ {bars[-1][0]}\n"
            f"// 字段: [日期, 开, 高, 低, 收, 成交量(股)] · 数据来源 BaoStock/AKShare\n"
            f"import type {{ RawBar }} from '../../types'\n\n"
            f"export const code = '{code}'\n"
            f"export const name = '{name}'\n"
            f"const bars: RawBar[] = [\n{body}\n]\n\n"
            f"export default {{ code, name, bars }}\n"
        )
        path = os.path.join(OUT, f"{code}.ts")
        with open(path, "w", encoding="utf-8") as f:
            f.write(content)
        size = os.path.getsize(path)
        index_entries.append((code, name, len(bars), size))
        print(f"wrote {code}.ts  {name}  bars={len(bars)}  {size//1024}KB")

    # 汇总索引文件
    imports = "\n".join(
        f"import k{c} from './{c}'" for c, _, _, _ in index_entries
    )
    items = "\n".join(
        f"  {{ code: '{c}', name: k{c}.name, bars: k{c}.bars }}," for c, _, _, _ in index_entries
    )
    index_content = (
        "// 6 只标的真实历史日线数据汇总\n"
        "import type { Instrument } from '../../types'\n"
        f"{imports}\n\n"
        "export const instruments: Instrument[] = [\n"
        f"{items}\n]\n"
    )
    with open(os.path.join(OUT, "index.ts"), "w", encoding="utf-8") as f:
        f.write(index_content)
    total = sum(s for _, _, _, s in index_entries)
    print(f"\nindex.ts written, total data = {total//1024}KB")


if __name__ == "__main__":
    main()
