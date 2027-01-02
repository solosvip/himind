"""himind 认图服务（图片文字第 01 张）：只听本机，收一块图、回图里的字。

后台（Agent/Pictures/LocalPictures.swift）要认图时用资料库里装好的 Python 起它，闲了叫它退出；打包时放进 himind.app 的 Contents/Resources。
模型是百度飞桨开源的 PP-OCRv6 小号（Apache 2.0）：一个找字在哪（det），一个认是什么字（rec），用 onnxruntime 跑在处理器上。
起停的参数和向量服务一样（Agent/LocalModels/ModelService.swift）：

  --model      模型文件夹（资料库/模型/PP-OCRv6_small，里面 det、rec 各有 inference.onnx 和 inference.yml）
  --port-file  挑好的端口写进这个文件，后台照它来连
  --idle       闲着超过这么多秒自己退出（后台本来就会叫它退，这是后台没了时的保险）
  --parent     后台的进程号：后台没了就退出

GET  /health  → {"ok": true, "load_seconds": 加载用了几秒, "pid": 进程号}
POST /read    {"pixels": 裸像素文件的路径（一点四个字节，红绿蓝加一个不用的，后台画好的）, "width": 宽, "height": 高}
              → {"text": "一段一行，照人读的先后"}
"""
import argparse
import json
import math
import os
import re
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import cv2
import numpy as np
import onnxruntime
import yaml

ap = argparse.ArgumentParser()
ap.add_argument("--model", required=True)
ap.add_argument("--port-file", required=True)
ap.add_argument("--idle", type=int, default=660)
ap.add_argument("--parent", type=int, default=0)

MEAN = np.array([0.485, 0.456, 0.406], dtype=np.float32)
STD = np.array([0.229, 0.224, 0.225], dtype=np.float32)
LINE = 48  # 认字的那个模型收多高的一行
# 下面两样管内存：不管着的话认 26 张图最高冲到 3.2 GB，管着 1.1 GB，认得一样准（2027-01-02 量的）
AREA = 2_000_000  # 找字时图最多多大（几点），大的先缩小
TOGETHER = 3200  # 认字时一起问的几行，宽加起来最多多少


class Reader:
    """找字、摆正、认字，再照人读的先后排好"""

    def __init__(self, folder):
        options = onnxruntime.SessionOptions()
        options.enable_cpu_mem_arena = options.enable_mem_pattern = False  # 用过的内存还回去，不留着
        options.intra_op_num_threads = max(2, (os.cpu_count() or 4) // 2)

        def load(part):
            at = os.path.join(folder, part)
            with open(os.path.join(at, "inference.yml"), encoding="utf-8") as file:
                config = yaml.safe_load(file)
            return onnxruntime.InferenceSession(os.path.join(at, "inference.onnx"), options, providers=["CPUExecutionProvider"]), config["PostProcess"]

        self.det, self.found = load("det")
        self.rec, said = load("rec")
        # 头一个是「这里没有字」，最后一个是空格
        self.letters = [""] + [str(one) for one in said["character_dict"]] + [" "]

    def read(self, image):
        boxes = self.find(image)
        said = self.recognize([straight(image, box) for box in boxes])
        lines = [Line(box, text) for box, (text, score) in zip(boxes, said) if sure(text, score)]
        return "\n".join(paragraphs(lines))

    def find(self, image):
        """字在哪：一行一个斜着也行的框（四个角）"""
        height, width = image.shape[:2]
        scale = min(max(1, 736 / min(width, height)), 4000 / max(width, height), math.sqrt(AREA / (width * height)))
        sized = [max(32, round(side * scale / 32) * 32) for side in (width, height)]
        seen = (cv2.resize(image, sized).astype(np.float32) / 255 - MEAN) / STD
        ink = self.det.run(None, {self.det.get_inputs()[0].name: seen.transpose(2, 0, 1)[None]})[0][0, 0]
        edges, _ = cv2.findContours((ink > self.found["thresh"]).astype(np.uint8), cv2.RETR_LIST, cv2.CHAIN_APPROX_SIMPLE)
        across, down = width / ink.shape[1], height / ink.shape[0]
        out = []
        for edge in edges[:self.found["max_candidates"]]:
            middle, (wide, tall), turn = cv2.minAreaRect(edge)
            if min(wide, tall) < 3 or self.weight(ink, edge) < self.found["box_thresh"]:
                continue
            grown = wide * tall * self.found["unclip_ratio"] / (wide + tall)
            out.append(corners(cv2.boxPoints((middle, (wide + grown, tall + grown), turn)) * [across, down]))
        return out

    @staticmethod
    def weight(ink, edge):
        """这一框里有多像字"""
        x, y, wide, tall = cv2.boundingRect(edge)
        mask = np.zeros((tall, wide), np.uint8)
        cv2.fillPoly(mask, [edge - [x, y]], 1)
        return cv2.mean(ink[y:y + tall, x:x + wide], mask)[0]

    def recognize(self, lines):
        """一行行认；长短差不多的一起问，快一些。回 [(字, 有多准)]"""
        out = [("", 0.0)] * len(lines)
        wides = [min(TOGETHER, max(1, math.ceil(LINE * one.shape[1] / one.shape[0]))) for one in lines]
        left = sorted(range(len(lines)), key=lambda at: wides[at])
        while left:
            size = 1
            while size < min(8, len(left)) and max(320, wides[left[size]]) * (size + 1) <= TOGETHER:
                size += 1
            group, left = left[:size], left[size:]
            batch = np.zeros((size, 3, LINE, max(320, wides[group[-1]])), np.float32)
            for row, at in enumerate(group):
                wide = wides[at]
                batch[row, :, :, :wide] = (cv2.resize(lines[at], (wide, LINE)).astype(np.float32) / 127.5 - 1).transpose(2, 0, 1)
            for at, steps in zip(group, self.rec.run(None, {self.rec.get_inputs()[0].name: batch})[0]):
                out[at] = self.spell(steps)
        return out

    def spell(self, steps):
        """一小格一小格的结果接成字：连着一样的算一个，空的跳过"""
        best = steps.argmax(1)
        kept = [at for at, one in enumerate(best) if one != 0 and (at == 0 or best[at - 1] != one)]
        if not kept:
            return "", 0.0
        return "".join(self.letters[best[at]] for at in kept), float(np.mean([steps[at, best[at]] for at in kept]))


def corners(points):
    """四个角照左上、右上、右下、左下排"""
    by_x = points[np.argsort(points[:, 0], kind="stable")]
    left, right = by_x[:2][np.argsort(by_x[:2, 1])], by_x[2:][np.argsort(by_x[2:, 1])]
    return np.array([left[0], right[0], right[1], left[1]], np.float32)


def straight(image, box):
    """把这一框剪下来摆正；竖着的转成横的"""
    wide = max(4, int(max(np.linalg.norm(box[0] - box[1]), np.linalg.norm(box[3] - box[2]))))
    tall = max(4, int(max(np.linalg.norm(box[0] - box[3]), np.linalg.norm(box[1] - box[2]))))
    flat = np.array([[0, 0], [wide, 0], [wide, tall], [0, tall]], np.float32)
    cut = cv2.warpPerspective(image, cv2.getPerspectiveTransform(box, flat), (wide, tall), flags=cv2.INTER_CUBIC, borderMode=cv2.BORDER_REPLICATE)
    return np.rot90(cut) if tall >= wide * 1.5 else cut


def sure(text, score):
    """图标、花纹常被当成一两个字：越短要越准才算"""
    size = len(text.strip())
    return size > 0 and score >= (0.95 if size <= 2 else 0.8)


class Line:
    def __init__(self, box, text):
        self.text = text.strip()
        self.left, self.top = box.min(0)
        self.right, self.bottom = box.max(0)
        # 一行有多高：斜着的照它自己的边量，不照外面那个正框
        self.tall = min(np.linalg.norm(box[0] - box[3]), np.linalg.norm(box[0] - box[1]))


def blocks(lines):
    """照人读的先后分块：先看能不能左右分栏，再看上下隔得最开的地方，一块块往下分"""
    if len(lines) < 2:
        return [lines]
    usual = float(np.median([one.tall for one in lines]))
    for start, end, least in (("left", "right", usual), ("top", "bottom", 0)):
        order = sorted(lines, key=lambda one: getattr(one, start))
        reach, widest = getattr(order[0], end), None
        for at in range(1, len(order)):
            gap = getattr(order[at], start) - reach
            if gap > least and (widest is None or gap > widest[0]):
                widest = (gap, at)
            reach = max(reach, getattr(order[at], end))
        if widest:
            first, rest = blocks(order[:widest[1]]), blocks(order[widest[1]:])
            # 上下分开的两块左右对得齐，是一栏里的：并回一块，好看哪几行是折下来的
            if start == "top" and len(first) == len(rest) == 1:
                return [first[0] + rest[0]]
            return first + rest
    return [sorted(lines, key=lambda one: (round((one.top + one.bottom) / 2 / max(usual / 2, 1)), one.left))]


HEAD = re.compile(r"[-–—•·●○■□▪◆★☆✓✔✗>→#*]|[(（\[【]?[0-9一二三四五六七八九十]{1,3}[.、)）\]】:：]|[①-⑳]")


def paragraphs(lines):
    """一段一行：写满了才折下来的那几行接回去"""
    out = []
    for block in blocks(lines):
        edge, last = max((one.right for one in block), default=0), None
        for one in block:
            if last is not None and wrapped(last, one, edge):
                broken = re.search(r"[A-Za-z]-$", out[-1]) and one.text[0].islower()
                spaced = out[-1][-1].isascii() and one.text[0].isascii() and not broken
                out[-1] += (" " if spaced else "") + one.text
            else:
                out.append(one.text)
            last = one
    return out


def wrapped(last, one, edge):
    """one 是不是 last 写不下折下来的：左边对齐、一样大、挨着，上一行写到了头、也够长（菜单、标签一行就几个字）、没收尾（代码里括号收尾的也算），这一行不是另起的一条"""
    tall = max(last.tall, one.tall)
    return (last.right - last.left > tall * 9 and abs(last.left - one.left) < tall and min(last.tall, one.tall) > tall * 0.8
            and -tall * 0.4 < one.top - last.bottom < tall and last.right > edge - tall * 1.6
            and last.text[-1] not in "。.！？!?；;：:{}[]" and not HEAD.match(one.text))


def serve(args):
    started = time.perf_counter()
    reader = Reader(args.model)
    load_seconds = round(time.perf_counter() - started, 2)
    lock = threading.Lock()
    used = [time.monotonic()]

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *_):
            pass

        def reply(self, status, obj):
            body = json.dumps(obj, ensure_ascii=False).encode()
            self.send_response(status)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def do_GET(self):
            if self.path == "/health":
                return self.reply(200, {"ok": True, "load_seconds": load_seconds, "pid": os.getpid()})
            self.reply(404, {"error": "没有这个接口"})

        def do_POST(self):
            if self.path != "/read":
                return self.reply(404, {"error": "没有这个接口"})
            try:
                body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))) or b"{}")
                pixels = np.fromfile(body["pixels"], np.uint8).reshape(body["height"], body["width"], 4)
            except (ValueError, KeyError, TypeError, OSError) as error:
                return self.reply(400, {"error": f"正文不对：{error}"})
            with lock:
                try:
                    text = reader.read(cv2.cvtColor(pixels, cv2.COLOR_RGBA2BGR))
                except Exception as error:  # 模型那边出的错：回原因，不让后台只看到连接断了
                    return self.reply(500, {"error": f"{type(error).__name__}：{error}"})
                used[0] = time.monotonic()
            self.reply(200, {"text": text})

    def quit_when_idle_or_orphaned():
        while True:
            time.sleep(5)
            orphaned = args.parent and os.getppid() != args.parent
            with lock:
                if orphaned or time.monotonic() - used[0] > args.idle:
                    os._exit(0)

    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    with open(args.port_file + ".tmp", "w") as file:
        file.write(str(server.server_address[1]))
    os.replace(args.port_file + ".tmp", args.port_file)
    threading.Thread(target=quit_when_idle_or_orphaned, daemon=True).start()
    server.serve_forever()


if __name__ == "__main__":
    serve(ap.parse_args())
