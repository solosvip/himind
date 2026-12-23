"""假语音识别服务（检查用，视频转文字第 03 张起）：参数和接口跟 app/Sources/Agent/Transcribe/speech_service.py 一样，只用 Python 自带的库，不加载模型。

回的话照模型文件夹里的「说的话.json」（[{"start": 秒, "end": 秒, "text": "…", "language": "Chinese" 或 null}]，每回转都重读，检查随时能换）；
没有这个文件就回一段：从 0 到声音的末尾，「你好」，Chinese。
  一样写一段：piece 是第几样就回那一样（一共几段就是写了几样），piece 超出了回空的
  不告诉语言（language 是 null）：照写的回它的语言；告诉了：回告诉的那个（字照写的，不真改）
每回转往模型文件夹的 calls.txt 记一行 JSON：交来的正文，加上声音有几秒（照文件大小算：16000 Hz 单声道 float32）、文件在不在。
起来时把端口写进 --port-file；后台没了（--parent）、闲过 --idle 秒自己退出；每起一回往 starts.txt 记一行进程号。
模型文件夹里有「转不成.txt」时每回转都回 500（检查看语音识别服务出错时后台怎么办）；有「慢.txt」时每回转记完先等它写的秒数再回（检查转到一半关掉）；
有「卡住-N.txt」时转第 N 段（piece，从 0 数）记完先等到这个文件被删掉再回（检查要那一段正好在转的时候做别的事，不靠掐秒数）。
"""
import argparse
import json
import os
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ap = argparse.ArgumentParser()
ap.add_argument("--model", required=True)
ap.add_argument("--port-file", required=True)
ap.add_argument("--idle", type=int, default=660)
ap.add_argument("--parent", type=int, default=0)
args = ap.parse_args()

with open(os.path.join(args.model, "starts.txt"), "a") as f:
    f.write(f"{os.getpid()}\n")
last_used = time.monotonic()
lock = threading.Lock()


def said(seconds):
    try:
        with open(os.path.join(args.model, "说的话.json"), encoding="utf-8") as f:
            return json.load(f)
    except OSError:
        return [{"start": 0, "end": round(seconds, 3), "text": "你好", "language": "Chinese"}]


def transcribe(body):
    path = body["audio"]
    seconds = os.path.getsize(path) / 4 / 16000 if os.path.exists(path) else 0
    with open(os.path.join(args.model, "calls.txt"), "a", encoding="utf-8") as f:
        f.write(json.dumps({**body, "seconds": round(seconds, 2), "exists": os.path.exists(path)}, ensure_ascii=False) + "\n")
    try:
        with open(os.path.join(args.model, "慢.txt")) as f:
            time.sleep(float(f.read().strip() or 0))
    except OSError:
        pass
    while os.path.exists(os.path.join(args.model, f"卡住-{int(body.get('piece', 0))}.txt")):
        time.sleep(0.05)
    language = body.get("language")
    pieces = said(seconds)
    index = int(body.get("piece", 0))
    if index >= len(pieces):
        return [], len(pieces)
    one = pieces[index]
    return [{**one, "language": language} if language else one], len(pieces)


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
            return self.reply(200, {"ok": True, "load_seconds": 0, "pid": os.getpid()})
        self.reply(404, {"error": "没有这个接口"})

    def do_POST(self):
        global last_used
        if self.path != "/transcribe":
            return self.reply(404, {"error": "没有这个接口"})
        try:
            body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))) or b"{}")
            body["audio"]
        except (ValueError, KeyError) as error:
            return self.reply(400, {"error": f"正文不对：{error}"})
        if os.path.exists(os.path.join(args.model, "转不成.txt")):
            return self.reply(500, {"error": "假装转不成"})
        with lock:
            segments, pieces = transcribe(body)
            last_used = time.monotonic()
        self.reply(200, {"segments": segments, "pieces": pieces})


def quit_when_idle_or_orphaned():
    while True:
        time.sleep(1)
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
