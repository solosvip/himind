#!/usr/bin/env python3
"""工具/CI/看检查.py 的小测试：拿一回编的检查结果，看印出来的数和没过的那几条对不对，不连网。

用法（在仓库根目录运行）：python3 工具/CI看检查的测试.py
工具/跑检查.py 的「规则」会跑 工具/ 里所有「…的测试.py」。要兼容 Python 3.9。
"""

import importlib.util
import re
import sys
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
规格 = importlib.util.spec_from_file_location('ci_look', str(Path(__file__).resolve().parent / 'CI' / '看检查.py'))
工具 = importlib.util.module_from_spec(规格)
规格.loader.exec_module(工具)


def 一份(名, 开, 完, 结论, 提醒=()):
    return {'databaseId': 1, 'name': 名, 'status': 'COMPLETED' if 完 else 'IN_PROGRESS', 'conclusion': 结论,
            'startedAt': '2026-12-23T10:00:%02dZ' % 开, 'completedAt': '2026-12-23T10:00:%02dZ' % 完 if 完 else None,
            'steps': {'nodes': [{'name': '跑检查', 'conclusion': 结论, 'startedAt': '2026-12-23T10:00:%02dZ' % 开,
                                 'completedAt': '2026-12-23T10:00:%02dZ' % 完 if 完 else None}]},
            'annotations': {'nodes': [{'annotationLevel': 级, 'title': 题, 'message': 话} for 级, 题, 话 in 提醒]}}


def 一回(*份们):
    return {'createdAt': '2026-12-23T10:00:00Z', 'status': 'IN_PROGRESS', 'conclusion': None,
            'workflowRun': {'databaseId': 7, 'workflow': {'name': '检查'}}, 'checkRuns': {'nodes': list(份们)}}


class 看检查(unittest.TestCase):
    def test_几份没跑完几份没过_慢的排前面(self):
        出 = 工具.印一回(一回(一份('规则', 4, 20, 'SUCCESS'), 一份('网页 1/2', 5, 45, 'FAILURE'), 一份('网页 2/2', 6, None, None)))
        self.assertIn('3 份，没跑完 1，没过 1，最晚的在第 45 秒跑完', 出[0])
        self.assertEqual([行.split('｜')[0].strip() for 行 in 出[1:]], ['… 网页 2/2', '✗ 网页 1/2', '✓ 规则'])
        self.assertIn('排队 5｜跑 40', 出[2])

    def test_没过的那几条印得出来(self):
        """防：只说哪一份没过，还得去翻几百行日志"""
        话 = '\n'.join(['✓ 过了的一条'] * 50 + ['✗ 导出一张图：提示条没出来', '✓ 又一条'])
        出 = 工具.印一回(一回(一份('网页 1/2', 5, 45, 'FAILURE', [
            ('FAILURE', '网页 没过', 话), ('FAILURE', '', 'Process completed with exit code 1.'), ('NOTICE', '每样几秒', '网页 40')])))
        self.assertEqual(出[2:], ['       〔网页 没过〕', '         ✗ 导出一张图：提示条没出来'])

    def test_几份工作流并成一回看_重跑过的只留最新(self):
        def 套(名, 号, *份们):
            return dict(一回(*份们), createdAt='2026-12-23T10:00:%02dZ' % 号, workflowRun={'databaseId': 号, 'workflow': {'name': 名}})
        旧 = dict(一份('网页 1/1', 5, 45, 'FAILURE'), databaseId=3)
        新 = dict(一份('网页 1/1', 5, 50, 'SUCCESS'), databaseId=8)
        闸 = dict(一份('全部检查', 4, 52, 'SUCCESS'), databaseId=2)
        出 = 工具.并成一回([套('检查-网页', 2, 新, 旧), 套('检查', 1, 闸), 套('合并后备料', 9, 一份('网页的依赖', 1, 5, 'SUCCESS'))])
        self.assertEqual([x['workflowRun']['databaseId'] for x in 出], [1, 9])
        self.assertEqual((出[0]['status'], 出[0]['conclusion'], 出[0]['createdAt']), ('COMPLETED', 'SUCCESS', '2026-12-23T10:00:01Z'))
        self.assertIn('2 份，没跑完 0，没过 0', 工具.印一回(出[0])[0])

    def test_闸绿了_停掉的苹果机器不算没过(self):
        """闸不等没变的那两组，还把排着队的停掉；可它们真没过、或者停掉的是别的组，照样算没过"""
        def 看(闸的, *别的):
            return 工具.并成一回([一回(dict(一份('全部检查', 4, 52, 闸的), databaseId=2), *别的)])[0]['conclusion']
        self.assertEqual(看('SUCCESS', 一份('真窗口 1/1', 5, 6, 'CANCELLED'), 一份('只在Mac', 5, 6, 'CANCELLED')), 'SUCCESS')
        self.assertEqual(看(None, 一份('真窗口 1/1', 5, 6, 'CANCELLED')), None, '闸还在等别的，也别先印成没过')
        self.assertEqual(看('SUCCESS', 一份('真窗口 1/1', 5, 6, 'FAILURE')), 'FAILURE')
        self.assertEqual(看('SUCCESS', 一份('网页 1/1', 5, 6, 'CANCELLED')), 'FAILURE')
        self.assertEqual(看('FAILURE', 一份('真窗口 1/1', 5, 6, 'CANCELLED')), 'FAILURE')

    def test_每步才印几秒的那些(self):
        出 = '\n'.join(工具.印一回(一回(一份('规则', 4, 20, 'SUCCESS', [('NOTICE', '每样几秒', '护栏 14')])), 每步=True))
        self.assertIn('跑检查 16', 出)
        self.assertIn('护栏 14', 出)

    def test_一眼花不了几点额度(self):
        """防：一层套一层地问，GitHub 照「最多会取多少样」算钱，一眼 40 点，几个窗口一起看，一小时的额度很快就空（2026-12-23）"""
        def 几点(问句):
            外面, 一共, 下一层 = [1], 0, None
            for 样 in re.finditer(r'first:(\d+)|[{}]', re.sub(r'filterBy:{[^}]*}', '', 问句)):
                if 样[1]:
                    一共 += 外面[-1]
                    下一层 = 外面[-1] * int(样[1])
                elif 样[0] == '{':
                    外面.append(下一层 or 外面[-1])
                    下一层 = None
                else:
                    外面.pop()
            return 一共 / 100
        self.assertLess(几点(工具.有哪几回), 1)
        self.assertLess(几点(工具.每份怎样), 3)

    def test_一条路的额度用光了换另一条_印出来一样(self):
        问过 = []

        def 假的(*参数):
            问过.append(参数[0])
            if 参数[0] == 'graphql':
                raise 工具.问不到('API rate limit exceeded')
            if 'actions/runs?' in 参数[0]:
                return {'workflow_runs': [{'id': 7, 'run_started_at': '2026-12-23T10:00:00Z', 'status': 'completed', 'conclusion': 'failure', 'name': '检查'}]}
            if '/jobs' in 参数[0]:
                return {'jobs': [
                    {'id': 1, 'name': '规则', 'status': 'completed', 'conclusion': 'success', 'started_at': '2026-12-23T10:00:04Z',
                     'completed_at': '2026-12-23T10:00:20Z', 'steps': []},
                    {'id': 2, 'name': '网页 1/2', 'status': 'completed', 'conclusion': 'failure', 'started_at': '2026-12-23T10:00:05Z',
                     'completed_at': '2026-12-23T10:00:45Z', 'steps': None}]}
            return [{'annotation_level': 'failure', 'title': '网页 没过', 'message': '✗ 导出一张图：提示条没出来'}]
        原来, 工具.gh = 工具.gh, 假的
        self.addCleanup(setattr, 工具, 'gh', 原来)
        self.addCleanup(setattr, 工具, '仓库', 工具.仓库)
        工具.仓库 = lambda: ('主人', '名')
        套, = 工具.问('a' * 40, lambda _: True)
        出 = 工具.印一回(套)
        self.assertIn('2 份，没跑完 0，没过 1，最晚的在第 45 秒跑完', 出[0])
        self.assertIn('✗ 网页 1/2｜排队 5｜跑 40', 出[1])
        self.assertIn('✗ 导出一张图：提示条没出来', 出[3])
        self.assertEqual([x for x in 问过 if 'annotations' in x], ['repos/主人/名/check-runs/2/annotations'])  # 过了的不问，省额度

    def test_没连上是没问到_不说成没有这条分支(self):
        def 假git(码, 出, 错):
            return lambda *_, **__: 工具.subprocess.CompletedProcess([], 码, 出, 错)
        self.addCleanup(setattr, 工具.subprocess, 'run', 工具.subprocess.run)
        工具.subprocess.run = 假git(128, '', 'fatal: unable to access: SSL_ERROR_SYSCALL')
        self.assertRaises(工具.问不到, 工具.停在哪, '哪条')
        工具.subprocess.run = 假git(0, 'a' * 40 + '\trefs/heads/哪条\n', '')
        self.assertEqual(工具.停在哪('哪条'), 'a' * 40)
        工具.subprocess.run = 假git(0, '', '')
        self.assertEqual(工具.停在哪('哪条'), '')

    def test_刚推上去_一条路说没有就换另一条问准(self):
        self.addCleanup(setattr, 工具, 'gh', 工具.gh)
        self.addCleanup(setattr, 工具, '仓库', 工具.仓库)
        self.addCleanup(setattr, 工具, '停在哪', 工具.停在哪)
        工具.仓库 = lambda: ('主人', '名')
        工具.gh = lambda *参数: {'data': {'repository': {'object': None}}} if 参数[0] == 'graphql' else {'workflow_runs': []}
        工具.停在哪 = lambda _: 'a' * 40
        self.assertEqual(工具.问('刚推的', lambda _: False), [])   # 还没有检查在跑，接着等
        工具.停在哪 = lambda _: ''
        with self.assertRaises(SystemExit) as 说的:
            工具.问('打错的名字', lambda _: False)
        self.assertEqual(str(说的.exception), 'GitHub 上没有 打错的名字')


if __name__ == '__main__':
    unittest.main(verbosity=1)
