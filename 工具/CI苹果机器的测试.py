#!/usr/bin/env python3
"""工具/CI/苹果机器.py 的小测试：主线上那两组到底算过、没过，还是得再等。认错了，没查过的就装到了用户电脑上。"""

import contextlib
import importlib.util
import io
import unittest
import unittest.mock
from pathlib import Path

位置 = Path(__file__).resolve().parent / 'CI' / '苹果机器.py'
规格 = importlib.util.spec_from_file_location('macs', str(位置))
工具 = importlib.util.module_from_spec(规格)
规格.loader.exec_module(工具)


def 份(名字, 状态='completed', 结论='success', 编号=1):
    return {'id': 编号, 'name': 名字, 'status': 状态, 'conclusion': 结论 if 状态 == 'completed' else None, 'html_url': '网址%d' % 编号}


class 一笔上怎么样(unittest.TestCase):
    def 判(self, *各份):
        return 工具.判(list(各份), '真窗口')

    def test_五种都认得(self):
        self.assertIsNone(self.判(份('网页 1/1')))
        self.assertEqual(self.判(份('真窗口 1/1')), '过')
        self.assertEqual(self.判(份('真窗口 1/1', 'queued')), '在查')
        self.assertEqual(self.判(份('真窗口 1/1', 结论='failure')), '没过')
        self.assertEqual(self.判(份('真窗口 1/1', 结论='cancelled')), '说不准')

    def test_两台里一台没过就是没过_少开一台不算过(self):
        self.assertEqual(self.判(份('真窗口 1/2', 'queued'), 份('真窗口 2/2', 结论='timed_out')), '没过')
        self.assertEqual(self.判(份('真窗口 1/2')), '在查')

    def test_重跑过的看最新一回(self):
        self.assertEqual(self.判(份('真窗口 1/1', 编号=9), 份('真窗口 1/1', 结论='failure', 编号=3)), '过')


class 从主线往回找(unittest.TestCase):
    def 查(self, *几笔):
        """几笔：从新到旧，每笔上「真窗口」那一份（None 是没开过）。"""
        笔们 = [('c%d' % i, '第 %d 笔' % i) for i in range(len(几笔))]
        return 工具.查到哪('真窗口', 笔们, lambda 提交, 标题: [几笔[int(提交[1:])]] if 几笔[int(提交[1:])] else [份('规则')])

    def test_没开过这一组的跳过_看前面那一笔的(self):
        self.assertEqual(self.查(None, None, 份('真窗口 1/1')), ('过', '第 2 笔'))

    def test_没过的带上那台的网址(self):
        self.assertEqual(self.查(None, 份('真窗口 1/1', 结论='failure', 编号=7), 份('真窗口 1/1')), ('没过', '第 1 笔 网址7'))

    def test_补好以后算过(self):
        self.assertEqual(self.查(份('真窗口 1/1'), 份('真窗口 1/1', 结论='failure'))[0], '过')

    def test_一笔都没开过_不能当成过了(self):
        self.assertEqual(self.查(None, None)[0], '说不准')


class 装之前等(unittest.TestCase):
    def 等(self, *几回):
        """几回：每问一回，两组各是什么。回 (退出码, 真跑过哪几组)。"""
        几回, 跑过 = [{'真窗口': (甲, ''), '只在Mac': (乙, '')} for 甲, 乙 in 几回], []
        with unittest.mock.patch.object(工具, '各组怎样', lambda 提交: 几回.pop(0) if len(几回) > 1 else 几回[0]), \
                unittest.mock.patch.object(工具, '真跑一回', 跑过.append), unittest.mock.patch.object(工具.time, 'sleep', lambda 秒: None), \
                contextlib.redirect_stdout(io.StringIO()):
            return 工具.等('abc'), 跑过

    def test_查完都过才放行(self):
        self.assertEqual(self.等(('在查', '过'), ('过', '在查'), ('过', '过')), (0, []))

    def test_有一组没过_不装(self):
        self.assertEqual(self.等(('在查', '在查'), ('在查', '没过')), (1, []))

    def test_说不准的在主线上真跑一回_只叫一回(self):
        self.assertEqual(self.等(('说不准', '过'), ('说不准', '过'), ('在查', '过'), ('过', '过')), (0, ['真窗口']))

    def test_一直没查完_到点不装(self):
        with unittest.mock.patch.object(工具, '最多等', 0):
            self.assertEqual(self.等(('在查', '过'))[0], 1)


if __name__ == '__main__':
    unittest.main()
