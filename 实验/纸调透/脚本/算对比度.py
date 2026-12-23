"""推特这条线第 23 张：照 量纸调透.sh 截的真窗口和记下的灰字位置，算每段灰字和它身后底色的对比度（WCAG），
以及选中那一行的灰块和旁边没选中的那一行差多少。

灰字的颜色用窗口里此刻 c-text-2 的值（不透明的），底色从截图里那段字的格子里取：离字色最远的一半像素的中位数（去掉字形本身）。
用法：python 算对比度.py <结果文件夹>   （要 numpy、Pillow：用 实验/向量模型测试/.venv 的 Python）
"""
import json
import pathlib
import re
import sys

import numpy as np
from PIL import Image


def lin(c):
    c = np.asarray(c, dtype=float) / 255
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def luminance(rgb):
    r, g, b = lin(rgb)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(a, b):
    la, lb = sorted((luminance(a), luminance(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)


def crop(img, box, scale, inset=0.0):
    x, y, w, h = (box[k] * scale for k in ("x", "y", "w", "h"))
    dx, dy = w * inset, h * inset
    part = img[int(y + dy):int(y + h - dy), int(x + dx):int(x + w - dx), :3].reshape(-1, 3).astype(float)
    return part


def background(pixels, ink):
    far = np.linalg.norm(pixels - ink, axis=1)
    return np.median(pixels[far >= np.median(far)], axis=0)


def read_meta(path):
    meta = json.loads(path.read_text(encoding="utf-8"))
    return json.loads(meta) if isinstance(meta, str) else meta  # 检查口交回的是 JSON 文本再包一层


def main(folder: pathlib.Path):
    lines = ["| 纸 | 背景 | 灰字最低对比度 | 低于 4.5 的 | 选中灰块和旁边 |", "|---|---|---|---|---|"]
    worst = {}
    for meta_path in sorted(folder.glob("*.json")):
        meta = read_meta(meta_path)
        ink = np.array([int(v) for v in re.findall(r"\d+", meta["gray"])[:3]], dtype=float)
        for shot in sorted(folder.glob(meta_path.stem + "-*.png")):
            img = np.asarray(Image.open(shot).convert("RGB"))
            scale = img.shape[1] / meta["w"]
            ratios = []
            for t in meta["texts"]:
                px = crop(img, t, scale)
                if len(px) < 20:
                    continue
                bg = background(px, ink)
                ratios.append((contrast(ink, bg), t["text"], [int(v) for v in bg]))
            sel = ""
            if meta.get("selected") and meta.get("unselected"):
                a = np.median(crop(img, meta["selected"], scale, 0.02), axis=0)
                b = np.median(crop(img, meta["unselected"], scale, 0.02), axis=0)
                sel = f"{contrast(a, b):.2f}（{'#%02X%02X%02X' % tuple(int(v) for v in a)} 对 {'#%02X%02X%02X' % tuple(int(v) for v in b)}）"
            ratios.sort()
            low = [r for r in ratios if r[0] < 4.5]
            paper, bgname = meta_path.stem, shot.stem[len(meta_path.stem) + 1:]
            if ratios:
                r0 = ratios[0]
                lines.append(f"| {paper} | {bgname} | {r0[0]:.2f}（「{r0[1]}」底 #{''.join('%02X' % v for v in r0[2])}） | {len(low)}/{len(ratios)} | {sel} |")
                worst[f"{paper} {bgname}"] = [(round(r[0], 2), r[1]) for r in ratios[:5]]
    lines.append("")
    lines.append(f"灰字的颜色：{', '.join(sorted({read_meta(p)['gray'] for p in folder.glob('*.json')}))}")
    report = "\n".join(lines)
    (folder / "对比度.md").write_text(report + "\n\n最低的几段：\n" + json.dumps(worst, ensure_ascii=False, indent=1), encoding="utf-8")
    print(report)


if __name__ == "__main__":
    main(pathlib.Path(sys.argv[1]))
