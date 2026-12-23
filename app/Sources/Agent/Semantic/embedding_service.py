"""himind 向量服务（搜索第 04 张，照 实验/外壳验证/向量服务/服务.py 跑通过的写法）：只听本机，收文字、回向量。

后台（Agent/Semantic/EmbeddingService.swift）要算向量时用资料库里装好的 Python 起它，闲了叫它退出；打包时放进 himind.app 的 Contents/Resources。
一律一条一条算（规格：批量对长文字和原图更慢、更占内存）。

  --model      模型文件夹（资料库/模型/Qwen3-VL-Embedding-2B）
  --port-file  挑好的端口写进这个文件，后台照它来连
  --idle       闲着超过这么多秒自己退出（后台本来就会叫它退，这是后台没了时的保险）
  --parent     后台的进程号：后台没了就退出

GET  /health  → {"ok": true, "dim": 维数, "load_seconds": 加载用了几秒, "pid": 进程号}
POST /embed   {"texts": [...], "instruction": 可选的检索指令, "images": [图片文件的路径, ...], "limit": 可选} → {"vectors": [[...], ...]}
              先字后图；图片（下到本机的原图、视频每 2 秒截的一张，搜索第 07 张）照 实验/向量模型测试 的写法转成 RGB 交给模型，
              读不出来的那张回 null（坏图不挡着同一回的别的）
              写了 limit（共享给本机其他程序时，docs/adr/0018）：先数每段字连检索说明、格式一共多少个 token，有超过 limit 的整回不算、
              回 {"vectors": [], "too_long": {"index": 第几段, "tokens": 多少, "limit": limit}}（不截断）；都没超的多回 "tokens": [每段字自己几个 token]
"""
import argparse
import json
import os
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import torch
from PIL import Image
from sentence_transformers import SentenceTransformer

ap = argparse.ArgumentParser()
ap.add_argument("--model", required=True)
ap.add_argument("--port-file", required=True)
ap.add_argument("--idle", type=int, default=660)
ap.add_argument("--parent", type=int, default=0)
args = ap.parse_args()

started = time.perf_counter()
model = SentenceTransformer(args.model, device="mps", model_kwargs={"torch_dtype": torch.float16})
load_seconds = round(time.perf_counter() - started, 2)
dim = model.get_sentence_embedding_dimension()
lock = threading.Lock()  # 显卡上的模型一次只算一条
# 数 token 用的分词器：多模态的模型这里是一个 processor，里面那个才是分词器
tokenizer = getattr(getattr(model, "tokenizer", None), "tokenizer", None) or getattr(model, "tokenizer", None)
# 不写检索指令时模型自己带的那句（「Represent the user's input.」），一样算进长度
default_prompt = (getattr(model, "prompts", None) or {}).get(getattr(model, "default_prompt_name", None) or "", "")
TEMPLATE_TOKENS = 32  # 对话格式自己占的几个 token（系统、用户的标记这些），宽一点算


def count(text):
    return len(tokenizer(text, add_special_tokens=False)["input_ids"])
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
        try:
            body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))) or b"{}")
            texts = body.get("texts", [])
            images = body.get("images") or []
            kwargs = {"prompt": body["instruction"]} if body.get("instruction") else {}
            limit = body.get("limit")
        except (ValueError, KeyError) as error:
            return self.reply(400, {"error": f"正文不对：{error}"})
        tokens = None
        if limit:
            extra = count(body.get("instruction") or default_prompt) + TEMPLATE_TOKENS
            tokens = [count(text) for text in texts]
            for index, own in enumerate(tokens):
                if own + extra > limit:
                    return self.reply(200, {"vectors": [], "too_long": {"index": index, "tokens": own + extra, "limit": limit}})
        vectors = []
        with lock:
            for text in texts:
                vectors.append(model.encode([text], normalize_embeddings=True, **kwargs)[0].tolist())
            for path in images:
                try:
                    with Image.open(path) as picture:
                        rgb = picture.convert("RGB")
                except (OSError, ValueError):
                    vectors.append(None)
                    continue
                vectors.append(model.encode([{"image": rgb}], normalize_embeddings=True)[0].tolist())
            last_used = time.monotonic()
        self.reply(200, {"vectors": vectors} if tokens is None else {"vectors": vectors, "tokens": tokens})


def quit_when_idle_or_orphaned():
    while True:
        time.sleep(5)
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
