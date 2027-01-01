# 全链路检查用的假 AI 服务（第 1 段第 22 张工单）：照 OpenAI 通用格式回话，不调真接口。
# 用法：python3 假AI服务.py <端口> <记录文件>
#   POST /v1/chat/completions：带着「Bearer sk-e2e-good」、模型名是 fake-model 才回话，别的照真接口那样回 401、404。
#   每问一回往记录文件里追加一行：带的 Authorization 和模型名（检查看密钥是不是从钥匙串里拿出来带上的）。
#   翻译（第 23 张工单）：用户说的是一段 [{"id", "text"}] 的 JSON，就照同样格式回，每段前面加「译文：」（标题的 # 留在最前面，和真模型照要求保留记号一样）；
#   知识库的四种长问话（知识库第 08 张）照说明书的格式答，怎么答在 假知识库模型.py，自己读收藏的那几问在 假读收藏模型.py，
#   「存到知识库」交给助手以后那几问在 假整理模型.py；写 GitHub 项目介绍的在 假项目介绍.py；
#   判断分类的那几道是非题、整理提示词的（提示词第 05 张）在 假提示词模型.py；别的回「好」。
#   POST /v1/audio/transcriptions（视频转文字第 01 张，转文字.sh）：带着「Bearer sk-e2e-speech」、模型名是 fake-whisper 才回话，
#   照 OpenAI 的 verbose_json 回一段「全链路检查转出的话」（0～1.5 秒）；记录文件里一样记一行带的 Authorization 和模型名。
#   POST /v1/images/generations（重做封面，GitHub这条线第 09 张）：带着「Bearer sk-e2e-draw」才画，回一张纯蓝的 1536×768；
#   记录文件里多记发来的 prompt。
import base64
import json
import re
import struct
import sys
import zlib
from http.server import BaseHTTPRequestHandler, HTTPServer

import 假提示词模型
import 假整理模型
import 假知识库模型
import 假读收藏模型
import 假项目介绍

KEY = "sk-e2e-good"
MODEL = "fake-model"
SPEECH_KEY = "sk-e2e-speech"
SPEECH_MODEL = "fake-whisper"
SAID = "全链路检查转出的话"
DRAW_KEY = "sk-e2e-draw"
port, log = int(sys.argv[1]), sys.argv[2]


def blue(width, height):
    """一张纯蓝的 PNG"""
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    head = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    rows = (b"\0" + b"\x20\x40\xe0" * width) * height
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", head) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b"")


class Handler(BaseHTTPRequestHandler):
    def reply(self, status, body):
        data = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def note(self, auth, model, **more):
        with open(log, "a", encoding="utf-8") as out:
            out.write(json.dumps({"authorization": auth, "model": model, **more}) + "\n")

    def speech(self, raw, auth):
        # 表单里 name="model" 那一格的值（multipart/form-data，各格之间是 \r\n）
        form = raw.decode("utf-8", "replace").split("\r\n")
        model = next((form[n + 2] for n, line in enumerate(form) if 'name="model"' in line and n + 2 < len(form)), None)
        self.note(auth, model)
        if auth != f"Bearer {SPEECH_KEY}":
            return self.reply(401, {"error": {"message": "Incorrect API key provided"}})
        if model != SPEECH_MODEL:
            return self.reply(404, {"error": {"message": f"The model `{model}` does not exist"}})
        self.reply(200, {"task": "transcribe", "duration": 2.0, "text": SAID, "segments": [{"id": 0, "start": 0.0, "end": 1.5, "text": SAID}]})

    def do_POST(self):
        raw = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        auth = self.headers.get("Authorization", "")
        if self.path == "/v1/audio/transcriptions":
            return self.speech(raw, auth)
        body = json.loads(raw or b"{}")
        if self.path == "/v1/images/generations":
            self.note(auth, body.get("model"), prompt=body.get("prompt"))
            if auth != f"Bearer {DRAW_KEY}":
                return self.reply(401, {"error": {"message": "Incorrect API key provided"}})
            return self.reply(200, {"data": [{"b64_json": base64.b64encode(blue(1536, 768)).decode()}]})
        self.note(auth, body.get("model"))
        if self.path != "/v1/chat/completions":
            return self.reply(404, {"error": "Not Found"})
        if auth != f"Bearer {KEY}":
            return self.reply(401, {"error": {"message": "Incorrect API key provided"}})
        if body.get("model") != MODEL:
            return self.reply(404, {"error": {"message": f"The model `{body.get('model')}` does not exist"}})
        said = (body.get("messages") or [{}])[-1].get("content", "")
        try:
            pieces = json.loads(said)
            content = json.dumps([{"id": one["id"], "text": re.sub(r"^(#{1,6} )?", lambda m: (m.group(1) or "") + "译文：", one["text"], count=1)}
                                  for one in pieces], ensure_ascii=False)
        except (ValueError, TypeError, KeyError):
            asked = (假整理模型, 假读收藏模型, 假知识库模型, 假项目介绍, 假提示词模型)
            content = next((told for one in asked if (told := one.answer(said))), "好")
        self.reply(200, {"choices": [{"index": 0, "message": {"role": "assistant", "content": content}}]})

    def log_message(self, *args):
        pass


HTTPServer(("127.0.0.1", port), Handler).serve_forever()
