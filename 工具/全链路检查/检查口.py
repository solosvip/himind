"""全链路检查的检查口（第 1 段第 05 张工单）：检查版 himind 的外框连过来领式子、交结果（app/Sources/Shell/CheckControl.swift），
检查脚本把式子交到这里、等外框在窗口的网页里算完拿回结果。只听本机，检查跑完就关。

    python3 检查口.py <端口>
    外框：GET /next 领一个（等 10 秒没有就回 204）；POST /result 交回 {"id", "json"} 或 {"id", "error"}
    检查：POST /eval，内容是一个 JS 式子；回 200 和结果的 JSON 文本（undefined 写成 undefined），算出错回 500，
          外框 30 秒没交回来回 504
          POST /until?times=200：同一个式子隔 0.1 秒算一回，算出 true 就回 true，最多算这么多回、三分钟，回最后一回的结果。
          隔在这里等、不在检查脚本里等：脚本每问一回要开三四个小程序，几串一起等时，苹果机器的处理器就耗在开程序上
"""

import json
import queue
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

jobs = queue.Queue()
waiting = {}
lock = threading.Lock()
counter = [0]


def ask(expression):
    """交给外框在网页里算一回。回：(状态码, 结果的文本)"""
    with lock:
        counter[0] += 1
        job_id = counter[0]
        slot = waiting[job_id] = {'done': threading.Event()}
    jobs.put({'id': job_id, 'expression': expression})
    finished = slot['done'].wait(timeout=30)
    with lock:
        waiting.pop(job_id, None)
    if not finished:
        return 504, '外框 30 秒没交回结果（窗口没开起来，或者网页卡住了）'
    answer = slot['answer']
    if 'error' in answer:
        return 500, str(answer['error'])
    result = answer.get('json')
    return 200, 'undefined' if result is None else result


def ask_until(expression, times):
    began = time.monotonic()
    for turn in range(times):
        if turn:
            time.sleep(0.1)
        said = ask(expression)
        if said == (200, 'true') or time.monotonic() - began > 180:
            break
    return said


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
            return self.reply(*ask(body))
        where = urlparse(self.path)
        if where.path == '/until':
            return self.reply(*ask_until(body, int(parse_qs(where.query)['times'][0])))
        self.reply(404)


if __name__ == '__main__':
    server = ThreadingHTTPServer(('127.0.0.1', int(sys.argv[1])), Handler)
    server.daemon_threads = True
    server.serve_forever()
