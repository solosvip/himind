#!/usr/bin/env python3
"""工具/CI/先读.py 的小测试：编译工具「只读用得到的那几段」，清单对不上时要老实说对不上，让机器改读整份。

用法（在仓库根目录运行）：python3 工具/CI先读的测试.py
工具/跑检查.py 的「规则」会跑 工具/ 里所有「…的测试.py」。要兼容 Python 3.9。
"""

import contextlib
import importlib.util
import io
import re
import tempfile
import unittest
from pathlib import Path

根 = Path(__file__).resolve().parent.parent
规格 = importlib.util.spec_from_file_location('preread', str(根 / '工具/CI/先读.py'))
工具 = importlib.util.module_from_spec(规格)
规格.loader.exec_module(工具)


class 先读(unittest.TestCase):
    def 读(self, 清单):
        with contextlib.redirect_stdout(io.StringIO()) as 印的:
            码 = 工具.读(str(清单))
        return 码, 印的.getvalue()

    def test_挨得近的几页并成一段_隔远的分开(self):
        self.assertEqual(工具.连起来([0, 1, 2, 10, 200, 201]), [(0, 11), (200, 2)])
        self.assertEqual(工具.连起来([]), [])

    def test_一段长的分几口读_一个字节不漏(self):
        口们 = 工具.分口([(0, 300), (1000, 1)])
        self.assertEqual(口们, [(0, 1 << 20), (1 << 20, 300 * 4096 - (1 << 20)), (1000 * 4096, 4096)])

    def test_清单对得上才算读好_对不上的回去读整份(self):
        """防：编译工具换了版本，照旧清单读的是不相干的几段，没人知道"""
        with tempfile.TemporaryDirectory() as 夹:
            文件, 清单 = Path(夹) / 'swift-frontend', Path(夹) / '清单.txt'
            文件.write_bytes(b'x' * 10_000)
            self.assertEqual(self.读(清单), (1, '还没有清单\n'))
            清单.write_text('%s\t10000\t0+2\n' % 文件, encoding='utf-8')
            self.assertEqual(self.读(清单)[0], 0)
            文件.write_bytes(b'x' * 10_001)
            码, 话 = self.读(清单)
            self.assertEqual(码, 1)
            self.assertIn('1 个对不上', 话)

    def test_编译工具换了版本_名字就换(self):
        with tempfile.TemporaryDirectory() as 夹:
            self.assertEqual(工具.哪一版(夹), '', '没装编译工具')
            (Path(夹) / 'bin').mkdir()
            大文件 = Path(夹) / 'bin/swift-frontend'
            大文件.write_bytes(b'x' * 100)
            旧 = 工具.哪一版(夹)
            self.assertEqual(工具.哪一版(夹), 旧)
            大文件.write_bytes(b'x' * 101)
            self.assertNotEqual(工具.哪一版(夹), 旧)

    def test_记清单的两台_普通机器和ARM各一台(self):
        """防：以后改了分几台，记清单的那台没了，换了编译工具就再也没人记"""
        文字 = (根 / '.github/workflows/合并后备料.yml').read_text(encoding='utf-8')
        记的 = re.search(r"if: matrix\.part == '([^']+)' \|\| matrix\.part == '([^']+)'", 文字).groups()
        各台 = re.search(r'\n        part: \[([^\]]+)\]', 文字)[1].split(', ')
        self.assertTrue(set(记的) <= set(各台), 记的)
        self.assertEqual([台.startswith('后台规模') for 台 in 记的], [False, True])


if __name__ == '__main__':
    unittest.main()
