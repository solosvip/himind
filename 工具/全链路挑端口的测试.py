"""全链路检查挑端口（工具/全链路检查/挑端口.sh）和认后台（小工具.sh 的 start_agent）：
几串同时挑，挑出来的两两不同；有人占着的跳过；端口上回话的不是刚开的那个后台，就当没开起来。
防：2026-12-23「备份到服务器」把设置发给了占着同一个端口的图片服务，回 501。"""
import re
import socket
import subprocess
import tempfile
import threading
import unittest
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

全链路 = Path(__file__).resolve().parent / '全链路检查'
几串 = ['窗口', '原版', '收藏']
# 每一串先挑四个，再前后台一起挑四个
挑八个 = '''
set -euo pipefail
work=$1 e2e_chain=$2 chain_order=(窗口 原版 收藏)
source $3
for _ in {1..4}; do free_port; done
free_port & free_port & free_port & free_port
wait
'''


def 起一串(临时, 哪串):
    目录 = Path(临时) / 哪串
    目录.mkdir(exist_ok=True)
    return subprocess.Popen(['zsh', '-c', 挑八个, 'zsh', str(目录), 哪串, str(全链路 / '挑端口.sh')],
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)


def 收(进程):
    输出, 报错 = 进程.communicate(timeout=30)
    assert 进程.returncode == 0, 报错
    return [int(行) for 行 in 输出.split()]


class 挑端口测试(unittest.TestCase):
    def test_几串同时挑_挑出来的两两不同(self):
        with tempfile.TemporaryDirectory() as 临时:
            挑的 = [号 for 进程 in [起一串(临时, 哪串) for 哪串 in 几串] for 号 in 收(进程)]
        self.assertEqual(len(挑的), 24)
        self.assertEqual(len(set(挑的)), 24, 挑的)
        # 正式 himind 的 17861、17862，系统给往外连的程序随手发的（Linux 32768 起），都不碰
        self.assertTrue(all(20000 <= 号 < 32768 for 号 in 挑的), 挑的)

    def test_有人占着的跳过(self):
        with tempfile.TemporaryDirectory() as 临时:
            头一个 = 收(起一串(临时, '窗口'))[0]
        with tempfile.TemporaryDirectory() as 临时, socket.socket() as 占着:
            占着.bind(('127.0.0.1', 头一个))
            占着.listen()
            self.assertNotIn(头一个, 收(起一串(临时, '窗口')))


class 认后台测试(unittest.TestCase):
    def 开(self, 回什么, 晚几回=0):
        """端口上有个服务一律回「回什么」（{pid} 换成刚开的那个进程的号），头「晚几回」回说还没好，开一回后台。回：(退出码, 输出)"""
        问过 = []

        class 服务(BaseHTTPRequestHandler):
            def do_GET(self):
                号 = 临时 / '进程号'
                身体 = 回什么.replace('{pid}', 号.read_text().strip() if 号.exists() else '0').encode()
                问过.append(1)
                身体 = 身体 if len(问过) > 晚几回 else b'{}'
                self.send_response(200)
                self.end_headers()
                self.wfile.write(身体)

            def log_message(self, *_):
                pass

        目录 = tempfile.TemporaryDirectory()  # Mac 自带的 python3 是 3.9，没有 enterContext
        self.addCleanup(目录.cleanup)
        临时 = Path(目录.name)
        对面 = HTTPServer(('127.0.0.1', 0), 服务)
        self.addCleanup(对面.server_close)
        self.addCleanup(对面.shutdown)
        threading.Thread(target=对面.serve_forever, daemon=True).start()
        程序 = 临时 / '应用' / 'Contents' / 'MacOS'
        程序.mkdir(parents=True)
        (程序 / 'Agent').write_text(f'#!/bin/sh\necho $$ >"{临时}/进程号"\nexec /bin/sleep 20\n')
        (程序 / 'Agent').chmod(0o755)
        小工具 = (全链路 / '小工具.sh').read_text(encoding='utf-8')
        几段 = [re.search(写法, 小工具, re.M | re.S).group(0) for 写法 in
              (r'^agent_stuck\(\) .*?$', r'^agent_answers\(\) .*?$', r'^agent_stranger=.*?$', r'^start_agent\(\) \{\n.*?^\}')]
        脚本 = '\n'.join(['zmodload zsh/datetime', f'work={临时} app={临时}/应用 library={临时} agent_port={对面.server_port} tg_port=1',
                        'stall_flags=()', 'sleep() { command sleep 0.02; }', *几段,
                        'start_agent; code=$?', 'print -r -- "认出别人：$agent_stranger"', 'kill $agent_pid', 'exit $code'])
        结果 = subprocess.run(['zsh', '-c', 脚本], capture_output=True, text=True, timeout=30)
        return 结果.returncode, 结果.stdout + 结果.stderr

    def test_回话的是刚开的那个后台_算开起来了(self):
        码, 输出 = self.开('{"build":"1","pid":{pid},"today":0}')
        self.assertEqual(码, 0, 输出)

    def test_回话的是别人_当没开起来_说出是谁(self):
        for 别人 in ('<html>图片服务</html>', '{"build":"1","pid":1,"today":0}', '{"build":"1","pid":{pid}9,"today":0}'):
            码, 输出 = self.开(别人)
            self.assertNotEqual(码, 0, 输出)
            self.assertIn('认出别人：HTTP/1.0 200', 输出)

    def test_自己起得慢_照样没过_不说成别人占着(self):
        码, 输出 = self.开('{"build":"1","pid":{pid},"today":0}', 晚几回=50)
        self.assertNotEqual(码, 0, 输出)
        self.assertRegex(输出, r'(?m)^认出别人：$')


if __name__ == '__main__':
    unittest.main()
