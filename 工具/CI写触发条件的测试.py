#!/usr/bin/env python3
"""工具/CI/写触发条件.py 的小测试：GitHub 照每份工作流开头的 paths 开的，和 工具/按改动挑检查.txt 挑的是不是同一回事。
GitHub 怎么读 paths，照 写触发条件.py 里的「会开」；它和真的 GitHub 一样，2026-12-23 一次改一个文件推了 12 回，逐个对过。"""

import importlib.util
import re
import subprocess
import sys
import unittest
from pathlib import Path

这里 = Path(__file__).resolve().parent


def 取(名字):
    规格 = importlib.util.spec_from_file_location('工具_' + 名字, str(这里 / 'CI' / (名字 + '.py')))
    模块 = importlib.util.module_from_spec(规格)
    规格.loader.exec_module(模块)
    return 模块


工具, 要不要跑 = 取('写触发条件'), 取('要不要跑')
挑 = 要不要跑.挑检查()
规则 = 挑.读清单(挑.清单.read_text(encoding='utf-8'))
# 仓库里现有的每一个文件，加上几个没见过的、每一行清单里再各编一个
现有 = subprocess.run(['git', '-c', 'core.quotePath=false', 'ls-files'], cwd=这里.parent, capture_output=True, text=True, check=True).stdout.splitlines()
编的 = ['从来没见过的/东西.x', '没见过.x', '.scratch/甲/没见过.md', 'web/src/没/见过.test.ts', 'web/没见过.md', '工具/没/见过的测试.py'] + [
    位置 + '没见过.x' if 位置.endswith('/') else 位置.replace('*', '没见过') for 位置, _ in 规则]

每回都开 = {'全部检查', '规则'}   # 这两份在 检查.yml 里，不看改了哪些文件


class 写触发条件(unittest.TestCase):
    def test_每份工作流开头那段是照清单新写的(self):
        """防：改了清单忘了重写，GitHub 照旧的开，该跑的悄悄没跑"""
        做 = subprocess.run([sys.executable, '-B', str(这里 / 'CI' / '写触发条件.py'), '查'], capture_output=True, text=True)
        self.assertEqual(做.returncode, 0, 做.stderr)

    def test_改哪个文件开哪几组_和清单挑的一样(self):
        for 组, 几部分 in 要不要跑.组.items():
            if 组 in 每回都开:
                continue
            行们 = 工具.触发条件(规则, 几部分)
            for 文件 in 现有 + 编的:
                该 = bool(要不要跑.这一组(组, 挑.挑(规则, [文件])[0]))
                self.assertEqual(工具.会开(行们, [文件]), 该, '%s ← %s' % (组, 文件))

    def test_每一组都有一份工作流管着_一份工作流里的几组要跑的时候都一样(self):
        """防：新加一组忘了写工作流；两组要跑的时候不一样却塞进同一份，用不着的那组白开"""
        管 = {}
        for 份 in sorted(工具.工作流.glob('检查*.yml')):
            for 组 in 工具.哪几组(份.read_text(encoding='utf-8')):
                管.setdefault(组, []).append(份.name)
        self.assertEqual(set(管), set(要不要跑.组) | 每回都开)
        self.assertEqual({组: 份们 for 组, 份们 in 管.items() if len(份们) > 1}, {})
        for 名 in {份们[0] for 组, 份们 in 管.items() if 组 not in 每回都开}:
            self.assertEqual(len({tuple(要不要跑.组[组]) for 组, 份们 in 管.items() if 份们[0] == 名}), 1, 名)

    def test_清单里写了GitHub另有用处的记号_当场报错(self):
        for 位置 in ('app/[甲].swift', 'web/a+b.ts', '!web/', 'web/**/a.ts'):
            with self.assertRaises(ValueError):
                工具.换写法(位置)

    def test_说了等于没说的不写(self):
        简 = 工具.触发条件([('工具/甲.py', ['规则']), ('工具/乙.py', ['全跑']), ('工具/', ['全跑']), ('docs/', ['规则'])], ['网页'])
        self.assertEqual(简, ['**', '!docs/**', '!工具/甲.py'])

    def test_那段记号都在(self):
        """防：手改时把上下两行记号删了，从此再也不重写"""
        for 份 in 工具.工作流.glob('检查-*.yml'):
            文字 = 份.read_text(encoding='utf-8')
            self.assertEqual((文字.count(工具.从), 文字.count(工具.到)), (1, 1), 份.name)
            self.assertRegex(文字, re.compile(r"^  push:\n    branches: \['try/全套\*\*'\]$", re.M), 份.name + ' 不会跟着整套试跑')


if __name__ == '__main__':
    unittest.main()
