#!/usr/bin/env python3
"""工具/Swift测试走入口.py 的小测试：该拦的命令拦、该放的放，拦下时记一行触发日志、说明里写着改用哪条。

像钩子那样从标准输入喂命令，看退出码和说明；触发日志写到临时文件（HIMIND_HOOK_LOG），不碰真的日志。
用法（在仓库根目录运行）：python3 工具/Swift测试走入口的测试.py
工具/跑检查.sh 的「规则」和「快」会跑 工具/ 里所有「…的测试.py」。要兼容 Python 3.9（CI 虚拟机里是 3.9）。
"""

import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
钩子 = Path(__file__).resolve().parent / 'Swift测试走入口.py'

要拦的 = [
    'swift test',
    'cd app && swift test 2>&1 | tail -20',
    "cd /x/app && SWT_EXPERIMENTAL_MAXIMUM_PARALLELIZATION_WIDTH=6 swift test --skip-build --skip 'A|B'",
    'time (cd app && swift test)',
    'swift test --no-parallel',
    'swift test --package-path app',
    'cd app\nswift test',
    'swift test \\\n  --skip-build',
    '/usr/bin/swift test',
    'echo 开始; swift test; echo 完了',
]
要放的 = [
    'swift test --filter PageFrameTests',
    'cd app && swift test --filter "A|B" 2>&1 | grep x',
    'swift test --filter=XLink',
    'swift test \\\n  --filter PageFileTests',
    'swift test --list-tests',
    'swift test --help',
    'swift build --build-tests',
    'grep -n "swift test" 工具/跑检查.sh',
    "echo 'swift test'",
    "git commit -q -F - <<'EOF'\nswift test 改了什么\nEOF",
    'zsh 工具/跑检查.sh 应用',
    'gh pr comment 1 --body "直接敲 \\`swift test\\` 会超时"',
    'ab eval "swift test',
    '',
]


def 跑钩子(command, 日志):
    输入 = json.dumps({'tool_name': 'Bash', 'tool_input': {'command': command}})
    env = dict(os.environ, HIMIND_HOOK_LOG=str(日志))
    return subprocess.run((sys.executable, str(钩子)), input=输入.encode(), stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env)


class Swift测试走入口(unittest.TestCase):
    def setUp(self):
        self.目录 = tempfile.TemporaryDirectory()
        self.日志 = Path(self.目录.name) / '钩子触发日志.log'

    def tearDown(self):
        self.目录.cleanup()

    def test_直接跑全套的拦下(self):
        """防：AI 直接敲 swift test 跑全套，几百条同时跑成片超时，当成代码坏了"""
        for command in 要拦的:
            with self.subTest(command=command):
                r = 跑钩子(command, self.日志)
                self.assertEqual(r.returncode, 2)
                说明 = r.stderr.decode()
                self.assertIn('zsh 工具/跑检查.sh 应用', 说明)
                self.assertIn('docs/agents/钩子登记册.md', 说明)

    def test_拦下时记一行触发日志(self):
        跑钩子('cd app && swift test', self.日志)
        行们 = self.日志.read_text(encoding='utf-8').splitlines()
        self.assertEqual(len(行们), 1)
        self.assertIn('｜Swift 测试走入口｜拦下｜cd app && swift test', 行们[0])

    def test_挑了几条的和不是跑测试的放行(self):
        """防：调单条、grep 写着 swift test 的文件、提交说明里提到它，都被拦住，什么都做不了"""
        for command in 要放的:
            with self.subTest(command=command):
                r = 跑钩子(command, self.日志)
                self.assertEqual(r.returncode, 0, r.stderr.decode())
        self.assertFalse(self.日志.exists())

    def test_看不懂的输入不拦(self):
        """防：钩子自己出错把所有命令都拦住"""
        env = dict(os.environ, HIMIND_HOOK_LOG=str(self.日志))
        r = subprocess.run((sys.executable, str(钩子)), input=b'not json', stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env)
        self.assertEqual(r.returncode, 0)
        self.assertIn('钩子出错', self.日志.read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main(verbosity=1)
