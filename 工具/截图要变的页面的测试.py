#!/usr/bin/env python3
"""工具/截图要变的页面.py 的小测试：PR 描述里那一行写了哪几页。

用法（在仓库根目录运行）：python3 工具/截图要变的页面的测试.py
工具/跑检查.sh 的「规则」和「快」会跑 工具/ 里所有「…的测试.py」。要兼容 Python 3.9。
"""

import sys
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from 截图要变的页面 import 要变的页面  # noqa: E402


class 读那一行(unittest.TestCase):
    def test_几页用顿号逗号空格隔开(self):
        self.assertEqual(要变的页面("做了什么\n\n截图要变的页面：窗口-废纸篓、设计规范页, 窗口-列表"), ["窗口-废纸篓", "设计规范页", "窗口-列表"])

    def test_括号里的说明不算页面名(self):
        # 防：PR #217 那样括号里有逗号，说明被拆成页面名，真要变的那一页认不出
        self.assertEqual(要变的页面("截图要变的页面：窗口-搜索全部来源（详情开着，里面搜到的「的」垫淡黄；只多了黄底）"), ["窗口-搜索全部来源"])
        self.assertEqual(要变的页面("截图要变的页面：窗口-列表 (多一行小字, 灰色)、窗口-详情"), ["窗口-列表", "窗口-详情"])

    def test_写无是一页都不变(self):
        self.assertEqual(要变的页面("截图要变的页面：无"), [])

    def test_没写这一行是None(self):
        self.assertIsNone(要变的页面("做了什么\n需要你测"))

    def test_列表项和加粗也认得(self):
        self.assertEqual(要变的页面("- **截图要变的页面**：`窗口-详情`"), ["窗口-详情"])


if __name__ == "__main__":
    unittest.main()
