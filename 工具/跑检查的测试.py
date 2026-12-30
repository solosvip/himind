#!/usr/bin/env python3
"""检查入口（工具/跑检查.py）的小测试：没过的、偶发的都挂到检查页上，哪一样没过算哪一样，份数写错当场说。"""

import contextlib
import importlib.util
import io
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

位置 = Path(__file__).resolve().parent / '跑检查.py'
规格 = importlib.util.spec_from_file_location('entry', str(位置))
工具 = importlib.util.module_from_spec(规格)
规格.loader.exec_module(工具)


def 印(字, 码=0):
    return [sys.executable, '-c', 'import sys; print(%r); sys.exit(%d)' % (字, 码)]


class 跑检查(unittest.TestCase):
    def 跑(self, *要跑的, 在GitHub上='true'):
        出 = io.StringIO()
        with patch.dict(os.environ, {'GITHUB_ACTIONS': 在GitHub上}), contextlib.redirect_stdout(出):
            没过 = 工具.跑一份(list(要跑的), dict(os.environ))
        return 没过, 出.getvalue()

    def test_一样没过_别的照跑_没过的那段挂到检查页(self):
        没过, 出 = self.跑(('甲', 印('甲的话\n第二行 100%', 1)), ('乙', 印('乙的话')))
        self.assertEqual(没过, ['甲'])
        self.assertIn('::error title=甲 没过::甲的话%0A第二行 100%25', 出)
        self.assertIn('乙 ', 出)
        self.assertIn('━━ 没通过：甲', 出)

    def test_没过的那行离末尾很远_也挂得出来(self):
        """防：几百行 ✓ 把那一行 ✗ 挤出去，检查页上看不出是哪条"""
        出 = 工具.要紧的('✗ 就是这条没过\n' + '✓ 过了的一条\n' * 1000)
        self.assertTrue(出.startswith('✗ 就是这条没过\n……\n'))
        self.assertLess(len(出), 6000)

    def test_再跑一回过了的_挂偶发提醒_不算没过(self):
        """防：偶发没人知道，攒着攒着哪天成片没过"""
        没过, 出 = self.跑(('网页', 印('⚠ 偶发：网页（notes）第一回没过，单独再跑一回过了')))
        self.assertEqual(没过, [])
        self.assertIn('::warning title=偶发没过::网页（notes）第一回没过，单独再跑一回过了', 出)

    def test_脚本停在半路_回的是没事_也算没过(self):
        """防：少给一个参数，zsh 丢下后半段还回 0，十几条没查却一直是绿的（v0.4.895 到 v0.4.921）"""
        没过, 出 = self.跑(('全链路', 印('✓ 头一条\nsay:1: 2: parameter not set\n')))
        self.assertEqual(没过, ['全链路'])
        self.assertIn('✗ 全链路 的脚本停在半路，后面的都没查：say:1: 2: parameter not set', 出)

    def test_一次就过的才留话说能沿用(self):
        """防：重跑才过、量不准的也记成过了，下回不跑，那条毛病再也露不了面"""
        for 几样, 要 in (([('甲', 印('甲'))], 'clean=yes\n'),
                       ([('甲', 印('甲')), ('乙', 印('乙', 1))], ''),
                       ([('甲', 印('⚠ 偶发：甲第一回没过'))], ''),
                       ([('甲', 印('::warning title=量不准::这台机器慢'))], '')):
            with tempfile.TemporaryDirectory() as 夹:
                文件 = Path(夹) / '出'
                文件.touch()
                with patch.dict(os.environ, {'GITHUB_OUTPUT': str(文件)}):
                    self.跑(*几样)
                self.assertEqual(文件.read_text(encoding='utf-8'), 要, 几样)

    def test_不在GitHub上不印那几行记号(self):
        self.assertNotIn('::error', self.跑(('甲', 印('甲', 1)), 在GitHub上='')[1])

    def test_份数写错当场说(self):
        """防：写漏了第几份，几十台机器各跑了一整套"""
        for 参数 in (['网页'], ['网页', '3'], ['网页', '0/12'], ['后台', ''], ['规则', '1/2'], ['规则', '多写的'], ['没有这一组'], []):
            with self.subTest(参数=参数), self.assertRaises(SystemExit):
                工具.main(参数)

    def test_闷头算的几样_没动静的时限放宽(self):
        """防：造一百万条、造 90 份历史版本好几分钟不印字，被当成卡住停掉，搬到 GitHub 以后一回都没跑完过（2026-12-23）。"""
        for 名, 份 in (('百万条', '1/2'), ('备份快慢', '1/2'), ('备份快慢', '2/2')):
            self.assertGreaterEqual(int(工具.各组[名](份)[1]['HIMIND_STALL_SECONDS']), 1800, f'{名} {份}')

    def test_第几份带进环境里(self):
        with patch.object(工具, '跑一份', return_value=[]) as 跑:
            self.assertEqual(工具.main(['网页', '3/24']), 0)
            self.assertEqual(跑.call_args[0][1]['HIMIND_WEB_SHARE'], '3/24')
            for 组, 份, 该跑 in (('后台', '2/7', ['跑', '2/7']), ('后台规模', '2/3', ['跑', '规模', '2/3'])):
                self.assertEqual(工具.main([组, 份]), 0)
                self.assertEqual(跑.call_args[0][0][0][1][-len(该跑) - 1:], ['工具/跑Swift测试.py', *该跑])
            self.assertEqual(工具.main(['截图', '2/3']), 0)
            self.assertEqual(跑.call_args[0][1]['HIMIND_SHOTS_PART'], '2/3')
            self.assertNotIn('HIMIND_SHOTS_ONLY_KEEP', 跑.call_args[0][1])
            self.assertEqual(工具.main(['真窗口', '1/2']), 0)
            self.assertEqual(跑.call_args[0][0][0][1][-1], '1/2')

    def test_主线截图_拍全部的页_只存不比(self):
        """防：合并以后只存了一部分，或者拿主线和它自己比、一页都没拍"""
        with patch.object(工具, '跑一份', return_value=[]) as 跑:
            self.assertEqual(工具.main(['主线截图']), 0)
        环境 = 跑.call_args[0][1]
        self.assertEqual([环境[名] for 名 in ('HIMIND_SHOTS_PART', 'HIMIND_SHOTS_ONLY_KEEP', 'HIMIND_BASE')], ['1/1', '1', 'HEAD'])


if __name__ == '__main__':
    unittest.main()
