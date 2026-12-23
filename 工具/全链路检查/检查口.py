"""全链路检查的检查口（第 1 段第 05 张工单）：检查版 himind 的外框连过来领式子、交结果（app/Sources/Shell/CheckControl.swift），
检查脚本把式子交到这里、等外框在窗口的网页里算完拿回结果。只听本机，检查跑完就关。

    python3 检查口.py <端口>
    外框：GET /next 领一个（等 10 秒没有就回 204）；POST /result 交回 {"id", "json"} 或 {"id", "error"}
    检查：POST /eval，内容是一个 JS 式子；回 200 和结果的 JSON 文本（undefined 写成 undefined），算出错回 500，
          外框 30 秒没交回来回 504
"""

import json
import queue
import sys
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

jobs = queue.Queue()
waiting = {}
lock = threading.Lock()
counter = [0]


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def reply(self, status, text=''):
        body = text.encode()
        self.send_response(status)
        self.send_header('Content-Type', 'text/plain; charset=utf-8')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path != '/next':
            return self.reply(404)
        try:
            job = jobs.get(timeout=10)
        except queue.Empty:
            return self.reply(204)
        self.reply(200, json.dumps(job, ensure_ascii=False))

    def do_POST(self):
        body = self.rfile.read(int(self.headers.get('Content-Length') or 0)).decode()
        if self.path == '/result':
            answer = json.loads(body)
            with lock:
                slot = waiting.get(answer.get('id'))
            if slot:
                slot['answer'] = answer
                slot['done'].set()
            return self.reply(200, '{}')
        if self.path == '/eval':
            with lock:
                counter[0] += 1
                job_id = counter[0]
                slot = waiting[job_id] = {'done': threading.Event()}
            jobs.put({'id': job_id, 'expression': body})
            finished = slot['done'].wait(timeout=30)
            with lock:
                waiting.pop(job_id, None)
            if not finished:
                return self.reply(504, '外框 30 秒没交回结果（窗口没开起来，或者网页卡住了）')
            answer = slot['answer']
            if 'error' in answer:
                return self.reply(500, str(answer['error']))
            result = answer.get('json')
            return self.reply(200, 'undefined' if result is None else result)
        self.reply(404)


if __name__ == '__main__':
    server = ThreadingHTTPServer(('127.0.0.1', int(sys.argv[1])), Handler)
    server.daemon_threads = True
    server.serve_forever()
