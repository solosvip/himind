#!/usr/bin/env python3
"""插件检查第一回没过、再跑一回（浏览器插件/检查/几份同时跑.sh）：真毛病不许当成偶发放过去。

拿真的 几份同时跑.sh，旁边放一个假的 跑检查.sh：照台子里的记号让单元测试没过、让某一段没过一回，记下每回让不让它跑单元测试。

用法（在仓库根目录运行）：python3 工具/插件再跑一回的测试.py
工具/跑检查.py 的「规则」会跑 工具/ 里所有「…的测试.py」。要兼容 Python 3.9（苹果系统自带的是 3.9）。
"""

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

真脚本 = Path(__file__).resolve().parent.parent / '浏览器插件' / '检查' / '几份同时跑.sh'

假的跑检查 = r'''#!/bin/zsh
here=${0:A:h}
lane=${AGENT_BROWSER_SESSION##*-}
print -r -- "$HIMIND_PLUGIN_UNITS" >>$here/跑过-$lane
if [[ $HIMIND_PLUGIN_UNITS == yes ]]; then
  [[ -e $here/单元测试坏了 ]] && { print -r -- "✗ 单元测试没过：编的一条"; exit 1; }
  print -r -- "✓ 单元测试：9 组全过（编的）"
fi
[[ -e $here/坏一回-$lane ]] && { mv $here/坏一回-$lane $here/坏过了-$lane; print -r -- "✗ 编的一段没过"; exit 1; }
[[ -e $here/一直坏-$lane ]] && { print -r -- "✗ 编的一段没过"; exit 1; }
print -r -- "✓ 编的一段"
'''


class 再跑一回(unittest.TestCase):
    def setUp(self):
        目录 = tempfile.TemporaryDirectory()  # Mac 自带的 python3 是 3.9，没有 enterContext
        self.addCleanup(目录.cleanup)
        self.台子 = Path(目录.name)
        shutil.copy(str(真脚本), str(self.台子 / 真脚本.name))
        (self.台子 / '跑检查.sh').write_text(假的跑检查, encoding='utf-8')

    def 跑(self, *记号, 第几台='1/1'):
        """放上几个记号，两个浏览器跑一遍。回（退出码, 输出）"""
        for 名 in 记号:
            (self.台子 / 名).touch()
        环境 = {键: 值 for 键, 值 in os.environ.items() if not 键.startswith('HIMIND_PLUGIN_')}
        环境.update(HIMIND_PLUGIN_LANES='2', HIMIND_PLUGIN_SHARE=第几台)
        结果 = subprocess.run(['zsh', str(self.台子 / 真脚本.name), '假后台'], capture_output=True, text=True, timeout=60, env=环境)
        return 结果.returncode, 结果.stdout + 结果.stderr

    def 让跑单元测试吗(self, 第几个):
        return (self.台子 / ('跑过-%d' % 第几个)).read_text(encoding='utf-8').split()

    def test_单元测试一直没过_不当偶发放过(self):
        # 防：再跑一回时不带单元测试，没过的那样没人再查，别的都过，整份算过（2026-12-24 #90 的试跑）
        码, 输出 = self.跑('单元测试坏了')
        self.assertNotEqual(码, 0, 输出)
        self.assertNotIn('⚠ 偶发', 输出)
        self.assertIn('✗ 单元测试没过：编的一条', 输出)
        self.assertEqual(self.让跑单元测试吗(1), ['yes', 'yes'])

    def test_一段第一回没过_再跑过了算偶发_说得出是哪条_过了的单元测试不重来(self):
        码, 输出 = self.跑('坏一回-1')
        self.assertEqual(码, 0, 输出)
        self.assertIn('⚠ 偶发：插件「✗ 编的一段没过」第一回没过，再跑一回过了', 输出)
        self.assertEqual(self.让跑单元测试吗(1), ['yes', 'no'])

    def test_一段两回都没过_整份没过(self):
        码, 输出 = self.跑('一直坏-2')
        self.assertNotEqual(码, 0, 输出)
        self.assertNotIn('⚠ 偶发', 输出)
        self.assertEqual(self.让跑单元测试吗(2), ['no', 'no'])

    def test_都过了_单元测试只由第一台的第一个浏览器跑一遍(self):
        码, 输出 = self.跑()
        self.assertEqual(码, 0, 输出)
        self.assertEqual([self.让跑单元测试吗(1), self.让跑单元测试吗(2)], [['yes'], ['no']])

    def test_第二台不跑单元测试(self):
        码, 输出 = self.跑(第几台='2/2')
        self.assertEqual(码, 0, 输出)
        self.assertEqual([self.让跑单元测试吗(1), self.让跑单元测试吗(2)], [['no'], ['no']])


if __name__ == '__main__':
    unittest.main()
