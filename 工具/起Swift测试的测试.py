"""起Swift测试：一条崩了，前面跑完的照样算、还没轮到的接着跑完、只有崩的那条要单独再跑；事件认得出过了、没过、跳过、已知的问题。"""
import json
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
    if 'boom' in 条: 写.write('{{"kind": "ev'); 写.flush(); os.kill(os.getpid(), signal.SIGILL)
    if 'size' in 条: 记('issueRecorded', 条, 2, issue={{'isKnown': False}})
    if 'last' in 条: 记('issueRecorded', 条, 2, issue={{'isKnown': True}})
    记('testEnded', 条, 3.5)
'''


class 起Swift测试(unittest.TestCase):
    def test_一条崩了别的照样有结果(self):
        with tempfile.TemporaryDirectory() as 夹:
            夹 = Path(夹)
            程序, 记下 = 夹 / 'AgentTests-test-runner', 夹 / '几回'
            程序.write_text(假的.format(python=sys.executable, 记下=str(记下)), encoding='utf-8')
            程序.chmod(0o755)
            with mock.patch.object(起法, '测试程序', lambda: {'AgentTests': 程序}), mock.patch.object(起法, '应用', 夹):
                全 = {条.replace('/', '.') for 条 in 起法.列名单().split()}
                self.assertEqual(len(全), 5)
                结果, 半路 = 起法.跑这些(全, 夹)
            self.assertEqual(半路, {'AgentTests.甲.boom()'})
            self.assertEqual(结果, {'AgentTests.甲.first()': (True, 2.5), 'AgentTests.甲.size(_:limit:)': (False, 2.5),
                                  'AgentTests.乙.last()': (True, 2.5), 'AgentTests.乙.skipped()': (None, 0.0)})
            self.assertEqual(记下.read_text(encoding='utf-8').count('起了一回'), 2, '崩了只多起一回，崩的那条不跟着再崩一次')

    def test_一整组的事件和别的行不当成一条(self):
        行们 = [{'kind': 'test', 'payload': {'id': 'AgentTests.甲/a()/F.swift:1:2'}},
              {'kind': 'event', 'payload': {'kind': 'testStarted', 'testID': 'AgentTests.甲', 'instant': {'absolute': 0}}},
              {'kind': 'event', 'payload': {'kind': 'runStarted', 'instant': {'absolute': 0}}}]
        self.assertEqual(起法.读事件('\n'.join(map(json.dumps, 行们))), ({}, set()))


if __name__ == '__main__':
    unittest.main()
