#!/usr/bin/env python3
# LightWriter のアイコンを描く。案を並べて見比べることもできる（手元の新しい Mac で実行。Pillow が必要）
#   python3 tools/make_icon.py --final       → resources/icon_1024.png（本番。案 B）
#   python3 tools/make_icon.py 出力フォルダ   → 案 A・B・C と見比べ用の compare.png
import math, os, sys
from PIL import Image, ImageDraw, ImageFilter, ImageChops

S = 1024
args = [a for a in sys.argv[1:] if not a.startswith("--")]
OUT = args[0] if args else "resources/icon_variants"

def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(len(a)))

def radial(size, inner, outer, center=None, radius=None):
    # 中心から外へ色が変わる円のグラデーション
    w, h = size
    cx, cy = center or (w / 2, h / 2)
    r = radius or max(w, h) / 2
    img = Image.new("RGBA", size)
    px = img.load()
    for y in range(h):
        for x in range(w):
            t = min(1.0, math.hypot(x - cx, y - cy) / r)
            px[x, y] = lerp(inner, outer, t)
    return img

def vertical(size, top, bottom):
    w, h = size
    img = Image.new("RGBA", size)
    d = ImageDraw.Draw(img)
    for y in range(h):
        d.line((0, y, w, y), fill=lerp(top, bottom, y / float(h - 1)))
    return img

def shadow_of(layer, dx, dy, blur, strength):
    sh = Image.new("RGBA", layer.size, (0, 0, 0, 0))
    sh.putalpha(layer.split()[3].point(lambda a: int(a * strength)))
    sh = sh.transform(layer.size, Image.AFFINE, (1, 0, -dx, 0, 1, -dy)).filter(ImageFilter.GaussianBlur(blur))
    return sh

def feather(P0, P1, P2, widths=(135, 78), edge=(110, 175, 235), center=(255, 255, 255),
            shaft_col=(240, 244, 250), barb_alpha=120, cuts=True, cut_depth=0.55):
    """2 次ベジェの軸に沿って羽根を描いた層を返す"""
    def bez(t):
        return ((1 - t) ** 2 * P0[0] + 2 * (1 - t) * t * P1[0] + t * t * P2[0],
                (1 - t) ** 2 * P0[1] + 2 * (1 - t) * t * P1[1] + t * t * P2[1])
    def tan(t):
        dx = 2 * (1 - t) * (P1[0] - P0[0]) + 2 * t * (P2[0] - P1[0])
        dy = 2 * (1 - t) * (P1[1] - P0[1]) + 2 * t * (P2[1] - P1[1])
        l = math.hypot(dx, dy)
        return dx / l, dy / l
    def hw(t, side):
        if t < 0.2:
            return 0
        u = (t - 0.2) / 0.8
        return (math.sin(math.pi * min(1.0, u)) ** 0.6) * (1.0 - 0.45 * u) * (widths[0] if side > 0 else widths[1])
    def edge_pt(t, side, k=1.0):
        x, y = bez(t); tx, ty = tan(t); nx, ny = -ty * side, tx * side
        w = hw(t, side) * k
        return x + nx * w + tx * w * 0.35, y + ny * w + ty * w * 0.35

    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    N = 160
    ts = [0.2 + 0.8 * i / N for i in range(N + 1)]
    for side in (1, -1):
        spine = [bez(t) for t in reversed(ts)]
        for k in range(24, 0, -1):
            f = k / 24.0
            band = []
            for t in ts:
                x, y = bez(t); ex, ey = edge_pt(t, side)
                band.append((x + (ex - x) * f, y + (ey - y) * f))
            d.polygon(band + spine, fill=lerp(center, edge, f ** 1.4) + (255,))
    # 羽根の筋は別の層に描いて重ねる（同じ層に半透明で描くと、そこだけ透けて背景の色が出てしまう）
    barbs = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    bd = ImageDraw.Draw(barbs)
    for side in (1, -1):
        for i in range(6, N - 4, 5):
            t = ts[i]
            x, y = bez(t); tx, ty = tan(t); nx, ny = -ty * side, tx * side
            w = hw(t, side) * 0.95
            ex, ey = x + nx * w + tx * w * 0.35, y + ny * w + ty * w * 0.35
            mx, my = x + nx * w * 0.5 + tx * w * 0.08, y + ny * w * 0.5 + ty * w * 0.08
            bd.line((x, y, mx, my, ex, ey), fill=(255, 255, 255, barb_alpha), width=3, joint="curve")
    barbs.putalpha(ImageChops.multiply(barbs.split()[3], layer.split()[3]))   # 羽根の外にはみ出さない
    layer = Image.alpha_composite(layer, barbs)
    if cuts:
        mask = Image.new("L", (S, S), 255)
        md = ImageDraw.Draw(mask)
        for (t, side) in ((0.58, 1), (0.74, -1), (0.45, -1)):
            x, y = bez(t); tx, ty = tan(t)
            ex, ey = edge_pt(t, side, 1.1)
            mx, my = edge_pt(t, side, cut_depth)
            md.polygon([(ex, ey), (mx, my), (ex - tx * 16, ey - ty * 16)], fill=0)
        layer.putalpha(ImageChops.multiply(layer.split()[3], mask))
    d = ImageDraw.Draw(layer)
    shaft = [bez(0.97 * i / 200.0) for i in range(201)]
    d.line(shaft, fill=shaft_col + (255,), width=12, joint="curve")
    return layer

def rounded_mask(box, radius):
    m = Image.new("L", (S, S), 0)
    ImageDraw.Draw(m).rounded_rectangle(box, radius=radius, fill=255)
    return m

def gloss(img, box, radius, strength=150):
    # 上半分のつやつやした光（Aqua らしさ）
    x0, y0, x1, y1 = box
    g = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    gd = ImageDraw.Draw(g)
    h = (y1 - y0) * 0.48
    for i in range(int(h)):
        a = int(strength * (1 - i / h) ** 1.6)
        gd.line((x0, y0 + i, x1, y0 + i), fill=(255, 255, 255, a))
    shape = Image.new("L", (S, S), 0)
    ImageDraw.Draw(shape).rounded_rectangle((x0 + 30, y0 + 18, x1 - 30, y0 + h + 40), radius=radius, fill=255)
    g.putalpha(ImageChops.multiply(g.split()[3], shape))
    return Image.alpha_composite(img, g)

# ---------- 案 A：深い青の宝石のような丸いタイルに、白く光る羽根 ----------
def variant_a():
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    box = (90, 90, 934, 934)
    tile = radial((S, S), (70, 150, 245, 255), (10, 40, 120, 255), center=(512, 380), radius=650)
    m = rounded_mask(box, 200)
    base = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    base.paste(tile, (0, 0), m)
    img = Image.alpha_composite(img, shadow_of(base, 0, 24, 26, 0.55))
    img = Image.alpha_composite(img, base)
    # 縁取り
    ImageDraw.Draw(img).rounded_rectangle(box, radius=200, outline=(15, 45, 110, 255), width=6)
    f = feather((300, 860), (470, 560), (820, 150), widths=(150, 90),
                edge=(150, 205, 255), center=(255, 255, 255), shaft_col=(255, 255, 255), barb_alpha=150)
    glow = Image.new("RGBA", (S, S), (180, 225, 255, 0))
    glow.putalpha(f.split()[3].point(lambda a: int(a * 0.9)))
    glow = glow.filter(ImageFilter.GaussianBlur(30))
    img = Image.alpha_composite(img, glow)
    img = Image.alpha_composite(img, f)
    img = gloss(img, box, 170, 120)
    return img

# ---------- 案 B：夜空の色のタイルに、羽根の先から光の線（書いた文字の軌跡） ----------
def variant_b():
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    box = (90, 90, 934, 934)
    tile = vertical((S, S), (40, 50, 110, 255), (10, 12, 40, 255))
    m = rounded_mask(box, 180)
    base = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    base.paste(tile, (0, 0), m)
    img = Image.alpha_composite(img, shadow_of(base, 0, 24, 26, 0.55))
    img = Image.alpha_composite(img, base)
    # 光の線：左下に小さく書いた、崩した筆記体の「w」。書き終わりが羽ペンの先につながる
    #（開発者のサンプル resources/icon_1024_2.png の比率に合わせた）
    trail = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    keys = [(168, 700), (188, 778), (216, 832), (246, 806), (266, 744),
            (282, 800), (305, 836), (330, 830), (350, 812)]
    def catmull(p0, p1, p2, p3, t):
        # 点と点をなめらかな曲線でつなぐ（Catmull-Rom 曲線）
        t2, t3 = t * t, t * t * t
        return tuple(0.5 * ((2 * p1[k]) + (-p0[k] + p2[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t2
                            + (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * t3) for k in range(2))
    ext = [keys[0]] + keys + [keys[-1]]
    pts = []
    for i in range(1, len(ext) - 2):
        for j in range(40):
            pts.append(catmull(ext[i - 1], ext[i], ext[i + 1], ext[i + 2], j / 40.0))
    pts.append(keys[-1])
    # 縁がギザギザにならないよう、2 倍の大きさで描いてから縮める
    big = Image.new("RGBA", (S * 2, S * 2), (0, 0, 0, 0))
    ImageDraw.Draw(big).line([(x * 2, y * 2) for (x, y) in pts], fill=(255, 220, 120, 255), width=52, joint="curve")
    trail = big.resize((S, S), Image.LANCZOS)
    glow = trail.filter(ImageFilter.GaussianBlur(18))
    glow2 = trail.filter(ImageFilter.GaussianBlur(6))
    img = Image.alpha_composite(img, glow)
    img = Image.alpha_composite(img, glow)
    img = Image.alpha_composite(img, glow2)
    img = Image.alpha_composite(img, trail)
    # 羽ペン：ペン先は w の書き終わり。そこから右上の角へ、対角線に近い向きに大きく置く
    tip = pts[-1]
    f = feather(tip, (560, 520), (850, 175), widths=(228, 168),
                edge=(255, 200, 110), center=(255, 252, 240), shaft_col=(255, 250, 235), barb_alpha=150,
                cut_depth=0.8)
    img = Image.alpha_composite(img, shadow_of(f, 10, 16, 14, 0.5))
    img = Image.alpha_composite(img, f)
    img = gloss(img, box, 160, 70)
    return img

# ---------- 案 C：赤い原稿用紙のマス目に、大きな白い羽根 ----------
def variant_c():
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    box = (150, 110, 874, 914)
    page = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    pd = ImageDraw.Draw(page)
    pd.rounded_rectangle(box, radius=24, fill=(255, 251, 242, 255))
    # 原稿用紙のマス（朱色）
    red = (215, 70, 55, 255)
    gx0, gy0, gx1, gy1 = 210, 170, 814, 854
    cols, rows = 6, 7
    cw = (gx1 - gx0) / cols
    ch = (gy1 - gy0) / rows
    pd.rectangle((gx0, gy0, gx1, gy1), outline=red, width=8)
    for c in range(1, cols):
        x = gx0 + cw * c
        pd.line((x, gy0, x, gy1), fill=red, width=4)
        pd.line((x - 14, gy0, x - 14, gy1), fill=red, width=2)   # 行間の細い線
    for r in range(1, rows):
        y = gy0 + ch * r
        pd.line((gx0, y, gx1, y), fill=red, width=3)
    page = page.rotate(-5, resample=Image.BICUBIC, center=(512, 512))
    img = Image.alpha_composite(img, shadow_of(page, 14, 24, 24, 0.5))
    img = Image.alpha_composite(img, page)
    f = feather((230, 930), (470, 560), (905, 105), widths=(170, 100),
                edge=(120, 170, 230), center=(255, 255, 255), shaft_col=(250, 250, 255), barb_alpha=130)
    img = Image.alpha_composite(img, shadow_of(f, 22, 30, 18, 0.45))
    img = Image.alpha_composite(img, f)
    return img

if "--final" in sys.argv:
    # 本番のアイコン（案 B に決定 2026-11-30）
    variant_b().save("resources/icon_1024.png")
    print("resources/icon_1024.png")
    sys.exit(0)

os.makedirs(OUT, exist_ok=True)
variants = {"A": variant_a(), "B": variant_b(), "C": variant_c()}
for name, im in variants.items():
    im.save(os.path.join(OUT, "icon_%s.png" % name))

# 見比べ用：大きい絵と、Dock・Finder の大きさ（128・32）を並べる
sheet = Image.new("RGBA", (3 * 420, 560), (236, 236, 236, 255))
sd = ImageDraw.Draw(sheet)
for i, (name, im) in enumerate(variants.items()):
    x = i * 420 + 10
    sheet.alpha_composite(im.resize((400, 400), Image.LANCZOS), (x, 10))
    sheet.alpha_composite(im.resize((128, 128), Image.LANCZOS), (x + 40, 420))
    sheet.alpha_composite(im.resize((32, 32), Image.LANCZOS), (x + 220, 470))
    sd.text((x + 300, 470), name, fill=(0, 0, 0, 255))
sheet.save(os.path.join(OUT, "compare.png"))
print(os.path.join(OUT, "compare.png"))
