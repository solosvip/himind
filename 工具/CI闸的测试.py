#!/usr/bin/env python3
"""工具/CI/闸.py 的小测试：各份跑到不同的地步时，那道闸是接着等、放行，还是报红。"""

import contextlib
import importlib.util
import io
import sys
import unittest
import unittest.mock
import urllib.parse
from datetime import datetime
from pathlib import Path

位置 = Path(__file__).resolve().parent / 'CI' / '闸.py'
规格 = importlib.util.spec_from_file_location('gate', str(位置))
工具 = importlib.util.module_from_spec(规格)
规格.loader.exec_module(工具)
sys.path.insert(0, str(位置.parent))
import 没变  # noqa: E402


def 份(名字, 状态='completed', 结论='success'):
    return {'name': 名字, 'status': 状态, 'conclusion': 结论 if 状态 == 'completed' else None}


class 闸(unittest.TestCase):
    def 判(self, *各份, 要等=('规则', '网页'), 过了几秒=10, 随后=()):
        return 工具.判(list(各份), list(要等), 过了几秒, 随后)

    def test_都过了才放行(self):
        self.assertEqual(self.判(份('规则'), 份('网页 1/2'), 份('网页 2/2'))[0], '过')

    def test_还有一份在跑就等(self):
        结论, 说明 = self.判(份('规则'), 份('网页 1/2'), 份('网页 2/2', 'in_progress'))
        self.assertEqual(结论, '等')
        self.assertIn('网页 2/2', 说明)

    def test_有一份没过马上报红_不等剩下的(self):
        结论, 说明 = self.判(份('规则', 结论='failure'), 份('网页 1/2', 'queued'), 份('网页 2/2', 'in_progress'))
        self.assertEqual((结论, 说明), ('没过', '没通过：规则'))

    def test_取消的_超时的_跳过的都不算过(self):
        for 果 in ('cancelled', 'timed_out', 'skipped', None):
            with self.subTest(果=果):
                self.assertEqual(self.判(份('规则'), 份('网页 1/1', 结论=果))[0], '没过')

    def test_十四份里少开一份_不能当成都过了(self):
        """防：机器是一台一台开出来的，只看见先开的几份、都过了，就放行"""
        self.assertEqual(self.判(份('规则'), 份('网页 1/2'))[0], '等')
        结论, 说明 = self.判(份('规则'), 份('网页 1/2'), 过了几秒=工具.多久还不见就算没有 + 1)
        self.assertEqual(结论, '没过')
        self.assertIn('网页 2/2', 说明)

    def test_该跑的那一组一份都没有_不能当成都过了(self):
        self.assertEqual(self.判(份('规则'))[0], '等')
        self.assertEqual(self.判(份('规则'), 过了几秒=工具.多久还不见就算没有 + 1)[0], '没过')

    def test_这次用不着的那组不等也不管(self):
        """防：只改文档的 PR 也得排队等一台 Mac 开出来"""
        self.assertEqual(self.判(份('规则'), 份('Swift 1/3', 'queued'), 份('窗口 1/2', 结论='cancelled'), 要等=('规则',))[0], '过')

    def test_没碰外框的_苹果机器开出来就放行_不等它跑完(self):
        """防：一台没开出来也放行，合了以后没有人在查；已经没过了还放行"""
        别的 = [份('规则'), 份('网页 1/1')]
        self.assertEqual(self.判(*别的, 份('真窗口 1/1', 'queued'), 随后=['真窗口'])[0], '过')
        self.assertEqual(self.判(*别的, 份('真窗口 1/1', 结论='cancelled'), 随后=['真窗口'])[0], '过')
        self.assertEqual(self.判(*别的, 随后=['真窗口'])[0], '等')
        self.assertEqual(self.判(*别的, 份('真窗口 1/2', 'queued'), 随后=['真窗口'])[0], '等')
        self.assertEqual(self.判(*别的, 份('真窗口 1/1', 结论='failure'), 随后=['真窗口']), ('没过', '没通过：真窗口 1/1'))

    def test_哪几组不等_照改的文件算(self):
        self.assertEqual(没变.要不要跑.随后查的(['规则', '应用', '真窗口']), ['真窗口', '只在Mac'])
        self.assertEqual(没变.要不要跑.随后查的(['规则', '网页']), [])
        self.assertEqual(没变.要不要跑.随后查的(['规则', '外框', '真窗口', '等苹果机器']), [])

    def test_同一份跑过几回的只看最新一回(self):
        """防：没过的重跑过了，或者闸补开了一份，还照着旧的那回报红"""
        各份 = [dict(份('网页 1/1', 结论='failure'), id=3), dict(份('网页 1/1'), id=8), dict(份('全部检查', 'in_progress'), id=9), dict(份('规则'), id=1)]
        留 = 工具.只留最新(各份, '全部检查')
        self.assertEqual({x['name']: x['id'] for x in 留}, {'网页 1/1': 8, '规则': 1})
        self.assertEqual(self.判(*留)[0], '过')

    def test_该跑没开出来的_找得到是哪份工作流(self):
        """「全跑」和一次改三百多个文件的 PR，GitHub 不会自己开全，靠闸照组名补开"""
        self.assertEqual(工具.哪份工作流(['网页', '写法', '后台规模']), ['检查-后台规模.yml', '检查-网页.yml'])
        要不要跑 = importlib.util.module_from_spec(需 := importlib.util.spec_from_file_location('needed', str(位置.parent / '要不要跑.py')))
        需.loader.exec_module(要不要跑)
        for 组 in 要不要跑.组:
            self.assertEqual(len(工具.哪份工作流([组])), 1, 组)

    def test_补开的写法(self):
        """开在这个 PR 的分支上，带着 PR 号：截图那几台要照它取描述；一份没开成不耽误别的"""
        发过 = []

        def 假的(路径, 发=None):
            发过.append((路径, 发))
            if len(发过) == 1:
                raise OSError('403')
        for 名, 值 in (('问', 假的), ('哪份工作流', lambda 组们: ['检查-插件.yml', 'b.yml'])):
            self.addCleanup(setattr, 工具, 名, getattr(工具, 名))
            setattr(工具, 名, 值)
        with unittest.mock.patch.dict('os.environ', {'HIMIND_HEAD_REF': 'fix/甲', 'HIMIND_PR': '12'}), contextlib.redirect_stdout(io.StringIO()) as 印的:
            工具.补开(['插件'])
        self.assertEqual(发过[1], ('actions/workflows/b.yml/dispatches', {'ref': 'fix/甲', 'inputs': {'pr': '12'}}))
        self.assertIn('检查-插件.yml 没成', 印的.getvalue())

    def 不用等的(self, 条们, 要等=('规则', '真窗口', '只在Mac'), 不许看=''):
        """条们：{这一份: 存过的那几条}"""
        def 假的(路径, 发=None):
            名 = urllib.parse.unquote(路径.split('key=')[1])[len('没变-'):-1]
            if 条们.get(名) == '问不到':
                raise OSError('503')
            return {'actions_caches': 条们.get(名, [])}
        with unittest.mock.patch.object(工具, '问', 假的), unittest.mock.patch.object(没变, '算', lambda 名, 文件: 'aa'), \
                unittest.mock.patch.object(没变, '文件们', list), unittest.mock.patch.object(没变, '这回许看', lambda: 不许看), \
                unittest.mock.patch.dict('os.environ', {'GITHUB_REF': 'refs/pull/1/merge'}), contextlib.redirect_stdout(io.StringIO()):
            return 工具.不用等的(list(要等), 没变)

    def test_苹果机器那两组没变就不等_说不清的照等(self):
        """防：文件变了、问不到、写了「全跑」，闸也不等苹果机器，带着没查过的合进去"""
        def 条(名, 串='aa'):
            return {'key': '没变-%s-%s-macos26_ARM64_1-77' % (名, 串), 'ref': 'refs/pull/1/merge'}
        两组 = {'只在Mac': [条('只在Mac')], '真窗口 1/1': [条('真窗口 1/1')]}
        self.assertEqual(set(self.不用等的(两组)), {'只在Mac', '真窗口'})
        self.assertTrue(self.不用等的(两组)['只在Mac']['只在Mac'].endswith('/runs/77'))
        self.assertEqual(set(self.不用等的({**两组, '只在Mac': [条('只在Mac', 'bb')]})), {'真窗口'})
        self.assertEqual(set(self.不用等的({**两组, '真窗口 1/1': '问不到'})), {'只在Mac'})
        self.assertEqual(self.不用等的(两组, 不许看='PR 描述里写了「全跑」'), {})
        self.assertEqual(self.不用等的(两组, 要等=('规则', '网页')), {})

    def test_只停排着队的那趟(self):
        """防：把别的组、已经在跑的也停了"""
        趟们 = [{'id': 1, 'path': '.github/workflows/检查-只在Mac.yml', 'event': 'pull_request', 'status': 'queued'},
              {'id': 2, 'path': '.github/workflows/检查-只在Mac.yml', 'event': 'push', 'status': 'queued'},
              {'id': 3, 'path': '.github/workflows/检查-真窗口.yml', 'event': 'pull_request', 'status': 'in_progress'},
              {'id': 4, 'path': '.github/workflows/检查-网页.yml', 'event': 'pull_request', 'status': 'queued'}]
        停了 = []

        def 假的(路径, 发=None):
            if 发 is not None:
                停了.append(路径)
            return {'workflow_runs': 趟们}
        with unittest.mock.patch.object(工具, '问', 假的), contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(工具.停掉(['只在Mac', '真窗口'], 'abc'), [])
            self.assertEqual(停了, ['actions/runs/1/cancel'])
            停了.clear()
            工具.停掉(['真窗口'], 'abc', ('in_progress',))
            self.assertEqual(停了, ['actions/runs/3/cancel'], '放行时还没完的也停')
            趟们.clear()
            self.assertEqual(工具.停掉(['只在Mac'], 'abc'), ['只在Mac'], '还没列出来的，下一回接着找')

    def test_用时表最晚跑完的排最前(self):
        起 = datetime(2026, 12, 23, 9, 0, 0)
        表 = 工具.用时表([
            {'name': '规则', 'started_at': '2026-12-23T09:00:08Z', 'completed_at': '2026-12-23T09:00:20Z', 'conclusion': 'success'},
            {'name': '网页 1/2', 'started_at': '2026-12-23T09:00:10Z', 'completed_at': '2026-12-23T09:00:55Z', 'conclusion': 'success'},
            {'name': '还没跑完', 'started_at': '2026-12-23T09:00:10Z', 'completed_at': None, 'conclusion': None}], 起)
        self.assertEqual([(名, 开, 跑) for _, 名, 开, 跑, _ in 表], [('网页 1/2', 10, 45), ('规则', 8, 12)])


if __name__ == '__main__':
    unittest.main()
