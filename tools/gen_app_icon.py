"""生成「练K」应用图标（Android adaptive icon + 兼容图标 + Web 图标）。

设计：深海军蓝对角渐变 + 极淡 K 线网格的图表背景；K 字干为白→浅蓝渐变，
右上臂是红色渐变阳线、右下臂是绿色渐变阴线（A股红涨绿跌），
蜡烛带圆角、发光、投影与顶端星芒高光。
统一在 1024 超采样画布绘制，再缩放到各密度，保证小尺寸清晰。
"""
import os
import math
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORK = os.path.join(ROOT, "build", "icon_work")
os.makedirs(WORK, exist_ok=True)

SUPER = 1024  # 超采样画布

# 色板
K_TOP = (255, 255, 255, 255)
K_BOT = (172, 196, 255, 255)
RED_TOP = (255, 126, 114, 255)
RED_BOT = (238, 44, 70, 255)
GREEN_TOP = (80, 230, 170, 255)
GREEN_BOT = (8, 176, 120, 255)
NAVY_TOP = (32, 47, 86, 255)
NAVY_BOT = (7, 11, 20, 255)
BRAND = (86, 122, 255)


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(4))


def vgrad(w, h, top, bottom):
    """垂直渐变 RGBA 图。"""
    w, h = max(1, int(w)), max(1, int(h))
    img = Image.new("RGBA", (w, h))
    d = ImageDraw.Draw(img)
    for y in range(h):
        d.line([(0, y), (w, y)], fill=lerp(top, bottom, y / max(1, h - 1)))
    return img


def glow(img, center, radius, color, alpha):
    """叠加一处柔和径向光晕。"""
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cx, cy = center
    d.ellipse([cx - radius, cy - radius, cx + radius, cy + radius],
              fill=color + (alpha,))
    img.alpha_composite(layer.filter(ImageFilter.GaussianBlur(radius / 2.1)))


def make_background(size=SUPER):
    """对角深蓝渐变 + 品牌色光晕 + 极淡网格。"""
    big = vgrad(size * 2, size * 2, NAVY_TOP, NAVY_BOT).rotate(
        32, resample=Image.BICUBIC)
    bg = big.crop((size // 2, size // 2, size // 2 + size, size // 2 + size))
    glow(bg, (size * 0.22, size * 0.16), size * 0.52, BRAND, 74)
    glow(bg, (size * 0.86, size * 0.92), size * 0.42, (24, 190, 150), 34)
    # K 线网格：低于 6% 透明度，只提供图表氛围
    grid = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    gd = ImageDraw.Draw(grid)
    step = size / 7
    lw = max(1, size // 512)
    for i in range(1, 7):
        gd.line([(i * step, 0), (i * step, size)],
                fill=(150, 178, 235, 13), width=lw)
        gd.line([(0, i * step), (size, i * step)],
                fill=(150, 178, 235, 13), width=lw)
    bg.alpha_composite(grid.filter(ImageFilter.GaussianBlur(0.6)))
    return bg


def rounded_stem(width, height, radius, top, bottom):
    """K 字干：竖向渐变圆角矩形 + 左侧高光。"""
    body = vgrad(width, height, top, bottom)
    mask = Image.new("L", (width, height), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, width - 1, height - 1], radius=radius, fill=255)
    out = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    out.paste(body, (0, 0), mask)
    hl = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    hd = ImageDraw.Draw(hl)
    hd.line([(width * 0.24, radius * 0.7), (width * 0.24, height - radius * 0.7)],
            fill=(255, 255, 255, 120), width=max(2, int(width * 0.10)))
    out.alpha_composite(hl.filter(ImageFilter.GaussianBlur(width * 0.05)))
    return out


def make_candle(body_len, body_w, wick_len, wick_w, c_top, c_bot, angle):
    """竖直蜡烛（根部在底边中点），围绕根部旋转 angle 度。"""
    pad = 90
    bw, bl, wl, ww = int(body_w), int(body_len), int(wick_len), int(wick_w)
    w, h = bw + pad * 2, bl + wl + pad * 2
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cx = w / 2
    # 外端影线（圆头）
    d.line([(cx, pad), (cx, pad + wl + ww / 2)], fill=c_top, width=ww)
    d.ellipse([cx - ww / 2, pad - ww / 2, cx + ww / 2, pad + ww / 2], fill=c_top)
    # 实体：渐变 + 圆角
    body = vgrad(bw, bl, c_top, c_bot)
    mask = Image.new("L", (bw, bl), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, bw - 1, bl - 1], radius=bw * 0.30, fill=255)
    layer.paste(body, (pad, pad + wl), mask)
    # 实体左侧高光
    hl = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(hl).line(
        [(pad + bw * 0.24, pad + wl + 10), (pad + bw * 0.24, pad + wl + bl - 12)],
        fill=(255, 255, 255, 96), width=max(2, int(bw * 0.10)))
    layer.alpha_composite(hl.filter(ImageFilter.GaussianBlur(bw * 0.06)))
    anchor = (cx, pad + wl + bl)  # 根部
    return layer.rotate(angle, resample=Image.BICUBIC, center=anchor), anchor


def make_glyph(size=SUPER):
    """K 字 + 红绿蜡烛臂，带投影、发光与顶端星芒。"""
    s = size / SUPER
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))

    def P(x, y):
        return (x * s, y * s)

    stem_box = (340, 236, 432, 788)  # 字干
    red_anchor = P(452, 448)
    green_anchor = P(452, 580)
    red_angle = -56.0    # 右上
    green_angle = -122.0  # 右下

    red, ra = make_candle(230 * s, 64 * s, 88 * s, max(3, 17 * s),
                          RED_TOP, RED_BOT, red_angle)
    green, ga = make_candle(210 * s, 64 * s, 76 * s, max(3, 17 * s),
                            GREEN_TOP, GREEN_BOT, green_angle)
    stem = rounded_stem(int(92 * s), int(552 * s), 30 * s, K_TOP, K_BOT)

    red_pos = (int(red_anchor[0] - ra[0]), int(red_anchor[1] - ra[1]))
    green_pos = (int(green_anchor[0] - ga[0]), int(green_anchor[1] - ga[1]))
    stem_pos = (int(stem_box[0] * s), int(stem_box[1] * s))

    # 1) 整体投影
    shadow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    for layer, pos in ((red, red_pos), (green, green_pos), (stem, stem_pos)):
        shadow.alpha_composite(layer, pos)
    alpha = shadow.getchannel("A").point(lambda a: int(a * 0.55))
    black = Image.new("RGBA", (size, size), (3, 6, 14, 255))
    black.putalpha(alpha)
    img.alpha_composite(
        black.filter(ImageFilter.GaussianBlur(22 * s)), (0, int(12 * s)))

    # 2) 蜡烛同色发光
    for layer, pos, color in ((red, red_pos, (255, 70, 88)),
                              (green, green_pos, (24, 200, 140))):
        halo = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        halo.alpha_composite(layer, pos)
        a = halo.getchannel("A").point(lambda v: int(v * 0.42))
        tint = Image.new("RGBA", (size, size), color + (255,))
        tint.putalpha(a)
        img.alpha_composite(tint.filter(ImageFilter.GaussianBlur(26 * s)))

    # 3) 主体
    img.alpha_composite(stem, stem_pos)
    img.alpha_composite(red, red_pos)
    img.alpha_composite(green, green_pos)

    # 4) 阳线顶端星芒（突破高点的意象），尖端 = 根部 + (实体长 + 影线长) × 方向
    tip = (452 + 318 * math.sin(math.radians(56)),
           448 - 318 * math.cos(math.radians(56)))
    tx, ty = P(*tip)
    glow(img, (tx, ty), 34 * s, (255, 150, 140), 110)
    star = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    sd = ImageDraw.Draw(star)
    for dx, dy, ln in ((1, 0, 22), (0, 1, 22)):
        sd.line([(tx - dx * ln * s, ty - dy * ln * s),
                 (tx + dx * ln * s, ty + dy * ln * s)],
                fill=(255, 236, 230, 210), width=max(1, int(4 * s)))
    sd.ellipse([tx - 8 * s, ty - 8 * s, tx + 8 * s, ty + 8 * s],
               fill=(255, 246, 242, 255))
    img.alpha_composite(star.filter(ImageFilter.GaussianBlur(0.6 * s)))
    return img


def composite_icon(size=SUPER, rounded=0.0):
    """背景 + 图形合成完整图标（同一坐标系，自适应与兼容图标视觉一致）。"""
    bg = make_background(size)
    bg.alpha_composite(make_glyph(size))
    if rounded > 0:
        mask = Image.new("L", (size, size), 0)
        ImageDraw.Draw(mask).rounded_rectangle(
            [0, 0, size - 1, size - 1], radius=int(size * rounded), fill=255)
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
    master_fg = make_glyph(SUPER)

    # 1) 自适应前景（108dp）各密度
    for dens, px in {"mdpi": 108, "hdpi": 162, "xhdpi": 216,
                     "xxhdpi": 324, "xxxhdpi": 432}.items():
        save(master_fg.resize((px, px), Image.LANCZOS),
             os.path.join(res, f"drawable-{dens}", "ic_launcher_foreground.png"))

    # 2) 兼容 ic_launcher.png（48dp）各密度：完整位图
    master_full = composite_icon(SUPER)
    for dens, px in {"mdpi": 48, "hdpi": 72, "xhdpi": 96,
                     "xxhdpi": 144, "xxxhdpi": 192}.items():
        save(master_full.resize((px, px), Image.LANCZOS),
             os.path.join(res, f"mipmap-{dens}", "ic_launcher.png"))

    # 3) Web 图标（主图 1024，带圆角，作为 PWA / favicon）
    master = composite_icon(SUPER, rounded=0.22)
    save(master, os.path.join(WORK, "icon_master_1024.png"))
    web = os.path.join(ROOT, "web")
    for px in (512, 192):
        save(master.resize((px, px), Image.LANCZOS),
             os.path.join(web, "icons", f"Icon-{px}.png"))
        save(master_full.resize((px, px), Image.LANCZOS),
             os.path.join(web, "icons", f"Icon-maskable-{px}.png"))
    save(master.resize((512, 512), Image.LANCZOS), os.path.join(web, "favicon.png"))

    # 4) 预览图：完整图标 / 自适应前景 / 小尺寸可读性
    prev = Image.new("RGBA", (900, 400), (24, 28, 38, 255))
    prev.alpha_composite(composite_icon(300, rounded=0.22), (40, 50))
    prev.alpha_composite(master_fg.resize((300, 300), Image.LANCZOS), (380, 50))
    prev.alpha_composite(master_full.resize((96, 96), Image.LANCZOS), (730, 70))
    prev.alpha_composite(master_full.resize((48, 48), Image.LANCZOS), (790, 200))
    save(prev, os.path.join(WORK, "icon_preview.png"))
    print("done.")


if __name__ == "__main__":
    main()
