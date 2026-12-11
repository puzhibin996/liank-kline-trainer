"""生成「练K」应用图标（Android adaptive icon + 兼容图标 + Web 图标）。

设计：白色 "K" 字主体，右上臂为红色阳线、右下臂为绿色阴线（A股红涨绿跌），
置于深蓝色自适应图标背景上。纯代码绘制，带透明通道，缩放到各密度。
"""
import os
import math
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORK = os.path.join(ROOT, "build", "icon_work")
os.makedirs(WORK, exist_ok=True)

# 色板
WHITE = (245, 247, 250, 255)
RED = (245, 63, 63, 255)        # A股红涨
GREEN = (12, 190, 106, 255)     # A股绿跌
NAVY_TOP = (22, 35, 63, 255)    # 背景渐变上端
NAVY_BOT = (9, 16, 30, 255)     # 背景渐变下端


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def round_line(draw, p1, p2, width, fill):
    """带圆头的粗直线。"""
    width = max(1, int(round(width)))
    r = width / 2
    draw.line([p1, p2], fill=fill, width=width)
    draw.ellipse([p1[0] - r, p1[1] - r, p1[0] + r, p1[1] + r], fill=fill)
    draw.ellipse([p2[0] - r, p2[1] - r, p2[0] + r, p2[1] + r], fill=fill)


def draw_glyph(size, colors):
    """在 size×size 透明画布中央绘制 K+蜡烛 图形。colors: dict(white/red/green)。"""
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    # 参考几何（参考单位）：K 包围盒约 290 宽 × 620 高
    ref_w, ref_h = 290, 620
    target_h = size * 0.64  # 留足自适应图标安全区
    scale = target_h / ref_h
    cx, cy = size / 2, size / 2
    ox = cx - (ref_w * scale) / 2
    oy = cy - (ref_h * scale) / 2

    def pt(x, y):
        return (ox + x * scale, oy + y * scale)

    w, r, g = colors["white"], colors["red"], colors["green"]
    sw = 80 * scale  # 字干宽度
    body_t = 54 * scale  # 蜡烛实体粗
    wick_t = max(2, int(round(16 * scale)))  # 影线粗

    # 字干
    d.rounded_rectangle([pt(0, 20), pt(80, 600)], radius=sw * 0.24, fill=w)
    # 右上臂：红色阳线（实体 + 上影线），从字干上部向右上
    round_line(d, pt(80, 185), pt(225, 60), body_t, r)        # 实体
    round_line(d, pt(225, 60), pt(286, 8), wick_t, r)          # 上影线
    # 右下臂：绿色阴线（实体 + 下影线），从字干下部向右下
    round_line(d, pt(80, 420), pt(225, 548), body_t, g)        # 实体
    round_line(d, pt(225, 548), pt(286, 600), wick_t, g)       # 下影线
    return img


def make_foreground(size):
    """自适应前景图：K 图形 + 柔和投影。"""
    glyph = draw_glyph(size, {"white": WHITE, "red": RED, "green": GREEN})
    shadow = draw_glyph(size, {"white": (0, 0, 0, 150), "red": (0, 0, 0, 150),
                               "green": (0, 0, 0, 150)})
    shadow = shadow.filter(ImageFilter.GaussianBlur(radius=max(2, size * 0.012)))
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.alpha_composite(shadow, (0, max(2, int(size * 0.012))))
    out.alpha_composite(glyph)
    return out


def make_background(size):
    """深蓝渐变背景（用于兼容/位图图标）。"""
    bg = Image.new("RGBA", (size, size), (0, 0, 0, 255))
    d = ImageDraw.Draw(bg)
    for y in range(size):
        t = y / max(1, size - 1)
        # 轻微 S 曲线，让上下更实、中间过渡
        t = t * t * (3 - 2 * t)
        col = lerp(NAVY_TOP, NAVY_BOT, t)
        d.line([(0, y), (size, y)], fill=col + (255,))
    # 中央微弱高光（径向）
    glow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    cx = cy = size / 2
    for rad in range(int(size * 0.55), 0, -1):
        a = int(40 * (1 - rad / (size * 0.55)))
        gd.ellipse([cx - rad, cy - rad, cx + rad, cy + rad],
                   fill=(60, 90, 150, a))
    glow = glow.filter(ImageFilter.GaussianBlur(radius=size * 0.05))
    bg.alpha_composite(glow)
    return bg


def composite_icon(size, fg_scale=0.60, rounded=0.0):
    """背景 + 前景合成完整图标（用于兼容位图标 / Web）。"""
    bg = make_background(size)
    fg = make_foreground(int(size * fg_scale))
    # 居中贴 fg 到 bg
    px = (size - fg.width) // 2
    py = (size - fg.height) // 2
    bg.alpha_composite(fg, (px, py))
    if rounded > 0:
        mask = Image.new("L", (size, size), 0)
        md = ImageDraw.Draw(mask)
        md.rounded_rectangle([0, 0, size, size], radius=int(size * rounded), fill=255)
        out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        out.paste(bg, (0, 0), mask)
        return out
    return bg


def save(img, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path, "PNG")
    print("wrote", os.path.relpath(path, ROOT))


def main():
    res = os.path.join(ROOT, "android", "app", "src", "main", "res")

    # 1) 自适应前景（108dp）各密度
    fg_sizes = {"mdpi": 108, "hdpi": 162, "xhdpi": 216, "xxhdpi": 324, "xxxhdpi": 432}
    for dens, px in fg_sizes.items():
        save(make_foreground(px),
             os.path.join(res, f"drawable-{dens}", "ic_launcher_foreground.png"))

    # 2) 兼容 ic_launcher.png（48dp）各密度：完整位图
    ic_sizes = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
    for dens, px in ic_sizes.items():
        save(composite_icon(px, fg_scale=0.62),
             os.path.join(res, f"mipmap-{dens}", "ic_launcher.png"))

    # 3) Web 图标（主图 512，带圆角，作为 PWA / favicon）
    master = composite_icon(1024, fg_scale=0.62, rounded=0.22)
    save(master, os.path.join(WORK, "icon_master_1024.png"))
    web = os.path.join(ROOT, "web")
    save(master.resize((512, 512), Image.LANCZOS),
         os.path.join(web, "icons", "Icon-512.png"))
    save(master.resize((192, 192), Image.LANCZOS),
         os.path.join(web, "icons", "Icon-192.png"))
    # maskable 版本：图形居中、背景铺满（已是满铺），留安全区即可，直接复用
    save(master.resize((512, 512), Image.LANCZOS),
         os.path.join(web, "icons", "Icon-maskable-512.png"))
    save(master.resize((192, 192), Image.LANCZOS),
         os.path.join(web, "icons", "Icon-maskable-192.png"))
    save(master.resize((512, 512), Image.LANCZOS), os.path.join(web, "favicon.png"))

    # 4) 预览图：并排展示 自适应前景 / 完整图标
    prev = Image.new("RGBA", (700, 360), (30, 34, 44, 255))
    fg_prev = make_foreground(256)
    full_prev = composite_icon(256, fg_scale=0.62, rounded=0.22)
    prev.alpha_composite(fg_prev, (60, 52))
    prev.alpha_composite(full_prev, (384, 52))
    save(prev, os.path.join(WORK, "icon_preview.png"))
    print("done.")


if __name__ == "__main__":
    main()
