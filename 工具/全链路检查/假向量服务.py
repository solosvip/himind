"""假向量服务（检查用，搜索第 04 张起）：参数和接口跟 app/Sources/Agent/Semantic/embedding_service.py 一样，只用 Python 自带的库，不加载模型。

回固定长度的小向量：照文字算（同一句话回一样的数，不同的话数不同，可是谁和谁都挺像，0.9 以上：不看「像不像」的检查搜什么都搜得到），
长度照模型文件夹里 dims.txt 写的（没有就 4）。
模型文件夹里有「概念.json」（词 → 第几维，搜索第 05 张）时不照哈希算：文字里有哪几个词，那几维是 1（不分大小写），一个都没有的放在最后一维；
带不带检索指令一样。「意思相近的排前面」的检查用它定谁和谁像（「记忆」「memory」放同一维，就是中文搜得到英文）。每回算都重读，检查随时能换。
也收图片（搜索第 07 张，"images": 文件路径）：概念.json 里写了「红」「绿」「蓝」「灰」的，照图上最多的颜色落在那一维
（用 macOS 自带的 sips 转成 BMP 读平均色；描述里写「红色的」就搜得到红的那张），没写的照文件内容算哈希；读不出来的那张回 null。
每回算向量往模型文件夹的 calls.txt 记一行 JSON（算了哪几句、带没带检索指令、哪几张图），检查看后台交过来的是什么。
起来时照样把端口写进 --port-file；后台没了（--parent）、闲过 --idle 秒自己退出。
每起一回往模型文件夹的 starts.txt 记一行进程号（检查看起了几个）；模型文件夹里有「起慢点.txt」时照它写的秒数等一会儿再写端口（当成在加载模型）。
模型文件夹里有「算不成.txt」时每回算都回 500（检查看向量服务出错时后台怎么办）。
写了 limit（共享给本机其他程序）：一个字算一个 token，每段字连检索指令超过 limit 的整回不算、回 too_long，跟真的一样；都没超的多回每段几个 token。
模型文件夹里有「算慢点.txt」时每回算记完先等它写的秒数再回（检查看建索引算到一半时，另一个本地模型因为内存不够排着）。
模型文件夹里有「先别回.txt」时每回算记完一直等到它被删掉再回（检查看排队：头一回卡着，后面几回好一个个排上）。
"""
import argparse
import hashlib
import json
import math
import os
import subprocess
import tempfile
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ap = argparse.ArgumentParser()
ap.add_argument("--model", required=True)
ap.add_argument("--port-file", required=True)
ap.add_argument("--idle", type=int, default=660)
ap.add_argument("--parent", type=int, default=0)
args = ap.parse_args()

try:
    with open(os.path.join(args.model, "dims.txt")) as f:
        dim = int(f.read().strip())
except OSError:
    dim = 4
with open(os.path.join(args.model, "starts.txt"), "a") as f:
    f.write(f"{os.getpid()}\n")
try:
    with open(os.path.join(args.model, "起慢点.txt")) as f:
        time.sleep(float(f.read().strip()))
except OSError:
    pass
last_used = time.monotonic()
lock = threading.Lock()


def concepts():
    try:
        with open(os.path.join(args.model, "概念.json"), encoding="utf-8") as f:
            return json.load(f)
    except OSError:
        return None


def vector(text, instruction, table=None):
    if table is not None:
        raw = [0.0] * dim
        lowered = text.lower()
        for word, index in table.items():
            if word.lower() in lowered:
                raw[index] = 1.0
        if not any(raw):
            raw[dim - 1] = 1.0
        norm = math.sqrt(sum(x * x for x in raw))
        return [x / norm for x in raw]
    digest = hashlib.sha256(((instruction or "") + "\n" + text).encode()).digest()
    raw = [1 + (digest[i % len(digest)] / 255 - 0.5) * 0.4 for i in range(dim)]
    norm = math.sqrt(sum(x * x for x in raw))
    return [x / norm for x in raw]


COLORS = ("红", "绿", "蓝")


def color_of(path):
    """图上最多的颜色（红、绿、蓝；三样差不多是灰），读不出来是 None"""
    with tempfile.TemporaryDirectory() as tmp:
        out = os.path.join(tmp, "a.bmp")
        if subprocess.run(["sips", "-s", "format", "bmp", path, "--out", out], capture_output=True).returncode != 0:
            return None
        with open(out, "rb") as f:
            bmp = f.read()
    start = int.from_bytes(bmp[10:14], "little")
    width = int.from_bytes(bmp[18:22], "little", signed=True)
    height = abs(int.from_bytes(bmp[22:26], "little", signed=True))
    step = int.from_bytes(bmp[28:30], "little") // 8
    row = (width * step + 3) & ~3
    sums, count = [0, 0, 0], 0
    for y in range(0, height, max(1, height // 16)):
        for x in range(0, width, max(1, width // 16)):
            i = start + y * row + x * step
            for channel, value in enumerate((bmp[i + 2], bmp[i + 1], bmp[i])):
                sums[channel] += value
            count += 1
    mean = [s / max(count, 1) for s in sums]
    if max(mean) - min(mean) < 60:
        return "灰"
    return COLORS[mean.index(max(mean))]


def picture(path, table):
    try:
        with open(path, "rb") as f:
            data = f.read()
    except OSError:
        return None
    if table is None or not any(word in table for word in COLORS + ("灰",)):
        return vector(hashlib.sha256(data).hexdigest(), None)
    color = color_of(path)
    if color is None:
        return None
    raw = [0.0] * dim
    raw[table.get(color, dim - 1)] = 1.0
    return raw


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def reply(self, status, obj):
        body = json.dumps(obj).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path == "/health":
            return self.reply(200, {"ok": True, "dim": dim, "load_seconds": 0, "pid": os.getpid()})
        self.reply(404, {"error": "没有这个接口"})

    def do_POST(self):
        global last_used
        if self.path != "/embed":
            return self.reply(404, {"error": "没有这个接口"})
        body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))) or b"{}")
        texts, instruction, images = body.get("texts", []), body.get("instruction"), body.get("images") or []
        limit = body.get("limit")
        call = {"texts": texts, "instruction": instruction}
        if images:
            call["images"] = images
        with lock:
            with open(os.path.join(args.model, "calls.txt"), "a") as f:
                f.write(json.dumps(call, ensure_ascii=False) + "\n")
            last_used = time.monotonic()
        slow = os.path.join(args.model, "算慢点.txt")
        if os.path.exists(slow):
            with open(slow) as f:
                time.sleep(float(f.read().strip() or 0))
        while os.path.exists(os.path.join(args.model, "先别回.txt")):
            time.sleep(0.05)
        if os.path.exists(os.path.join(args.model, "算不成.txt")):
            return self.reply(500, {"error": "假装算不成"})
        if limit:
            for index, text in enumerate(texts):
                if len(text) + len(instruction or "") > limit:
                    need = len(text) + len(instruction or "")
                    return self.reply(200, {"vectors": [], "too_long": {"index": index, "tokens": need, "limit": limit}})
        table = concepts()
        reply = {"vectors": [vector(t, instruction, table) for t in texts] + [picture(p, table) for p in images]}
        if limit:
            reply["tokens"] = [len(t) for t in texts]
        self.reply(200, reply)


def quit_when_idle_or_orphaned():
    while True:
        time.sleep(0.2)
        orphaned = args.parent and os.getppid() != args.parent
        with lock:
            if orphaned or time.monotonic() - last_used > args.idle:
                os._exit(0)


server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
with open(args.port_file + ".tmp", "w") as f:
    f.write(str(server.server_address[1]))
os.replace(args.port_file + ".tmp", args.port_file)
threading.Thread(target=quit_when_idle_or_orphaned, daemon=True).start()
server.serve_forever()
