"""原型截图和原生截图逐像素比：分区域报差多少，出一张差异图和几张给人看的对比图（上原型、下原生）。
用法：python 比对.py <原型.png> <原生.png> <输出前缀>
两张都是 1440×900 的窗口按 2 倍截的。原生截图带着屏幕的色彩描述（这台是 P3 屏），先换成标准的 sRGB 再比，
不然同一个颜色写出来的数不一样；原生窗口四个圆角外面是透明的，垫白底再比。"""
import io
import sys

import numpy as np
from PIL import Image, ImageCms, ImageDraw, ImageFont

proto_path, native_path, prefix = sys.argv[1:4]
SRGB = ImageCms.createProfile("sRGB")


def load(path):
    im = Image.open(path)
    icc = im.info.get("icc_profile")
    rgba = im.convert("RGBA")
    flat = Image.new("RGBA", rgba.size, (255, 255, 255, 255))
    flat.alpha_composite(rgba)
    rgb = flat.convert("RGB")
    if icc:
        rgb = ImageCms.profileToProfile(rgb, ImageCms.ImageCmsProfile(io.BytesIO(icc)), SRGB, outputMode="RGB")
    return rgb


a, b = load(proto_path), load(native_path)
A, B = np.asarray(a).astype(int), np.asarray(b).astype(int)
d = np.abs(A - B).max(axis=2)

# 区域都按「点」写（截图是 2 倍）
REGIONS = {
    "整个窗口": (0, 0, 1440, 900),
    "侧栏面板": (8, 8, 280, 892),
    "侧栏顶上（窗口按钮那一条）": (8, 8, 280, 52),
    "侧栏的字和图标": (8, 52, 280, 880),
    "列表栏": (288, 0, 936, 900),
    "列表工具栏": (288, 0, 936, 52),
    "详情栏": (936, 0, 1440, 900),
    "详情工具栏": (936, 0, 1440, 52),
}
print(f"{'区域':<16}{'差>8 的像素':>12}{'差>32 的像素':>14}{'平均差':>8}")
for name, (x0, y0, x1, y1) in REGIONS.items():
    r = d[y0 * 2:y1 * 2, x0 * 2:x1 * 2]
    print(f"{name:<16}{100 * (r > 8).mean():>11.1f}%{100 * (r > 32).mean():>13.1f}%{r.mean():>8.1f}")

Image.fromarray(np.clip(d * 4, 0, 255).astype("uint8")).save(f"{prefix}-差异图.png")

try:
    font = ImageFont.truetype("/System/Library/Fonts/Hiragino Sans GB.ttc", 26)
except OSError:
    font = ImageFont.load_default()


def pair(name, x0, y0, x1, y1):
    box = (x0 * 2, y0 * 2, x1 * 2, y1 * 2)
    w, h = box[2] - box[0], box[3] - box[1]
    out = Image.new("RGB", (w, h * 2 + 100), "white")
    draw = ImageDraw.Draw(out)
    draw.text((8, 6), "原型（网页仿的，Chrome 渲染）", fill=(110, 110, 115), font=font)
    out.paste(a.crop(box), (0, 44))
    draw.text((8, h + 56), "原生（系统部件 + Safari 同款网页引擎）", fill=(110, 110, 115), font=font)
    out.paste(b.crop(box), (0, h + 96))
    out.save(f"{prefix}-对比-{name}.png")


pair("侧栏顶上", 0, 0, 290, 250)
pair("侧栏底部", 0, 1000 // 2 + 300, 290, 900)
pair("列表工具栏", 288, 0, 936, 64)
pair("详情", 936, 0, 1440, 230)
