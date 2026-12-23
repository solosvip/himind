#!/usr/bin/env python3
"""停干净.sh 的小测试，和 CI 里「取消」真的停得到检查。

CI 取消一次检查时，检查机只给那一步最外面的 bash 发信号（先 SIGINT，7.5 秒后 SIGTERM，再 2.5 秒强行杀掉），不发给它起的进程；
bash 一没，里面的 zsh 归了系统、再也找不着，swift test 和浏览器接着跑（2026-12-23，#669 两次取消以后占了半小时）。
所以检查.yml 那一步写 exec：zsh 顶替 bash，信号直接到 跑检查.sh 手里。
"""
import os
import re
import signal
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

仓库 = Path(__file__).resolve().parents[1]
# 和 跑检查.sh 一个写法：几路放到后台再 wait，收到信号就停
外层 = '''
source {停干净}
cancelled=0
trap 'cancelled=1; stop_trees $(pgrep -P $$)' INT TERM
for one in "$@"; do zsh $one & done
path=({里}/慢 $path)
wait
(( cancelled )) && {{ print 被取消 >>{记录}; exit 130 }}
print 跑完了 >>{记录}
'''
# 一路：同时跑两样，哪样先没了就起下一条（zselect 等的时候不另起进程）
接着起 = '''
zmodload zsh/zselect
{睡} & a=$!
{睡} & b=$!
while kill -0 $a 2>/dev/null && kill -0 $b 2>/dev/null; do zselect -t 1; done
print 起了下一条 >>{记录}
{睡}
'''


def 等(条件, 秒=60):
    截止 = time.monotonic() + 秒
    while time.monotonic() < 截止:
        if 条件():
            return True
        time.sleep(0.05)
    return False


class 停干净的测试(unittest.TestCase):
    def setUp(self):
        self.夹 = tempfile.TemporaryDirectory()
        self.addCleanup(self.夹.cleanup)
        self.里 = Path(self.夹.name).resolve()
        self.记录 = self.里 / '记录'
        self.记录.write_text('')
        # 电脑忙的样子：停的时候数一回孩子要半秒，这半秒里没被按住的照样往下走
        慢 = self.里 / '慢/pgrep'
        慢.parent.mkdir()
        慢.write_text('#!/bin/sh\nsleep 0.5\nexec /usr/bin/pgrep "$@"\n')
        慢.chmod(0o755)
        # 假进程睡的秒数带上这一回独有的小数，好认
        self.尾 = str(os.getpid()) + str(time.monotonic_ns() % 100000)
        self.addCleanup(self.收拾)

    def 收拾(self):
        """没停干净的（正是要查的那种）自己收掉：先停脚本（命令里带着临时文件夹）再停它起的，不然停一个又起一个"""
        for 认 in (self.里.name, self.尾):
            subprocess.run(['pkill', '-9', '-f', 认])

    def 写(self, 名字, 内容):
        (self.里 / 名字).write_text(内容.format(停干净=仓库 / '工具/停干净.sh', 记录=self.记录, 里=self.里, 睡=f'/bin/sleep 9999.{self.尾}'))
        return str(self.里 / 名字)

    def 在跑的(self):
        return subprocess.run(['pgrep', '-f', f'sleep 9999.{self.尾}'], capture_output=True, text=True).stdout.split()

    def 取消(self, 几路, 起几个):
        """照检查机的样子：bash 跑这一步，等该起的都起来，只给 bash 那个进程发 SIGINT。回它的退出码、收到信号以后多久退的"""
        步 = self.里 / '步骤.sh'
        步.write_text(' '.join(['exec zsh', self.写('外层.zsh', 外层), *几路]) + '\n')
        检查 = subprocess.Popen(['bash', '-e', str(步)])
        self.addCleanup(lambda: 检查.poll() is None and 检查.kill())
        self.assertTrue(等(lambda: len(self.在跑的()) == 起几个), '检查自己的准备：几路都起来了')
        开始 = time.monotonic()
        检查.send_signal(signal.SIGINT)
        try:
            return 检查.wait(timeout=60), time.monotonic() - 开始
        except subprocess.TimeoutExpired:
            return None, time.monotonic() - 开始

    def test_停掉以后不接着起下一条(self):
        码, _ = self.取消([self.写(f'路{n}.zsh', 接着起) for n in range(3)], 6)
        self.assertEqual(码, 130)
        self.assertEqual(self.记录.read_text(), '被取消\n', '里面那层没被停住，接着起下一条')
        self.assertEqual(self.在跑的(), [])

    def test_要收拾的收拾完再走_不理会的强行停(self):
        收拾 = self.写('收拾.zsh', "trap 'print 收拾好了 >>{记录}; exit 1' TERM\n{睡} &\nwait\n")
        不理 = self.写('不理.zsh', "trap '' INT TERM\n{睡}\n{睡}\n")
        码, 用了 = self.取消([收拾, 不理], 2)
        self.assertEqual(码, 130)
        self.assertEqual(sorted(self.记录.read_text().split()), ['收拾好了', '被取消'])
        self.assertEqual(self.在跑的(), [], '不理会「停」的留在后台接着跑')
        self.assertGreater(用了, 4, '没给够收拾的工夫就强行停了')

    def test_没有要停的(self):
        跑 = subprocess.run(['zsh', '-c', f'source {仓库 / "工具/停干净.sh"}; stop_trees; print 好了'], capture_output=True, text=True, timeout=60)
        self.assertEqual((跑.returncode, 跑.stdout, 跑.stderr), (0, '好了\n', ''))

    def test_检查那一步的信号到得了跑检查(self):
        步骤 = (仓库 / '.github/workflows/检查.yml').read_text(encoding='utf-8')
        写着 = re.search(r'^\s+run: exec zsh 工具/跑检查\.sh 按改动$', 步骤, re.M)
        self.assertIsNotNone(写着, '检查.yml 那一步没写 exec：取消时信号只到外面那层 bash，检查接着在虚拟机里跑')


if __name__ == '__main__':
    unittest.main()
