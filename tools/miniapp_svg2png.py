"""用无头 Chrome 把 tabBar SVG 渲染为透明 PNG（微信 tabBar 不支持 SVG）。"""
import os
import subprocess
import tempfile

CHROME = r"C:\Program Files\Google\Chrome\Application\chrome.exe"
SRC = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                   "liank-miniapp", "src", "assets", "tabbar")
SIZE = 96
names = ["trainer", "trainer-selected", "market", "market-selected",
         "forum", "forum-selected", "profile", "profile-selected"]

tmp = tempfile.mkdtemp(prefix="liank-svg-")
for n in names:
    with open(os.path.join(SRC, n + ".svg"), encoding="utf-8") as f:
        svg = f.read()
    html = (
        "<!doctype html><meta charset=utf-8>"
        "<style>html,body{margin:0;padding:0;background:transparent}"
        f"svg{{width:{SIZE}px;height:{SIZE}px;display:block}}</style>{svg}"
    )
    hp = os.path.join(tmp, n + ".html")
    with open(hp, "w", encoding="utf-8") as f:
        f.write(html)
    out = os.path.join(SRC, n + ".png")
    subprocess.run([
        CHROME, "--headless=new", "--disable-gpu", "--no-sandbox",
        "--default-background-color=00000000", f"--screenshot={out}",
        f"--window-size={SIZE},{SIZE}", hp
    ], capture_output=True, timeout=90)
    print(f"{n}.png  {os.path.getsize(out)}B")
print("done")
