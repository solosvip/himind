"""扫旧临时：空的老的删掉，新的、有东西的、别的名字、指到别处的都不碰；检查留下的现场整个删。"""
import os
import sys
import tempfile
import time
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import 扫旧临时 as 工具  # noqa: E402

两天前 = time.time() - 2 * 工具.一天


class 扫旧临时测试(unittest.TestCase):
    def setUp(self):
        放 = tempfile.TemporaryDirectory()
        self.addCleanup(放.cleanup)
        self.个人, self.公用 = Path(放.name) / '个人', Path(放.name) / '公用'
        self.个人.mkdir()
        self.公用.mkdir()

    def 建(self, 哪里, 名字, 里面=None, 老=True):
        一个 = 哪里 / 名字
        一个.mkdir()
        if 里面:
            (一个 / 里面).write_text('编的')
        if 老:
            os.utime(一个, (两天前, 两天前))

    def 扫完还在(self, 哪里):
        工具.扫一遍(self.个人, self.公用)
        return {一个.name for 一个 in 哪里.iterdir()}

    def test_编译留下的_只删空的老的(self):
        self.建(self.个人, 'TemporaryDirectory.aB3xYz')
        self.建(self.个人, 'TemporaryDirectory.Now123', 老=False)
        self.建(self.个人, 'TemporaryDirectory.Has456', '.keep-directory')
        self.建(self.个人, 'TemporaryDirectory.太长了吧')
        self.建(self.个人, 'TemporaryDirectory.toolong7')
        self.建(self.个人, '别人的文件夹')
        self.assertEqual(self.扫完还在(self.个人), {
            'TemporaryDirectory.Now123', 'TemporaryDirectory.Has456', 'TemporaryDirectory.太长了吧',
            'TemporaryDirectory.toolong7', '别人的文件夹'})

    def test_检查留下的现场_老的整个删(self):
        for 哪种 in ('run', 'web', 'plugin', 'e2e'):
            self.建(self.公用, f'himind-{哪种}-check.aB3xYz', '记录.txt')
        self.建(self.公用, 'himind-web-check.Now123', '记录.txt', 老=False)
        self.建(self.公用, 'himind-shots', '图.png')
        self.建(self.公用, 'other-web-check.aB3xYz', '记录.txt')
        self.assertEqual(self.扫完还在(self.公用), {'himind-web-check.Now123', 'himind-shots', 'other-web-check.aB3xYz'})

    def test_指到别处的不跟过去(self):
        self.建(self.个人, '真东西', '重要.txt')
        for 哪里, 名字 in ((self.个人, 'TemporaryDirectory.Link12'), (self.公用, 'himind-web-check.Link12')):
            os.symlink(self.个人 / '真东西', 哪里 / 名字)
            os.utime(哪里 / 名字, (两天前, 两天前), follow_symlinks=False)
        self.assertIn('himind-web-check.Link12', self.扫完还在(self.公用))
        self.assertTrue((self.个人 / '真东西' / '重要.txt').exists())


if __name__ == '__main__':
    unittest.main()
