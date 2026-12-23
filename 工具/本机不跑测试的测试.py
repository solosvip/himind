#!/usr/bin/env python3
"""工具/本机不跑测试.py 的小测试：该拦的命令拦、该放的放，拦下时记一行触发日志、说明里写着改用哪条。

像钩子那样从标准输入喂命令，看退出码和说明；触发日志写到临时文件（HIMIND_HOOK_LOG），不碰真的日志。
用法（在仓库根目录运行）：python3 工具/本机不跑测试的测试.py
工具/跑检查.py 的「规则」会跑 工具/ 里所有「…的测试.py」。要兼容 Python 3.9（苹果系统自带的是 3.9）。
"""

import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
钩子 = Path(__file__).resolve().parent / '本机不跑测试.py'

要拦的 = [
    'swift test',
    'cd app && swift test 2>&1 | tail -20',
    "cd /x/app && SWT_EXPERIMENTAL_MAXIMUM_PARALLELIZATION_WIDTH=6 swift test --skip-build --skip 'A|B'",
    'swift test --filter PageFrameTests',
    'time (cd app && swift test)',
    'swift test --package-path app',
    'cd app\nswift test',
    'swift test \\\n  --skip-build',
    '/usr/bin/swift test',
    'echo 开始; swift test; echo 完了',
    'npx vitest run src/paper',
    'cd web && npx --yes vitest',
    'web/node_modules/.bin/vitest run',
    'npm test',
    'npm --prefix web run test -- src/nav',
    'npm run check:browser',
    'python3 工具/跑检查.py 网页 3/12',
    'python3 -B /x/himind/工具/跑检查.py 规则',
    'python3 工具/跑Swift测试.py 跑 2/8',
    'HIMIND_WEB_ONLY="compareMain" zsh checks/browserCheck.sh',
    'zsh web/checks/notes.sh',
    'zsh 工具/全链路检查/跑检查.sh 导出',
    '浏览器插件/检查/跑检查.sh 假后台',
    'nohup zsh 浏览器插件/检查/公众号端到端.sh > x.log 2>&1 &',
]
要放的 = [
    'swift test --list-tests',
    'swift test --help',
    'swift build --package-path app',
    'zsh 工具/安装应用.sh',
    'python3 工具/跑Swift测试.py 还原时间',
    'python3 工具/提交前检查.py',
    'python3 工具/CI/看检查.py try/全套-1 等',
    'zsh -n web/checks/notes.sh',
    'zsh -n 工具/全链路检查/跑检查.sh && echo 写法对',
    'cd web && npx tsc --noEmit',
    'npm --prefix web run typecheck',
    'npm run build',
    'npm ci --prefer-offline',
    'cat web/checks/browserCheck.sh | head',
    'git add 工具/跑检查.py',
    'grep -rn "swift test" docs',
    'git commit -m "test: swift test 先编好"',
    "cat > 说明.txt <<'EOF'\nswift test 会成片超时\nEOF",
    'echo "没配对的引号',
    'git push origin HEAD:refs/heads/try/全套-1',
]


def 跑钩子(command, 日志):
    输入 = json.dumps({'tool_name': 'Bash', 'tool_input': {'command': command}})
    env = dict(os.environ, HIMIND_HOOK_LOG=str(日志))
    return subprocess.run((sys.executable, str(钩子)), input=输入.encode(), stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env)


class 本机不跑测试(unittest.TestCase):
    def setUp(self):
        self.目录 = tempfile.TemporaryDirectory()
        self.日志 = Path(self.目录.name) / '钩子触发日志.log'

    def tearDown(self):
        self.目录.cleanup()

    def test_在本机真跑测试的拦下(self):
        """防：AI 顺手在本机跑测试，几十个浏览器、编 Swift 把用户的电脑占满"""
        for command in 要拦的:
            with self.subTest(command=command):
                r = 跑钩子(command, self.日志)
                self.assertEqual(r.returncode, 2)
                说明 = r.stderr.decode()
                self.assertIn('python3 工具/CI/看检查.py', 说明)
                self.assertIn('docs/agents/钩子登记册.md', 说明)

    def test_拦下时记一行触发日志(self):
        跑钩子('cd app && swift test', self.日志)
        行们 = self.日志.read_text(encoding='utf-8').splitlines()
        self.assertEqual(len(行们), 1)
        self.assertIn('｜本机不跑测试｜拦下｜swift test', 行们[0])

    def test_只查写法的和不是跑测试的放行(self):
        """防：查写法、编应用、grep 写着 swift test 的文件、提交说明里提到它，都被拦住，什么都做不了"""
        for command in 要放的:
            with self.subTest(command=command):
                r = 跑钩子(command, self.日志)
                self.assertEqual(r.returncode, 0, r.stderr.decode())
        self.assertFalse(self.日志.exists())

    def test_用户当面同意的那一回放行_记一笔(self):
        """防：GitHub 坏了、要在真窗口里复现时，用户点了头也跑不了；放行了却没留下记录"""
        r = 跑钩子('cd app && HIMIND_LOCAL_TEST=yes swift test --filter Paper', self.日志)
        self.assertEqual(r.returncode, 0, r.stderr.decode())
        self.assertIn('用户同意，放行', self.日志.read_text(encoding='utf-8'))
        self.assertEqual(跑钩子('HIMIND_LOCAL_TEST=no swift test', self.日志).returncode, 2)

    def test_看不懂的输入不拦(self):
        """防：钩子自己出错把所有命令都拦住"""
        env = dict(os.environ, HIMIND_HOOK_LOG=str(self.日志))
        r = subprocess.run((sys.executable, str(钩子)), input=b'not json', stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env)
        self.assertEqual(r.returncode, 0)
        self.assertIn('钩子出错', self.日志.read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main(verbosity=1)
