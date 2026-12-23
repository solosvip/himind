"""推特这条线第 24 张：从 量前台颜色.sh 截的图里读 Craft 某一块是什么颜色、比底压了多深的黑。

Craft 的灰字、图标、选中和悬停的灰块、分隔线都是在底上压一层半透明的黑：底色前台后台不一样（前台跟着桌面壁纸变），
压多深不变，所以拿「压了多深」和 DESIGN.md 里 rgba(0, 0, 0, a) 那些令牌比。

用法：python 读颜色.py <截图> <块>…
  块：标签=左,上,宽,高（单位是点，和窗口左上角对齐；截图是 2 倍，自己换算）
      第一块当「底」，后面每块印出颜色、比底压了多深的黑
      标签后面写 @字（如 表头@字=…）读字和图标：取块里最深的那一点（去掉最深 2% 的杂点），不取中位数
要 numpy、Pillow：用 实验/向量模型测试/.venv 的 Python。截图带的是 Display P3：灰色在 P3 和 sRGB 里数一样，彩色要先转 sRGB 再读。
"""
import sys

import numpy as np
from PIL import Image


def hexof(rgb):
    return "#" + "".join(f"{round(v):02X}" for v in rgb)


def main():
    path, *blocks = sys.argv[1:]
    image = np.asarray(Image.open(path).convert("RGB")).astype(float)
    scale = 2  # 截的是视网膜屏：1 点 = 2 像素
    base = None
    for block in blocks:
        label, box = block.split("=")
        x, y, w, h = (round(float(v) * scale) for v in box.split(","))
        pixels = image[y:y + h, x:x + w].reshape(-1, 3)
        if label.endswith("@字"):
            order = np.argsort(pixels.mean(axis=1))
            color = pixels[order[len(order) * 2 // 100]]
        else:
            color = np.median(pixels, axis=0)
        line = f"{label}：{hexof(color)}"
        if base is None:
            base = color
        else:
            line += f"，比底压了 {1 - color.mean() / base.mean():.3f} 的黑"
        print(line)


if __name__ == "__main__":
    main()
