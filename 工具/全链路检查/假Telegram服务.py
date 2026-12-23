# 全链路检查用的假 Telegram（第 1 段第 26 张工单）：照 Telegram 机器人接口的样子回话，不连真的 Telegram。
# 用法：python3 假Telegram服务.py <端口> <记录文件>
#   POST /bot<口令>/getMe、deleteWebhook、getUpdates、sendMessage：口令是 TOKEN 才回话，别的照真接口那样回 401。
#   getUpdates 有新消息马上回，没有就等一小会儿回空的（照长轮询的样子，不让后台空转）。
#   机器人每回一句，往记录文件里追加一行 {"chat": …, "text": …}，检查拿来对。
#   POST /send {"from": 账号, "username": …, "text": …}：当有人在私聊里给机器人发了一句话（检查用，真 Telegram 没有这一条）。
import json
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

TOKEN = "123456789:AAEe2ee2ee2ee2ee2ee2ee2ee2ee2ee2ee2"
BOT = "himind_e2e_bot"
port, log = int(sys.argv[1]), sys.argv[2]
lock = threading.Lock()
queue = []
next_id = [1]


class Handler(BaseHTTPRequestHandler):
    def reply(self, status, body):
        data = json.dumps(body, ensure_ascii=False).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def ok(self, result):
        self.reply(200, {"ok": True, "result": result})

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))) or b"{}")
        if self.path == "/send":
            with lock:
                user = body["from"]
                sender = {"id": user, "is_bot": False, "first_name": "检查"}
                if body.get("username"):
                    sender["username"] = body["username"]
                queue.append({"update_id": next_id[0], "message": {"message_id": next_id[0], "date": int(time.time()), "text": body["text"],
                                                                   "from": sender, "chat": {"id": user, "type": "private"}}})
                next_id[0] += 1
            return self.ok(True)
        parts = self.path.strip("/").split("/")
        if len(parts) != 2 or parts[0] != "bot" + TOKEN:
            return self.reply(401, {"ok": False, "error_code": 401, "description": "Unauthorized"})
        method = parts[1]
        if method == "getMe":
            return self.ok({"id": 123456789, "is_bot": True, "first_name": "himind 检查", "username": BOT})
        if method == "deleteWebhook":
            if body.get("drop_pending_updates"):
                with lock:
                    queue.clear()
            return self.ok(True)
        if method == "getUpdates":
            offset = body.get("offset", 0)
            for _ in range(40):
                with lock:
                    queue[:] = [one for one in queue if one["update_id"] >= offset]
                    found = list(queue)
                if found:
                    return self.ok(found)
                time.sleep(0.05)
            return self.ok([])
        if method == "sendMessage":
            with open(log, "a", encoding="utf-8") as out:
                out.write(json.dumps({"chat": body.get("chat_id"), "text": body.get("text")}, ensure_ascii=False) + "\n")
            return self.ok({"message_id": 1})
        self.reply(404, {"ok": False, "error_code": 404, "description": "Not Found"})

    def log_message(self, *args):
        pass


ThreadingHTTPServer(("127.0.0.1", port), Handler).serve_forever()
