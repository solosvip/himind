#!/usr/bin/env python3
"""几件一起查（工具/一起查.py）的小测试：在临时仓库里真接一串分支，看哪些内容算查过、哪些照旧要查。"""

import importlib.util
import os
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

位置 = Path(__file__).resolve().parent / '一起查.py'
规格 = importlib.util.spec_from_file_location('together', str(位置))
工具 = importlib.util.module_from_spec(规格)
规格.loader.exec_module(工具)

全套 = ['规则', '网页', '应用']


class 几件一起查(unittest.TestCase):
    """main ← 一（改甲）← 二（改乙，接着一）← 三（改丙，接着二）；旁边另有一条没接进来的。"""

    def setUp(self):
        self.临时 = tempfile.TemporaryDirectory()
        self.addCleanup(self.临时.cleanup)
        根 = Path(self.临时.name)
        self.仓库 = 根 / '仓库'
        self.仓库.mkdir()
        旧在哪, 旧环境 = os.getcwd(), dict(os.environ)
        self.addCleanup(lambda: (os.chdir(旧在哪), os.environ.clear(), os.environ.update(旧环境)))
        os.environ['HIMIND_CHECKED_DIR'] = str(根 / '查过的')
        os.environ.update(GITHUB_RUN_ID='77', GITHUB_SERVER_URL='https://x', GITHUB_REPOSITORY='a/b')
        os.chdir(str(self.仓库))
        self.git('init', '-q', '-b', 'main')
        self.git('config', 'user.name', '测试')
        self.git('config', 'user.email', 'test@example.com')
        self.写('底.txt', '底')
        self.上传('main')
        for 名, 从 in (('一', 'main'), ('二', '一'), ('三', '二'), ('旁边', 'main')):
            self.git('checkout', '-q', '-b', 名, 从)
            self.写(名 + '.txt', 名)
            self.上传(名)
        self.git('checkout', '-q', '三')

    def git(self, *参数):
        return subprocess.run(('git',) + 参数, capture_output=True, text=True, check=True).stdout.strip()

    def 写(self, 文件, 字):
        Path(文件).write_text(字, encoding='utf-8')
        self.git('add', '-A')
        self.git('commit', '-q', '-m', '改 ' + 文件)

    def 上传(self, 名):
        self.git('update-ref', 'refs/remotes/origin/' + 名, 'HEAD')

    def test_没记过就照旧查(self):
        self.assertEqual(工具.查过(全套), (False, ''))

    def test_最后一条查过_前面每一条也算(self):
        self.assertEqual(sorted(工具.记下(全套)), sorted(['一', '二', '三']))
        for 名 in ('一', '二', '三'):
            self.git('checkout', '-q', 名)
            过了, 说 = 工具.查过(全套)
            self.assertTrue(过了, 名)
            self.assertIn('actions/runs/77', 说)
            self.assertEqual('接成一串' in 说, 名 != '三', 名)

    def test_没接进来的不算(self):
        工具.记下(全套)
        self.git('checkout', '-q', '旁边')
        self.assertEqual(工具.查过(全套), (False, ''))

    def test_前一条合进main以后_接上main内容没变还算(self):
        """真合并时的样子：一压成一个提交进 main，二接上新的 main（内容不变）再来查。"""
        工具.记下(全套)
        self.git('checkout', '-q', 'main')
        self.git('merge', '-q', '--squash', '一')
        self.git('commit', '-q', '-m', '一（压成一个提交）')
        self.上传('main')
        self.git('checkout', '-q', '二')
        self.git('merge', '-q', '-s', 'ours', '-m', '接上 main', 'main')
        self.assertTrue(工具.查过(全套)[0])

    def test_差一个字就照旧查(self):
        工具.记下(全套)
        self.git('checkout', '-q', '二')
        self.写('二.txt', '二改了')
        self.assertEqual(工具.查过(全套), (False, ''))

    def test_那回没跑的部分要用_照旧查(self):
        工具.记下(['规则', '网页'])
        过了, 说 = 工具.查过(['规则', '应用'])
        self.assertFalse(过了)
        self.assertIn('没跑：应用', 说)

    def test_跑过应用就算跑过外框(self):
        工具.记下(['规则', '应用'])
        self.assertTrue(工具.查过(['规则', '外框'])[0])
        工具.记下(['规则', '外框'])
        self.assertFalse(工具.查过(['规则', '应用'])[0])

    def test_记坏了当没记过(self):
        工具.记下(全套)
        (工具.放哪() / (工具.内容号() + '.json')).write_text('{', encoding='utf-8')
        self.assertEqual(工具.查过(全套), (False, ''))

    def test_放久了的扫掉(self):
        工具.记下(全套)
        旧 = 工具.放哪() / '老的.json'
        旧.write_text('{}', encoding='utf-8')
        前 = time.time() - (工具.放几天 + 1) * 86400
        os.utime(str(旧), (前, 前))
        工具.记下(全套)
        self.assertFalse(旧.exists())
        self.assertTrue(工具.查过(全套)[0])


if __name__ == '__main__':
    unittest.main()
