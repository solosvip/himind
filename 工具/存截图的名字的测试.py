#!/usr/bin/env python3
"""主线截图存的名字（web/checks/shotsKey.sh）的小测试：存的那边和取的那边算出来要一样。

防：合并后存截图时浏览器还没备好就算了名字，少了浏览器版本，PR 那边永远取不到，每回都重拍主线（2026-12-23 查出来的）。
用法（在仓库根目录运行）：python3 工具/存截图的名字的测试.py
工具/跑检查.py 的「规则」会跑 工具/ 里所有「…的测试.py」。要兼容 Python 3.9。
"""

import os
import re
import subprocess
import tempfile
import unittest
from pathlib import Path

仓库 = Path(__file__).resolve().parent.parent


def 算名字(*浏览器):
    with tempfile.TemporaryDirectory() as 家:
        for 哪份 in 浏览器:
            (Path(家) / '.agent-browser' / 'browsers' / 哪份).mkdir(parents=True)
        return subprocess.run(['zsh', str(仓库 / 'web/checks/shotsKey.sh'), 'HEAD'], env=dict(os.environ, HOME=家),
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT, universal_newlines=True)


class 截图存的名字(unittest.TestCase):
    def test_浏览器没备好就报错不给名字(self):
        回 = 算名字()
        self.assertNotEqual(回.returncode, 0, 回.stdout)
        self.assertIn('浏览器还没备好', 回.stdout)

    def test_浏览器换了版本名字就换(self):
        甲, 又一回, 乙 = 算名字('chrome-1.0'), 算名字('chrome-1.0'), 算名字('chrome-2.0')
        self.assertEqual(甲.returncode, 0, 甲.stdout)
        self.assertRegex(甲.stdout.strip(), r'^[0-9a-f]{16}$')
        self.assertEqual(甲.stdout, 又一回.stdout)
        self.assertNotEqual(甲.stdout, 乙.stdout)

    def test_工作流里都是先备好机器再算名字(self):
        算过 = 0
        for 哪份 in ('检查-网页.yml', '合并后备料.yml'):
            全文 = (仓库 / '.github/workflows' / 哪份).read_text(encoding='utf-8')
            for 一件活 in re.split(r'\n(?=  \w+:\n)', 全文):
                if 'shotsKey.sh' in 一件活:
                    算过 += 1
                    self.assertIn('actions/备网页机器', 一件活.split('shotsKey.sh')[0], 哪份 + ' 里算名字之前没有先备好机器')
        self.assertEqual(算过, 2, '算名字的应当是两处：PR 上取、合并后存')


if __name__ == '__main__':
    unittest.main()
