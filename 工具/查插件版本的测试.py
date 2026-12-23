#!/usr/bin/env python3
"""工具/查插件版本.py 的小测试：插件的文件改了、manifest 的 version 没变大要拦住；变大了、只改检查、main 上没有插件的放过。

用法（在仓库根目录运行）：python3 工具/查插件版本的测试.py
工具/跑检查.sh 的「规则」和「快」会跑 工具/ 里所有「…的测试.py」。要兼容 Python 3.9（CI 虚拟机里是 3.9）。
"""

import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import 查插件版本  # noqa: E402


def 清单(version):
    return json.dumps({'manifest_version': 3, 'name': 'himind 保存一切', 'version': version}, ensure_ascii=False)


class 核对(unittest.TestCase):
    def test_改了文件版本没变大要拦(self):
        问题 = 查插件版本.核对(['浏览器插件/后台.js'], 清单('0.4.5'), 清单('0.4.5'))
        self.assertTrue(问题, '防：插件改了版本号没变，Chrome 里的插件一直跑旧的')
        self.assertIn('浏览器插件/后台.js', 问题[0])
        self.assertIn('0.4.5', 问题[0])
        self.assertTrue(查插件版本.核对(['浏览器插件/后台.js'], 清单('0.4.5'), 清单('0.4.4')), '防：版本号改小了也放过')

    def test_版本变大放过(self):
        self.assertEqual(查插件版本.核对(['浏览器插件/后台.js', 浏览器清单()], 清单('0.4.5'), 清单('0.4.6')), [])
        self.assertEqual(查插件版本.核对(['浏览器插件/后台.js'], 清单('0.4.9'), 清单('0.4.10')), [], '防：按字比，0.4.10 被当成比 0.4.9 小')
        self.assertEqual(查插件版本.核对(['浏览器插件/后台.js'], 清单('0.4'), 清单('0.4.1')), [])

    def test_只改清单别的地方也要变大(self):
        self.assertTrue(查插件版本.核对([浏览器清单()], 清单('0.4.5'), 清单('0.4.5')), '防：加了权限没升版本，插件不重新加载就用不上')

    def test_不算的放过(self):
        self.assertEqual(查插件版本.核对(['浏览器插件/检查/单元测试.mjs'], 清单('0.4.5'), 清单('0.4.5')), [], '插件的检查不打进应用')
        self.assertEqual(查插件版本.核对(['web/src/a.ts', '版本管理.md'], 清单('0.4.5'), 清单('0.4.5')), [])
        self.assertEqual(查插件版本.核对([], 清单('0.4.5'), 清单('0.4.5')), [])
        self.assertEqual(查插件版本.核对(['浏览器插件/后台.js'], None, 清单('0.1')), [], 'main 上原来没有插件：新建的不查')

    def test_清单坏了要拦(self):
        self.assertTrue(查插件版本.核对(['浏览器插件/后台.js'], 清单('0.4.5'), None))
        self.assertTrue(查插件版本.核对(['浏览器插件/后台.js'], 清单('0.4.5'), '{'))
        self.assertTrue(查插件版本.核对(['浏览器插件/后台.js'], 清单('0.4.5'), 清单('v0.4.6')))
        self.assertTrue(查插件版本.核对(['浏览器插件/后台.js'], 清单('0.4.5'), 清单('1.2.3.4.5')))


def 浏览器清单():
    return '浏览器插件/manifest.json'


class 读git(unittest.TestCase):
    """在临时仓库里真提交一回：提交时看暂存的，--all 和 origin/main 比，连同还没 git add 的新文件。"""

    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.root = Path(self.dir.name)
        self.git('init', '-q', '-b', 'main')
        self.git('config', 'user.email', 'check@example.com')
        self.git('config', 'user.name', 'check')
        self.write('浏览器插件/manifest.json', 清单('0.4.5'))
        self.write('浏览器插件/后台.js', '// 后台\n')
        self.git('add', '-A')
        self.git('commit', '-q', '-m', '第一版')
        self.git('update-ref', 'refs/remotes/origin/main', 'HEAD')

    def tearDown(self):
        self.dir.cleanup()

    def git(self, *args):
        env = dict(os.environ, GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM='1')
        subprocess.run(('git',) + args, cwd=str(self.root), check=True, env=env, stdout=subprocess.DEVNULL)

    def write(self, path, text):
        p = self.root / path
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text, encoding='utf-8')

    def test_提交时看暂存的(self):
        self.write('浏览器插件/后台.js', '// 改了\n')
        self.git('add', '-A')
        self.assertTrue(查插件版本.查(self.root, False))
        self.write('浏览器插件/manifest.json', 清单('0.4.6'))
        self.assertTrue(查插件版本.查(self.root, False), '防：版本只在硬盘上改了、没 git add，提交的还是旧版本')
        self.git('add', '-A')
        self.assertEqual(查插件版本.查(self.root, False), [])

    def test_全量和分叉点比_新文件也算(self):
        self.assertEqual(查插件版本.查(self.root, True), [])
        self.write('浏览器插件/平台/新来源.js', '// 还没 git add\n')
        self.assertTrue(查插件版本.查(self.root, True), '防：本机自测时新加的插件文件看不见，提交时才拦')
        self.write('浏览器插件/manifest.json', 清单('0.4.6'))
        self.assertEqual(查插件版本.查(self.root, True), [])


if __name__ == '__main__':
    unittest.main(verbosity=1)
