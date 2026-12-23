#!/usr/bin/env python3
"""工具/CI/没变.py 的小测试：什么算「没变」、什么时候不许看上回的；各份工作流接得对不对。"""

import contextlib
import io
import os
import re
import sys
import unittest
from pathlib import Path
from unittest import mock

工具夹 = Path(__file__).resolve().parent
仓库 = 工具夹.parent
sys.path.insert(0, str(工具夹 / 'CI'))
import 没变  # noqa: E402

工作流 = {
    '.github/workflows/检查-后台.yml': 'jobs:\n  backend:\n    name: 后台 ${{ matrix.share }}/7\n',
    '.github/workflows/检查-真窗口.yml': 'jobs:\n  window:\n    name: 真窗口 ${{ matrix.share }}/2\n    strategy:\n      matrix:\n        share: [1, 2]\n',
}
原来 = {**{名: '1' for 名 in 工作流}, 'app/Sources/Agent/A.swift': '1', 'app/Tests/AgentTests/OneTests.swift': '1', 'app/Tests/AgentTests/TwoTests.swift': '1',
      'web/src/kb/a.ts': '1', 'docs/x.md': '1', '.github/actions/备后台机器/action.yml': '1', '工具/跑检查.py': '1'}


def 算(名字, 刨掉=(), **改了):
    return 没变.算(名字, list({**原来, **改了}.items()), 刨掉, 工作流.__getitem__)


def 一条(名字, 串, 机器='macos26_ARM64_1', 趟='7', 来处='refs/pull/1/merge'):
    return {'key': '没变-%s-%s-%s-%s' % (名字, 串, 机器, 趟), 'ref': 来处}


class 没变的(unittest.TestCase):
    def test_改了它的文件就不一样_改了不归它的还一样(self):
        """防：改了代码，还照上回的算过"""
        后台 = 算('后台 3/7')
        for 文件 in ('app/Sources/Agent/A.swift', 'app/Tests/AgentTests/OneTests.swift', '.github/actions/备后台机器/action.yml', '工具/跑检查.py',
                   '.github/workflows/检查-后台.yml'):
            self.assertNotEqual(算('后台 3/7', **{文件: '2'}), 后台, 文件)
        for 文件 in ('web/src/kb/a.ts', 'docs/x.md', '.github/workflows/检查-真窗口.yml'):
            self.assertEqual(算('后台 3/7', **{文件: '2'}), 后台, 文件)
        self.assertNotEqual(算('后台 3/7', **{'从没见过的夹/一个.x': '1'}), 后台, '清单里没写到的，算进去')

    def test_第几份共几份不同就不一样(self):
        self.assertEqual(len({算('后台 3/7'), 算('后台 4/7'), 算('后台 3/8')}), 3)

    def test_后台那几台刨掉这台不编的测试文件(self):
        刨 = {'app/Tests/AgentTests/TwoTests.swift'}
        self.assertEqual(算('后台 3/7', 刨), 算('后台 3/7', 刨, **{'app/Tests/AgentTests/TwoTests.swift': '2'}))
        self.assertNotEqual(算('后台 3/7', 刨), 算('后台 3/7', 刨, **{'app/Tests/AgentTests/OneTests.swift': '2'}))

    def test_刨掉的正好是别的台编的_合起来每个文件都有人管(self):
        """防：哪个测试文件七台都刨掉了，改坏了它也没人跑。拿仓库里真的文件算。"""
        全部 = {str(文件.relative_to(仓库)) for 文件 in (仓库 / 'app/Tests/AgentTests').rglob('*.swift')}
        不编 = [没变.不编的('后台 %d/7' % i) for i in range(1, 8)]
        self.assertEqual(set.intersection(*不编), set())
        self.assertTrue(all(一 and 一 < 全部 for 一 in 不编))
        self.assertEqual(没变.不编的('网页 1/8'), set())

    def test_机器的系统版本算在里面_说不清就不看不记(self):
        一 = {'ImageOS': 'ubuntu24', 'RUNNER_ARCH': 'X64', 'ImageVersion': '20261201.1'}
        self.assertNotEqual(没变.系统(一), 没变.系统({**一, 'ImageVersion': '20261215.1'}))
        self.assertNotEqual(没变.系统(一), 没变.系统({**一, 'RUNNER_ARCH': 'ARM64'}))
        self.assertEqual(没变.系统({'ImageOS': 'ubuntu24'}), '')

    def test_这几种一律照跑(self):
        """防：写了「全跑」、点了重跑，还拿上回的糊弄；外人在自己的 PR 里先存一条假的"""
        def pr(描述='', 谁的='我/库'):
            return {'pull_request': {'body': 描述, 'head': {'repo': {'full_name': 谁的}}}, 'repository': {'full_name': '我/库'}}
        self.assertEqual(没变.许看('pull_request', pr('做了什么\n不全跑'), '1'), '')
        self.assertTrue(没变.许看('pull_request', pr('做了什么\n全跑\n'), '1'))
        self.assertTrue(没变.许看('pull_request', pr(), '2'))
        self.assertTrue(没变.许看('pull_request', pr(谁的='外人/库'), '1'))
        self.assertTrue(没变.许看('pull_request', {}, '1'))
        self.assertTrue(没变.许看('push', {}, '1'))
        self.assertTrue(没变.许看('workflow_dispatch', {}, '1'))

    def test_闸替苹果机器看_只认最近那版系统上过的(self):
        名 = '只在Mac'
        self.assertEqual(没变.记过的(名, 'aa', [一条(名, 'aa')], {'refs/pull/1/merge'}), 一条(名, 'aa')['key'])
        self.assertEqual(没变.记过的(名, 'aa', [一条(名, 'bb')], {'refs/pull/1/merge'}), '', '文件变了')
        self.assertEqual(没变.记过的(名, 'aa', [一条(名, 'bb', '新系统'), 一条(名, 'aa')], {'refs/pull/1/merge'}), '', '最近那版系统上没过过')
        self.assertEqual(没变.记过的(名, 'aa', [一条(名, 'aa', 来处='refs/pull/2/merge')], {'refs/pull/1/merge'}), '', '别的 PR 存的')
        self.assertEqual(没变.记过的(名, 'aa', [], {'refs/pull/1/merge'}), '')

    def test_份名照工作流里分了几台(self):
        self.assertEqual(没变.份名(工作流['.github/workflows/检查-真窗口.yml'], '真窗口'), ['真窗口 1/2', '真窗口 2/2'])
        self.assertEqual(没变.份名('jobs:\n  mac_only:\n    name: 只在Mac\n    runs-on: macos-26\n', '只在Mac'), ['只在Mac'])
        for 组 in 没变.要不要跑.苹果机器:
            self.assertTrue(没变.份名((仓库 / ('.github/workflows/检查-%s.yml' % 组)).read_text(encoding='utf-8'), 组))

    def test_说出是哪一趟(self):
        with mock.patch.dict(os.environ, {'GITHUB_REPOSITORY': '我/库', 'GITHUB_SERVER_URL': 'https://x'}), contextlib.redirect_stdout(io.StringIO()) as 印的:
            没变.说(一条('后台 3/7', 'aa', 趟='123')['key'])
        self.assertIn('::notice title=没变::https://x/我/库/actions/runs/123\n', 印的.getvalue())

    def test_每份工作流都接上了_后面的步子一步没漏(self):
        """防：说了「这回不跑」，后面有一步忘了写条件，照样装机器、编、跑；或者新加一组忘了接。"""
        接上的 = set()
        for 份 in sorted((仓库 / '.github/workflows').glob('检查*.yml')):
            for 段 in re.split(r'(?m)^(?=  \w+:$)', 份.read_text(encoding='utf-8').split('\njobs:\n', 1)[1]):
                名 = re.search(r'(?m)^    name: (\S+)', 段)
                步们 = re.split(r'(?m)^(?=      - )', 段)[1:]
                if not 名 or 名[1] in 没变.照跑的组 + ('全部检查',):
                    continue
                self.assertIn('actions/checkout', 步们[0], 名[1])
                self.assertIn('uses: ./.github/actions/没变就不跑', 步们[1], 名[1])
                for 步 in 步们[2:]:
                    条件 = (re.search(r'(?m)^      (?:- |  )if: (.*)$', 步) or [None, ''])[1]
                    self.assertTrue("steps.before.outputs.same != 'yes'" in 条件 or 'failure()' in 条件 or "steps.check.outputs.clean == 'yes'" in 条件,
                                    '%s 这一步没写条件：\n%s' % (名[1], 步))
                self.assertEqual(sum('actions/记下一次过' in 步 for 步 in 步们), 1, 名[1])
                接上的.add(名[1])
        self.assertEqual(接上的, set(没变.要不要跑.组) - set(没变.照跑的组))

    def test_取得到每个文件内容的编号(self):
        self.addCleanup(os.chdir, os.getcwd())
        os.chdir(str(仓库))
        出 = dict(没变.文件们())
        self.assertIn('工具/CI/没变.py', 出)
        self.assertRegex(出['工具/CI/没变.py'], r'^100\d{3}[0-9a-f]{40}$')


if __name__ == '__main__':
    unittest.main()
