"""himind 语音识别服务（视频转文字第 03 张，照 实验/转文字测评 测过的转法）：只听本机，收一段声音、回带时间的文字。

后台（Agent/Transcribe/LocalSpeech.swift）要转文字时用资料库里装好的 Python 起它，闲了叫它退出；打包时放进 himind.app 的 Contents/Resources。
模型是 Qwen3-ASR 1.7B 的 8 位版，用 mlx-audio 跑在 Apple 芯片的显卡上。起停的参数和向量服务一样（Agent/LocalModels/ModelService.swift）：

  --model      模型文件夹（资料库/模型/Qwen3-ASR-1.7B-8bit）
  --port-file  挑好的端口写进这个文件，后台照它来连
  --idle       闲着超过这么多秒自己退出（后台本来就会叫它退，这是后台没了时的保险）
  --parent     后台的进程号：后台没了就退出

GET  /health      → {"ok": true, "load_seconds": 加载用了几秒, "pid": 进程号}
POST /transcribe  {"audio": 声音文件的路径（16000 Hz 单声道 float32 裸数据，后台转好的）, "language": "Chinese" 或 null,
                   "chunk_seconds": 30, "max_tokens": 400, "repetition_penalty": 1.1, "piece": 第几段（从 0 起）}
                  → {"segments": [{"start": 秒, "end": 秒, "text": "...", "language": "Chinese" 或 null}], "pieces": 一共几段}
  切段：每段最长 chunk_seconds 秒，在下刀处前后 5 秒里找最安静的地方切（mlx-audio 的 split_audio_into_chunks）。
  一回只转 piece 那一段（每回照同样的切法切，切出来的一样）：后台一段一段交，中途被停下（按意思搜要用内存，本地模型统一管理第 04 张）
  只重交停下的那一段；piece 超出一共几段时 segments 是空的。
  language 是 null 时模型自己判断，每段回它判断的语言（这段没人说话回 null）；写了就照它转，每段回的就是它。
  max_tokens、repetition_penalty 每段都用（防复读：有音乐、尖叫的段落不设上限会复读出几万字，实验/转文字测评 第一回）。
"""
import argparse
import json
import os
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import mlx.core as mx
import numpy as np
from mlx_audio.stt import load
from mlx_audio.stt.models.qwen3_asr.qwen3_asr import split_audio_into_chunks

ap = argparse.ArgumentParser()
ap.add_argument("--model", required=True)
ap.add_argument("--port-file", required=True)
ap.add_argument("--idle", type=int, default=660)
ap.add_argument("--parent", type=int, default=0)
args = ap.parse_args()

SAMPLE_RATE = 16000
started = time.perf_counter()
model = load(args.model)
load_seconds = round(time.perf_counter() - started, 2)
lock = threading.Lock()  # 显卡上的模型一次只转一段
last_used = time.monotonic()


def transcribe(body):
    audio = np.fromfile(body["audio"], dtype=np.float32)
    language = body.get("language")
    chunk_seconds = float(body.get("chunk_seconds", 30))
    index = int(body.get("piece", 0))
    total = len(audio) / SAMPLE_RATE
    chunks = split_audio_into_chunks(audio, sr=SAMPLE_RATE, chunk_duration=chunk_seconds)
    if index >= len(chunks):
        return [], len(chunks)
    samples, start = chunks[index]
    end = chunks[index + 1][1] if index + 1 < len(chunks) else total
    # 这一段已经切好了：交给模型时不再切（切段长度给得比它长）
    result = model.generate(samples, chunk_duration=chunk_seconds + 60, max_tokens=int(body.get("max_tokens", 400)),
                            repetition_penalty=body.get("repetition_penalty"), language=language)
    said = (result.segments or [{}])[0]
    text = (result.text or "").strip()
    mx.clear_cache()
    return [{"start": round(start, 3), "end": round(end, 3), "text": text,
             "language": said.get("language", language) if text else None}], len(chunks)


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
        global last_used
        if self.path != "/transcribe":
            return self.reply(404, {"error": "没有这个接口"})
        try:
            body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))) or b"{}")
            body["audio"]
        except (ValueError, KeyError) as error:
            return self.reply(400, {"error": f"正文不对：{error}"})
        with lock:
            try:
                segments, pieces = transcribe(body)
            except OSError as error:
                return self.reply(400, {"error": f"声音文件读不出来：{error}"})
            except Exception as error:  # 模型那边出的错：回原因，不让后台只看到连接断了
                return self.reply(500, {"error": f"{type(error).__name__}：{error}"})
            last_used = time.monotonic()
        self.reply(200, {"segments": segments, "pieces": pieces})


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
