"""跑Swift测试：修改时间只跟内容走；留在临时文件夹里的认得出。"""
import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import 跑Swift测试 as 跑


class 跑Swift测试(unittest.TestCase):
    def test_修改时间只跟内容走(self):
        with tempfile.TemporaryDirectory() as 夹:
            仓库 = Path(夹)
            git = lambda *参数: subprocess.run(['git', '-C', 夹, '-c', 'core.hooksPath=/dev/null', '-c', 'user.name=x', '-c', 'user.email=x@x', *参数],
                                            check=True, stdout=subprocess.PIPE)
            (仓库 / 'app/Sources').mkdir(parents=True)
            甲, 乙, 外 = 仓库 / 'app/Sources/甲.swift', 仓库 / 'app/Sources/b c.swift', 仓库 / '外面.txt'
            甲.write_text('let a = 1\n'), 乙.write_text('let b = 1\n'), 外.write_text('x')
            git('init', '-q'), git('add', '.')
            现在 = 外.stat().st_mtime
            self.assertEqual(跑.还原时间(仓库), 2)
            头一回 = 甲.stat().st_mtime, 乙.stat().st_mtime
            self.assertNotEqual(*头一回, '内容不一样，时间不一样')
            self.assertLess(max(头一回), 1_300_000_000, '都在过去，比任何一次编译早')
            self.assertEqual(外.stat().st_mtime, 现在, 'app 外面的不动')
            os.utime(甲), 乙.write_text('let b = 2\n'), git('add', '.')
            跑.还原时间(仓库)
            self.assertEqual(甲.stat().st_mtime, 头一回[0], '内容没变，时间回到原来那个')
            self.assertNotEqual(乙.stat().st_mtime, 头一回[1], '内容变了，时间跟着变，编译器才会重编它')

    def test_留在临时文件夹里的认得出(self):
        with tempfile.TemporaryDirectory() as 夹, mock.patch.dict(os.environ, {'TMPDIR': 夹}):
            for 名 in ('himind-search-scale-1', 'semantic-x', 'himind-检查版-1', 'himind-后台-2', f'himind-tests-{os.getpid()}', 'himind-tests-99999999', '别人的'):
                (Path(夹) / 名).mkdir()
            self.assertEqual(跑.临时留下的(), ['himind-search-scale-1', 'himind-tests-99999999', 'semantic-x'])


if __name__ == '__main__':
    unittest.main()
