#!/usr/bin/env python3
"""生成 WikiGG 的 AppIcon（纯代码绘制，不调用任何生图模型）。"""
import json
import os

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "Resources", "Assets.xcassets")
OUT = os.path.join(ASSETS, "AppIcon.appiconset")

FONTS = [
    "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
    "/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf",
    "/System/Library/Fonts/Helvetica.ttc",
]

SLOTS = [
    ("20x20", "2x", 40), ("20x20", "3x", 60),
    ("29x29", "2x", 58), ("29x29", "3x", 87),
    ("40x40", "2x", 80), ("40x40", "3x", 120),
    ("60x60", "2x", 120), ("60x60", "3x", 180),
]

GREEN = (62, 142, 90)


def pick_font(size):
    for path in FONTS:
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size)
            except Exception:
                continue
    return ImageFont.load_default()


def make_icon(size=1024):
    img = Image.new("RGB", (size, size), "#1D2230")
    draw = ImageDraw.Draw(img)

    top, bottom = (36, 43, 58), (15, 19, 28)
    for y in range(size):
        t = y / max(size - 1, 1)
        draw.line([(0, y), (size, y)],
                  fill=tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)))

    # 右上角绿色柔光
    glow = Image.new("L", (size, size), 0)
    ImageDraw.Draw(glow).ellipse(
        [size * 0.45, -size * 0.35, size * 1.35, size * 0.55], fill=95)
    glow = glow.filter(ImageFilter.GaussianBlur(size * 0.13))
    img = Image.composite(Image.new("RGB", (size, size), GREEN), img, glow)
    img = img.convert("RGBA")

    # 半透明地球圆环
    overlay = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    od = ImageDraw.Draw(overlay)
    m = int(size * 0.155)
    od.ellipse([m, m, size - m, size - m], outline=(255, 255, 255, 46), width=max(3, int(size * 0.012)))
    od.ellipse([int(size * 0.425), m, int(size * 0.575), size - m],
               outline=(255, 255, 255, 40), width=max(2, int(size * 0.008)))
    od.arc([m + int(size * 0.10), m, size - m - int(size * 0.10), size - m],
           start=268, end=92, fill=(255, 255, 255, 40), width=max(2, int(size * 0.008)))
    img = Image.alpha_composite(img, overlay)

    draw = ImageDraw.Draw(img)

    # 中央 W
    font = pick_font(int(size * 0.50))
    text = "W"
    bbox = draw.textbbox((0, 0), text, font=font)
    tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
    draw.text(((size - tw) / 2 - bbox[0], (size - th) / 2 - bbox[1] - size * 0.015),
              text, font=font, fill=(255, 255, 255, 255))

    # 底部绿色胶囊
    bar_w, bar_h = int(size * 0.21), max(5, int(size * 0.018))
    bx, by = (size - bar_w) / 2, size * 0.765
    draw.rounded_rectangle([bx, by, bx + bar_w, by + bar_h], radius=bar_h / 2, fill=GREEN + (255,))

    return img.convert("RGB")


def main():
    os.makedirs(OUT, exist_ok=True)
    base = make_icon(1024)

    images = []
    for size_name, scale, px in SLOTS:
        name = "icon-%d.png" % px
        base.resize((px, px), Image.LANCZOS).save(os.path.join(OUT, name))
        images.append({"filename": name, "idiom": "iphone", "scale": scale, "size": size_name})

    base.save(os.path.join(OUT, "icon-1024.png"))
    images.append({"filename": "icon-1024.png", "idiom": "ios-marketing", "scale": "1x", "size": "1024x1024"})

    with open(os.path.join(OUT, "Contents.json"), "w") as f:
        json.dump({"images": images, "info": {"author": "xcode", "version": 1}}, f, indent=2)

    with open(os.path.join(ASSETS, "Contents.json"), "w") as f:
        json.dump({"info": {"author": "xcode", "version": 1}}, f, indent=2)

    base.save(os.path.join(ROOT, "tools", "icon-preview-1024.png"))
    print("icons written:", len(images))


if __name__ == "__main__":
    main()
