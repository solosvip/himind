"""假认图服务（检查用，图片文字第 01 张）：参数和接口跟 app/Sources/Agent/Pictures/picture_service.py 一样，只用 Python 自带的库，不加载模型。

回的字照模型文件夹里的「图上的字.txt」（每回都重读，检查随时能换；跟着模型一起下下来的放在 det/ 里）；没有这个文件就回下好以后试的那张图上写的几个数。
每回往模型文件夹的 calls.txt 记一行 JSON：交来的正文，加上那个文件有多大。
起来时把端口写进 --port-file；后台没了（--parent）、闲过 --idle 秒自己退出；每起一回往 starts.txt 记一行进程号。
模型文件夹里有「认不了.txt」时每回都回 500（检查看认图服务出错时后台怎么办）。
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


def said():
    for name in ("图上的字.txt", "det/图上的字.txt"):
        try:
            with open(os.path.join(args.model, name), encoding="utf-8") as f:
                return f.read()
        except OSError:
            continue
    return "7304 9186"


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
        if self.path != "/read":
            return self.reply(404, {"error": "没有这个接口"})
        try:
            body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))) or b"{}")
            size = os.path.getsize(body["pixels"])
        except (ValueError, KeyError, OSError) as error:
            return self.reply(400, {"error": f"正文不对：{error}"})
        if os.path.exists(os.path.join(args.model, "认不了.txt")):
            return self.reply(500, {"error": "假装认不了"})
        with lock:
            with open(os.path.join(args.model, "calls.txt"), "a", encoding="utf-8") as f:
                f.write(json.dumps({**body, "size": size}, ensure_ascii=False) + "\n")
            last_used = time.monotonic()
        self.reply(200, {"text": said()})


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
