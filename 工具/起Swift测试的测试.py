"""起Swift测试：一条崩了，前面跑完的照样算、还没轮到的接着跑完、只有崩的那条要单独再跑，它留下的临时文件夹收走；事件认得出过了、没过、跳过、已知的问题。"""
import contextlib
import io
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import 起Swift测试 as 起法

假的 = '''#!{python}
import json, os, re, signal, sys
参数 = sys.argv[1:]
条们 = ['甲/first()', '甲/boom()', '甲/size(_:limit:)', '乙/last()', '乙/skipped()']
if '--list-tests' in 参数:
    print('\\n'.join('AgentTests.' + 条 for 条 in 条们)); sys.exit()
式子, 写 = re.compile(参数[参数.index('--filter') + 1]), open(参数[参数.index('--event-stream-output-path') + 1], 'w')
open({记下!r}, 'a').write('起了一回\\n')
def 记(种, 条, 时, **别的):
    事 = {{'kind': 种, 'testID': 'AgentTests.' + 条 + '/F.swift:1:2', 'instant': {{'absolute': 时}}, **别的}}
    写.write(json.dumps({{'kind': 'event', 'payload': 事}}) + '\\n'); 写.flush()
for 条 in 条们:
    if not 式子.search('AgentTests.' + 条 + '/F.swift:1:2'): continue
    if 'skipped' in 条: 记('testSkipped', 条, 0); continue
    记('testStarted', 条, 1)
    if 'boom' in 条:
        写.write('{{"kind": "ev'); 写.flush()
        留下 = os.path.join(os.environ['TMPDIR'], f'himind-tests-{{os.getpid()}}', '不许写')
        os.makedirs(留下); open(os.path.join(留下, '甲'), 'w').close(); os.chmod(留下, 0o500)
        print('💣 Program crashed: Signal 4: Backtracing from 0x7f7b...')
        print('\\x1b[0K💣 Program crashed: Illegal instruction at 0x7f7b\\n\\n0 0x7f7b 坏的() + 510 in 库.so\\n1 0x7f7c 叫它的() in 测试.so', flush=True)
        os.kill(os.getpid(), signal.SIGILL)
    if 'size' in 条: 记('issueRecorded', 条, 2, issue={{'isKnown': False}})
    if 'last' in 条: 记('issueRecorded', 条, 2, issue={{'isKnown': True}})
    记('testEnded', 条, 3.5)
'''


def 不在了的进程号():
    子 = subprocess.Popen([sys.executable, '-c', ''])
    子.wait()
    return 子.pid


class 起Swift测试(unittest.TestCase):
    def test_一条崩了别的照样有结果(self):
        with tempfile.TemporaryDirectory() as 夹:
            夹 = Path(夹)
            程序, 记下 = 夹 / 'AgentTests-test-runner', 夹 / '几回'
            程序.write_text(假的.format(python=sys.executable, 记下=str(记下)), encoding='utf-8')
            程序.chmod(0o755)
            临时 = 夹 / '临时'
            早有的 = 临时 / f'himind-tests-{不在了的进程号()}'
            早有的.mkdir(parents=True)
            印的 = io.StringIO()
            with mock.patch.object(起法, '测试程序', lambda: {'AgentTests': 程序}), mock.patch.object(起法, '应用', 夹), \
                    mock.patch.dict(os.environ, {'TMPDIR': str(临时), 'GITHUB_ACTIONS': 'true'}), contextlib.redirect_stdout(印的):
                全 = {条.replace('/', '.') for 条 in 起法.列名单().split()}
                self.assertEqual(len(全), 5)
                结果, 半路 = 起法.跑这些(全, 夹)
            self.assertEqual(半路, {'AgentTests.甲.boom()'})
            self.assertEqual([一 for 一 in 临时.iterdir()], [早有的], '崩了的那一回留下的收走，不是它留下的不碰')
            self.assertIn('测试程序崩了::Illegal instruction｜坏的() + 510 in 库.so ← 叫它的() in 测试.so', 印的.getvalue())
            self.assertEqual(结果, {'AgentTests.甲.first()': (True, 2.5), 'AgentTests.甲.size(_:limit:)': (False, 2.5),
                                  'AgentTests.乙.last()': (True, 2.5), 'AgentTests.乙.skipped()': (None, 0.0)})
            self.assertEqual(记下.read_text(encoding='utf-8').count('起了一回'), 2, '崩了只多起一回，崩的那条不跟着再崩一次')

    def test_崩了不停下来等人按键(self):
        """防：崩了以后印「按空格看详细」，没人按，每崩一回白等 30 秒（2026-12-23 PR #4）。"""
        with mock.patch.object(起法, '测试程序', lambda: {'AgentTests': '程序'}), mock.patch.object(起法.subprocess, 'run') as 跑:
            起法.起([], {'别的': '1'})
        self.assertEqual({名: 跑.call_args.kwargs['env'].get(名) for 名 in ('SWIFT_BACKTRACE', '别的')}, {'SWIFT_BACKTRACE': 'interactive=no', '别的': '1'})

    def test_多久没动静就停_按需跑的放宽(self):
        几秒, 干净 = [], {名: 值 for 名, 值 in os.environ.items() if 名 != 'HIMIND_STALL_SECONDS'}
        for 带着 in ({}, {'HIMIND_STALL_SECONDS': '1800'}):
            with mock.patch.object(起法, '测试程序', lambda: {'AgentTests': '程序'}), mock.patch.object(起法.subprocess, 'run') as 跑, \
                    mock.patch.dict(os.environ, {**干净, **带着}, clear=True):
                起法.起([])
            几秒.append(跑.call_args.args[0][2])
        self.assertEqual(几秒, ['180', '1800'])

    def test_一整组的事件和别的行不当成一条(self):
        行们 = [{'kind': 'test', 'payload': {'id': 'AgentTests.甲/a()/F.swift:1:2'}},
              {'kind': 'event', 'payload': {'kind': 'testStarted', 'testID': 'AgentTests.甲', 'instant': {'absolute': 0}}},
              {'kind': 'event', 'payload': {'kind': 'runStarted', 'instant': {'absolute': 0}}}]
        self.assertEqual(起法.读事件('\n'.join(map(json.dumps, 行们))), ({}, set()))


if __name__ == '__main__':
    unittest.main()
