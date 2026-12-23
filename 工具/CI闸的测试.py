#!/usr/bin/env python3
"""工具/CI/闸.py 的小测试：各份跑到不同的地步时，那道闸是接着等、放行，还是报红。"""

import importlib.util
import unittest
from datetime import datetime
from pathlib import Path

位置 = Path(__file__).resolve().parent / 'CI' / '闸.py'
规格 = importlib.util.spec_from_file_location('gate', str(位置))
工具 = importlib.util.module_from_spec(规格)
规格.loader.exec_module(工具)


def 份(名字, 状态='completed', 结论='success'):
    return {'name': 名字, 'status': 状态, 'conclusion': 结论 if 状态 == 'completed' else None}


class 闸(unittest.TestCase):
    def 判(self, *各份, 要等=('规则', '网页'), 过了几秒=10):
        return 工具.判(list(各份), list(要等), 过了几秒)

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

    def test_用时表最晚跑完的排最前(self):
        起 = datetime(2026, 12, 23, 9, 0, 0)
        表 = 工具.用时表([
            {'name': '规则', 'started_at': '2026-12-23T09:00:08Z', 'completed_at': '2026-12-23T09:00:20Z', 'conclusion': 'success'},
            {'name': '网页 1/2', 'started_at': '2026-12-23T09:00:10Z', 'completed_at': '2026-12-23T09:00:55Z', 'conclusion': 'success'},
            {'name': '还没跑完', 'started_at': '2026-12-23T09:00:10Z', 'completed_at': None, 'conclusion': None}], 起)
        self.assertEqual([(名, 开, 跑) for _, 名, 开, 跑, _ in 表], [('网页 1/2', 10, 45), ('规则', 8, 12)])


if __name__ == '__main__':
    unittest.main()
