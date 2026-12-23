#!/usr/bin/env python3
"""工具/CI/要不要跑.py 的小测试：在临时仓库里造一次「主线＋PR」合出来的提交，看每一组机器开不开工。"""

import importlib.util
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

位置 = Path(__file__).resolve().parent / 'CI' / '要不要跑.py'
规格 = importlib.util.spec_from_file_location('needed', str(位置))
工具 = importlib.util.module_from_spec(规格)
规格.loader.exec_module(工具)


class 要不要跑(unittest.TestCase):
    def 一个PR(self, *改了哪些文件):
        """PR 的那一版是 GitHub 合出来的：第一个上一层是主线，第二个是这个 PR。"""
        临时 = tempfile.TemporaryDirectory()
        self.addCleanup(临时.cleanup)
        self.addCleanup(os.chdir, os.getcwd())
        os.chdir(临时.name)

        def git(*参数):
            subprocess.run(('git', '-c', 'user.name=测', '-c', 'user.email=t@example.com') + 参数, capture_output=True, check=True)
        git('init', '-q', '-b', 'main')
        git('commit', '-q', '--allow-empty', '-m', '主线')
        git('switch', '-q', '-c', 'pr')
        for 文件 in 改了哪些文件:
            Path(文件).parent.mkdir(parents=True, exist_ok=True)
            Path(文件).write_text('x', encoding='utf-8')
        git('add', '-A')
        git('commit', '-q', '--allow-empty', '-m', '改')
        git('switch', '-q', 'main')
        git('merge', '-q', '--no-ff', '-m', '合', 'pr')

    def 开工的(self, 描述=''):
        部分, _ = 工具.要跑的部分('pull_request', 描述)
        return [组 for 组 in 工具.组 if 工具.这一组(组, 部分)]

    def test_只改工单文档的只跑规则(self):
        self.一个PR('docs/adr/0001-x.md')
        self.assertEqual(self.开工的(), ['规则'])

    def test_描述里单独一行全跑就都开工(self):
        self.一个PR('docs/adr/0001-x.md')
        self.assertEqual(self.开工的('做了什么\n全跑\n'), list(工具.组))

    def test_清单里没写到的文件全跑(self):
        """防：新开一个文件夹、清单里忘了写，悄悄少跑"""
        self.一个PR('从来没见过的/东西.x')
        self.assertEqual(self.开工的(), list(工具.组))

    def test_比不出来就全跑(self):
        """防：取代码时没带上一层，git 报错，当成什么都没改"""
        临时 = tempfile.TemporaryDirectory()
        self.addCleanup(临时.cleanup)
        self.addCleanup(os.chdir, os.getcwd())
        os.chdir(临时.name)
        self.assertEqual(self.开工的(), list(工具.组))

    def test_不是PR的全跑(self):
        self.assertEqual(工具.要跑的部分('push', '')[0], 工具.挑检查().全部)

    def test_组里写的都是认得的部分_每一部分都有机器跑(self):
        """防：按改动挑检查.py 里多了一部分，工作流里却没有机器跑它"""
        挑 = 工具.挑检查()
        写了的 = {p for 几部分 in 工具.组.values() for p in 几部分}
        self.assertLessEqual(set(挑.全部) - {挑.等苹果}, 写了的)   # 「等苹果机器」不是哪一部分检查
        self.assertLessEqual(写了的, set(工具.挑检查().认得))


if __name__ == '__main__':
    unittest.main()
