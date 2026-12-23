#!/usr/bin/env python3
"""工具/CI/重跑.py 的小测试：一版检查的几回里，挑哪几回重跑。"""

import importlib.util
import unittest
from pathlib import Path

位置 = Path(__file__).resolve().parent / 'CI' / '重跑.py'
规格 = importlib.util.spec_from_file_location('rerun', str(位置))
工具 = importlib.util.module_from_spec(规格)
规格.loader.exec_module(工具)


def 回(号, 名, 状态='completed', 结论='success'):
    return {'id': 号, 'name': 名, 'status': 状态, 'conclusion': 结论 if 状态 == 'completed' else None}


class 重跑(unittest.TestCase):
    def test_只挑没过的_闸另放(self):
        要跑, 没完, 闸 = 工具.挑([回(1, '检查', 结论='failure'), 回(2, '检查-网页', 结论='failure'), 回(3, '检查-后台')])
        self.assertEqual([x['id'] for x in 要跑], [2])
        self.assertEqual((没完, 闸['id']), ([], 1))

    def test_同一份工作流只看最新那一回(self):
        """防：重开过一次 PR，这一版上有两回，照着旧的那回重跑"""
        要跑, _, _ = 工具.挑([回(2, '检查-网页', 结论='failure'), 回(9, '检查-网页'), 回(1, '检查')])
        self.assertEqual(要跑, [])

    def test_还在跑的说出来_被取消的也重跑(self):
        要跑, 没完, _ = 工具.挑([回(1, '检查'), 回(2, '检查-后台', 'in_progress'), 回(3, '检查-插件', 结论='cancelled')])
        self.assertEqual(([x['id'] for x in 要跑], [x['id'] for x in 没完]), ([3], [2]))

    def test_别的工作流不算(self):
        self.assertEqual(工具.挑([回(1, '合并后备料', 结论='failure'), 回(2, '按需检查', 结论='failure')]), ([], [], None))


if __name__ == '__main__':
    unittest.main()
