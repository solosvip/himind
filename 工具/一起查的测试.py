#!/usr/bin/env python3
"""几件一起查（工具/一起查.py）的小测试：在临时仓库里真接一串分支，看哪些内容算查过、哪些照旧要查。"""

import importlib.util
import os
import shutil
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

    @classmethod
    def setUpClass(类):
        """仓库只建一次，每条测试拷一份：建一次要跑二十来个 git，每条都建的话电脑忙时要半分钟，提交前每回都要等它。"""
        类.底 = tempfile.TemporaryDirectory()
        类.addClassCleanup(类.底.cleanup)
        库 = Path(类.底.name) / '仓库'
        库.mkdir()

        def git(*参数):
            subprocess.run(('git', '-C', str(库)) + 参数, capture_output=True, check=True)

        def 写(名, 从):
            if 从:
                git('checkout', '-q', '-b', 名, 从)
            (库 / (名 + '.txt')).write_text(名, encoding='utf-8')
            git('add', '-A')
            git('commit', '-q', '-m', '改 ' + 名)
            git('update-ref', 'refs/remotes/origin/' + 名, 'HEAD')

        git('init', '-q', '-b', 'main')
        git('config', 'user.name', '测试')
        git('config', 'user.email', 'test@example.com')
        写('main', None)
        for 名, 从 in (('一', 'main'), ('二', '一'), ('三', '二'), ('旁边', 'main')):
            写(名, 从)
        git('checkout', '-q', '三')

    def setUp(self):
        临时 = tempfile.TemporaryDirectory()
        self.addCleanup(临时.cleanup)
        旧在哪, 旧环境 = os.getcwd(), dict(os.environ)
        self.addCleanup(lambda: (os.chdir(旧在哪), os.environ.clear(), os.environ.update(旧环境)))
        os.environ['HIMIND_CHECKED_DIR'] = str(Path(临时.name) / '查过的')
        os.environ.update(GITHUB_RUN_ID='77', GITHUB_SERVER_URL='https://x', GITHUB_REPOSITORY='a/b')
        shutil.copytree(str(Path(self.底.name) / '仓库'), str(Path(临时.name) / '仓库'))
        os.chdir(str(Path(临时.name) / '仓库'))

    def git(self, *参数):
        return subprocess.run(('git',) + 参数, capture_output=True, text=True, check=True).stdout.strip()

    def 写(self, 文件, 字):
        Path(文件).write_text(字, encoding='utf-8')
        self.git('add', '-A')
        self.git('commit', '-q', '-m', '改 ' + 文件)

    def 上传(self, 名):
        self.git('update-ref', 'refs/remotes/origin/' + 名, 'HEAD')

    def 全过(self):
        return 工具.记下(全套, 全套)

    def 只跑规则(self, 要跑=全套):
        return 工具.还要跑(要跑)[0] == ['规则']

    def test_没记过就照旧查(self):
        self.assertEqual(工具.还要跑(全套), (全套, ''))

    def test_最后一条查过_前面每一条也算(self):
        差, 分支们 = self.全过()
        self.assertEqual((差, sorted(分支们)), ([], sorted(['一', '二', '三'])))
        for 名 in ('一', '二', '三'):
            self.git('checkout', '-q', 名)
            剩, 说 = 工具.还要跑(全套)
            self.assertEqual(剩, ['规则'], 名)
            self.assertIn('actions/runs/77', 说)
            self.assertEqual('接成一串' in 说, 名 != '三', 名)

    def test_没接进来的不算(self):
        self.全过()
        self.git('checkout', '-q', '旁边')
        self.assertEqual(工具.还要跑(全套), (全套, ''))

    def test_前一条合进main以后_接上main内容没变还算(self):
        """真合并时的样子：一压成一个提交进 main，二接上新的 main（内容不变）再来查。"""
        self.全过()
        self.git('checkout', '-q', 'main')
        self.git('merge', '-q', '--squash', '一')
        self.git('commit', '-q', '-m', '一（压成一个提交）')
        self.上传('main')
        self.git('checkout', '-q', '二')
        self.git('merge', '-q', '-s', 'ours', '-m', '接上 main', 'main')
        self.assertTrue(self.只跑规则())

    def test_差一个字就照旧查(self):
        self.全过()
        self.git('checkout', '-q', '二')
        self.写('二.txt', '二改了')
        self.assertEqual(工具.还要跑(全套), (全套, ''))

    def test_没全过的_原样重跑只跑剩下的_剩下的过了才算全过(self):
        差, 分支们 = 工具.记下(全套, ['规则', '网页'])
        self.assertEqual((差, 分支们), (['应用'], []))
        剩, 说 = 工具.还要跑(全套)
        self.assertEqual(剩, ['规则', '应用'])
        self.assertIn('不再跑第二遍：网页', 说)
        self.git('checkout', '-q', '二')
        self.assertEqual(工具.还要跑(全套), (全套, ''), '没全过的，接在里面的分支不能算')
        self.git('checkout', '-q', '三')
        差, 分支们 = 工具.记下(全套, ['规则', '应用'])
        self.assertEqual((差, sorted(分支们)), ([], sorted(['一', '二', '三'])))
        self.git('checkout', '-q', '二')
        self.assertTrue(self.只跑规则())

    def test_一部分都没过_照旧整个查(self):
        工具.记下(全套, ['规则'])
        self.assertEqual(工具.还要跑(全套), (全套, ''))

    def test_跑过应用就算跑过外框_反过来不算(self):
        工具.记下(['规则', '外框'], ['规则', '外框'])
        self.assertEqual(工具.还要跑(['规则', '应用'])[0], ['规则', '应用'])
        工具.记下(['规则', '应用'], ['规则', '应用'])
        self.assertTrue(self.只跑规则(['规则', '外框']))

    def test_后台规模没过_连造数据的那一半一起重跑(self):
        工具.记下(['规则', '后台规模', '规模准备'], ['规则', '规模准备'])
        self.assertEqual(工具.还要跑(['规则', '后台规模', '规模准备'])[0], ['规则', '后台规模', '规模准备'])

    def test_记坏了当没记过(self):
        self.全过()
        for 坏 in ('{', '[]', '{"跑过": 3}'):
            (工具.放哪() / (工具.内容号() + '.json')).write_text(坏, encoding='utf-8')
            self.assertEqual(工具.还要跑(全套), (全套, ''), 坏)

    def test_放久了的扫掉(self):
        self.全过()
        旧 = 工具.放哪() / '老的.json'
        旧.write_text('{}', encoding='utf-8')
        前 = time.time() - (工具.放几天 + 1) * 86400
        os.utime(str(旧), (前, 前))
        self.全过()
        self.assertFalse(旧.exists())
        self.assertTrue(self.只跑规则())


if __name__ == '__main__':
    unittest.main()
