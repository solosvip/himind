"""全链路的检查口（工具/全链路检查/检查口.py）：检查脚本等窗口变样时，由它隔一会儿算一回，成立了才回话。
防：没等到就说成立、成立了还接着等、一直不成立时说不出最后是什么样。"""
import json
import socket
import subprocess
import sys
import threading
import time
import unittest
import urllib.error
import urllib.request
from pathlib import Path

检查口 = Path(__file__).resolve().parent / '全链路检查' / '检查口.py'


class 等到成立测试(unittest.TestCase):
    def setUp(self):
        with socket.socket() as 一个:
            一个.bind(('127.0.0.1', 0))
            self.网址 = f'http://127.0.0.1:{一个.getsockname()[1]}'
        self.进程 = subprocess.Popen([sys.executable, str(检查口), self.网址.rsplit(':', 1)[1]])
        self.addCleanup(self.进程.wait)
        self.addCleanup(self.进程.kill)
        self.算过 = []

    def 问(self, 路, 内容=None):
        for _ in range(100):
            try:
                with urllib.request.urlopen(self.网址 + 路, data=内容 and 内容.encode(), timeout=10) as 回话:
                    return 回话.status, 回话.read().decode()
            except urllib.error.HTTPError as 错:
                with 错:
                    return 错.code, 错.read().decode()
            except urllib.error.URLError:
                time.sleep(0.05)  # 检查口刚开，还没听上
        self.fail('检查口没开起来')

    def 假外框(self, *几回的答案):
        """领一个式子、照次序交一个答案（写成字的是算出错），答完就走"""
        def 答():
            for 答案 in 几回的答案:
                件 = json.loads(self.问('/next')[1])
                self.算过.append(件['expression'])
                self.问('/result', json.dumps({'id': 件['id'], **({'error': 答案} if isinstance(答案, str) else {'json': json.dumps(答案)})}))
        线 = threading.Thread(target=答, daemon=True)
        线.start()
        self.addCleanup(线.join, 5)

    def test_头几回不成立_成立那一回马上回话_不再多算(self):
        self.假外框(False, '网页还没开好', True)
        self.assertEqual(self.问('/until?times=200', '列表有四条'), (200, 'true'))
        self.assertEqual(self.算过, ['列表有四条'] * 3)

    def test_一直不成立_算满几回_回最后一回的结果(self):
        self.假外框(False, False, False)
        self.assertEqual(self.问('/until?times=3', '列表有四条'), (200, 'false'))
        self.assertEqual(len(self.算过), 3)

    def test_最后一回算出错_把错说出来(self):
        self.假外框(False, '没有这个按钮')
        self.assertEqual(self.问('/until?times=2', '点它'), (500, '没有这个按钮'))

    def test_只算一回的照旧(self):
        self.假外框(3)
        self.assertEqual(self.问('/eval', '几条'), (200, '3'))


if __name__ == '__main__':
    unittest.main()
