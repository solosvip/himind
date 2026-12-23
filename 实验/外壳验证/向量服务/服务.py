"""HiMind 向量服务（验证用）：只听本机，收文字、回向量。

后台开启语义搜索后起它，用资料库里下载好的 Python 跑；闲着超过 --idle 秒自己退出，省下 5GB 左右的内存，下次要用时后台再起。
一律一条一条算（规格：批量对长文字和原图更慢、更占内存）。

GET  /health  → {"ok": true, "dim": 维数, "load_seconds": 加载用了几秒}
POST /embed   {"texts": [...], "instruction": 可选的检索指令} → {"vectors": [[...], ...]}
"""
import argparse
import json
import os
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import torch
from sentence_transformers import SentenceTransformer

ap = argparse.ArgumentParser()
ap.add_argument("--model", required=True)
ap.add_argument("--port", type=int, default=17862)
ap.add_argument("--idle", type=int, default=300)
args = ap.parse_args()

started = time.perf_counter()
model = SentenceTransformer(args.model, device="mps", model_kwargs={"torch_dtype": torch.float16})
load_seconds = round(time.perf_counter() - started, 2)
dim = model.get_sentence_embedding_dimension()
lock = threading.Lock()   # 显卡上的模型一次只算一条
last_used = time.monotonic()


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
            return self.reply(200, {"ok": True, "dim": dim, "load_seconds": load_seconds, "pid": os.getpid()})
        self.reply(404, {"error": "没有这个接口"})

    def do_POST(self):
        global last_used
        if self.path != "/embed":
            return self.reply(404, {"error": "没有这个接口"})
        body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))) or b"{}")
        vectors = []
        with lock:
            for text in body.get("texts", []):
                kwargs = {"prompt": body["instruction"]} if body.get("instruction") else {}
                vectors.append(model.encode([text], normalize_embeddings=True, **kwargs)[0].tolist())
            last_used = time.monotonic()
        self.reply(200, {"vectors": vectors})


def quit_when_idle():
    while True:
        time.sleep(5)
        with lock:
            if time.monotonic() - last_used > args.idle:
                os._exit(0)


threading.Thread(target=quit_when_idle, daemon=True).start()
ThreadingHTTPServer(("127.0.0.1", args.port), Handler).serve_forever()
