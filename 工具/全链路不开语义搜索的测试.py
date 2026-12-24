"""全链路「不开语义搜索」那一段（工具/全链路检查/不开语义搜索.sh）数后台开着的别的程序：
已经退出、后台还没收走的不算；真开着的照样查得出。
防：2026-12-23「备份恢复」刚备份完，把退出了的 restic 当成开着，白重跑一回。"""
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

这一段 = Path(__file__).resolve().parent / '全链路检查' / '不开语义搜索.sh'


class 数后台开着的程序测试(unittest.TestCase):
    def 跑(self, 子进程, 要的状态):
        """假后台开一个子进程、不收它，等它到了要的状态再跑这一段。回：(退出码, 输出)"""
        # 子进程要拿在手里：不拿着，Python 丢掉它时顺手就收了（机器忙时它已经退出），「退出了、没收走」那一种就摆不出来
        假后台 = subprocess.Popen([sys.executable, '-c', f'import subprocess, time; held = subprocess.Popen({子进程!r}); time.sleep(30)'])
        self.addCleanup(假后台.wait)
        self.addCleanup(假后台.kill)
        for _ in range(100):
            子 = subprocess.run(['pgrep', '-P', str(假后台.pid)], capture_output=True, text=True).stdout.split()
            状态 = subprocess.run(['ps', '-o', 'stat=', '-p', 子[0]], capture_output=True, text=True).stdout.strip() if 子 else ''
            if 状态 and 状态[0] in 要的状态:
                break
            time.sleep(0.05)
        self.assertTrue(状态 and 状态[0] in 要的状态, f'没等到要的状态：{状态}')
        return self.走一遍(假后台.pid)

    def 走一遍(self, 后台, 先=''):
        """跑这一段。先：在它前面摆好的几句（假的 ps、pgrep）"""
        with tempfile.TemporaryDirectory() as 资料库:
            for 空的 in ('模型', '运行环境'):  # 真的资料库里一直有这两个，没下载时是空的
                (Path(资料库) / 空的).mkdir()
            结果 = subprocess.run(['zsh', '-c', f'set -euo pipefail; {先} library={资料库} app=/没有这个应用 agent_pid={后台}; source {这一段}'],
                                capture_output=True, text=True, timeout=30)
        return 结果.returncode, 结果.stdout + 结果.stderr

    def test_已经退出没收走的_不算开着(self):
        码, 输出 = self.跑(['true'], 'Z')
        self.assertEqual(码, 0, 输出)

    def test_正在退出的_不算开着(self):
        """Mac 上退到一半的那一下：状态是 ?E，名字只剩括号里的几个字，认不出是应用里带的 restic（2026-12-24 真窗口那一份碰到）。摆不出真的，照当时的那一行假一份"""
        码, 输出 = self.走一遍(1, "pgrep() { print 4780; }; ps() { print -r -- '4780 ?E   (restic)'; };")
        self.assertEqual(码, 0, 输出)

    def test_真开着的_照样查出来(self):
        码, 输出 = self.跑(['sleep', '20'], 'SI')
        self.assertNotEqual(码, 0, 输出)
        self.assertIn('后台却开着别的程序', 输出)


if __name__ == '__main__':
    unittest.main()
