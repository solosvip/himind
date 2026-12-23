"""原生截图和新原型截图左右拼成一张给人看：左原生、右新原型，顶上写这是哪个画面。
用法：python 并排.py <原生.png> <原型.png> <输出.png> <标题>
原生截图带着屏幕的色彩描述（这台是 P3 屏），先换成标准的 sRGB，和浏览器截的放在一起颜色才对得上；
原生窗口四个圆角外面是透明的，垫一块中灰，看得出窗口边在哪。"""
import io
import sys

from PIL import Image, ImageCms, ImageDraw, ImageFont

native_path, proto_path, out_path, title = sys.argv[1:5]
SRGB = ImageCms.createProfile("sRGB")
BACK = (128, 128, 128)


def load(path):
    im = Image.open(path)
    icc = im.info.get("icc_profile")
    rgba = im.convert("RGBA")
    flat = Image.new("RGBA", rgba.size, BACK + (255,))
    flat.alpha_composite(rgba)
    rgb = flat.convert("RGB")
    if icc:
        rgb = ImageCms.profileToProfile(rgb, ImageCms.ImageCmsProfile(io.BytesIO(icc)), SRGB, outputMode="RGB")
    return rgb


a, b = load(native_path), load(proto_path)
pad, head = 24, 72
w = a.width + b.width + pad * 3
h = max(a.height, b.height) + head + pad
sheet = Image.new("RGB", (w, h), BACK)
sheet.paste(a, (pad, head))
sheet.paste(b, (pad * 2 + a.width, head))
draw = ImageDraw.Draw(sheet)
font = ImageFont.truetype("/System/Library/Fonts/Hiragino Sans GB.ttc", 36)
draw.text((pad, 18), f"左：原生（系统玻璃）　右：新原型（浏览器）　{title}", fill=(255, 255, 255), font=font)
sheet.save(out_path)
