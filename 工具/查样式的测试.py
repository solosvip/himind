#!/usr/bin/env python3
"""工具/查样式.py 的小测试：样式里写死的值该拦的拦住、不该拦的放过。

用法（在仓库根目录运行）：python3 工具/查样式的测试.py
工具/跑检查.sh 的「规则」和「快」都会跑它。要兼容 Python 3.9（CI 虚拟机里是 3.9）。
"""

import sys
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import 查样式  # noqa: E402
import 生成令牌  # noqa: E402

档 = [2, 4, 6, 8, 12, 16, 20, 24, 32, 48]


def css种类(text):
    return [种类 for _偏移, 种类, _说明 in 查样式.查css(text, 档)]


def js种类(text):
    return [种类 for _偏移, 种类, _说明 in 查样式.查js(text, 档)]


def 查一份(path, text):
    """把一份文件交给对外的 查()，返回问题列表（空列表就是放过）。"""
    提醒 = []
    return 查样式.查([path], lambda p: text, 档, '测试用的档', 提醒)


class CSS(unittest.TestCase):
    def test_写死的颜色拦住(self):
        # 防：颜色绕过令牌直接写，改 DESIGN.md 时这里不跟着变
        self.assertEqual(css种类('.a { color: #123456; }'), ['颜色'])
        self.assertEqual(css种类('.a { background: rgba(0, 0, 0, .5); }'), ['颜色'])
        self.assertEqual(css种类('.a { color: oklch(70% .1 200); }'), ['颜色'])

    def test_令牌变量放过(self):
        # 防：正常引用令牌被误拦
        self.assertEqual(css种类('.a { color: var(--c-text); padding: var(--sp-4); font: var(--type-body); }'), [])

    def test_写死的字号拦住(self):
        self.assertEqual(css种类('.a { font-size: 13px; }'), ['字号'])
        self.assertEqual(css种类('.a { font: 600 15px/1.2 var(--f); }'), ['字号'])

    def test_间距只许用档(self):
        # 防：间距用了档外的数，全应用的节奏乱掉
        self.assertEqual(css种类('.a { padding: 13px 12px; }'), ['间距'])
        self.assertEqual(css种类('.a { margin: 0 8px; gap: 16px; }'), [])

    def test_半像素细线拦住(self):
        # 防：用 .5px 的高、边框画细线，有的位置画不出来、有的画成两倍粗
        self.assertEqual(css种类('.a { height: .5px; }'), ['细线'])
        self.assertEqual(css种类('.a { border-top: .5px solid var(--c-hairline); }'), ['细线'])
        self.assertEqual(css种类('.a { box-shadow: inset 0 .5px 0 var(--c-hairline); }'), [])

    def test_注释里的不算(self):
        self.assertEqual(css种类('/* 原来是 #123456、13px */ .a { color: var(--c-text); }'), [])


class JS(unittest.TestCase):
    def test_字符串里的颜色拦住(self):
        self.assertEqual(js种类("const a = '#abcdef';"), ['颜色'])
        self.assertEqual(js种类('const b = `x ${y} rgb(1,2,3)`;'), ['颜色'])

    def test_注释和正则里的不算(self):
        # 防：把注释、正则表达式里的 # 当成颜色误拦
        self.assertEqual(js种类('// 原来是 #123456\nconst r = /#[0-9a-f]{6}/;'), [])

    def test_写死的字号拦住(self):
        self.assertEqual(js种类("el.style.fontSize = '13px';"), ['字号'])

    def test_React里的数字字号拦住(self):
        # 防：React 的 style 里写 fontSize: 13（不带 px，React 自己补），绕过字号令牌
        self.assertEqual(js种类('const a = <div style={{ fontSize: 13 }} />;'), ['字号'])
        self.assertEqual(js种类("const a = <div style={{ fontSize: 'var(--type-body)' }} />;"), [])

    def test_React里的间距只许用档(self):
        # 防：React 的 style 里写 padding: 13、gap: '7px'，绕过间距档
        self.assertEqual(js种类('const a = <div style={{ padding: 13 }} />;'), ['间距'])
        self.assertEqual(js种类("const a = <div style={{ gap: '7px', marginTop: 8 }} />;"), ['间距'])
        self.assertEqual(js种类("const a = <div style={{ padding: '8px 12px', gap: 0, margin: 'var(--sp-4)' }} />;"), [])

    def test_JSX文字里的单引号不当成字符串(self):
        # 防：JSX 文字里的 it's 被当成字符串开头，后面写死的颜色漏查
        self.assertEqual(js种类("const a = <p>it's <i style={{ color: '#ff0000' }}>x</i></p>;"), ['颜色'])
        self.assertEqual(js种类("import a from './b'; const c = '#123';"), ['颜色'])

    def test_JSX的结束标签不当成正则(self):
        # 防：把 </p> 的斜杠当成正则表达式的开头，吞掉后面字符串里写死的颜色
        self.assertEqual(js种类("const a = <p>甲</p>; const b = <i style={{ color: '#fff' }}>乙</i>;"), ['颜色'])


class 对外接口(unittest.TestCase):
    def test_样式例外写了原因才放过(self):
        # 防：一行加了「样式例外」却没写原因，也被放过
        self.assertEqual(查一份('新原型/样式-试.css', '.a { color: #123; } /* 样式例外：来源原色 */\n'), [])
        问题 = 查一份('新原型/样式-试.css', '.a { color: #123; } /* 样式例外 */\n')
        self.assertTrue(问题 and '没写原因' in 问题[0])

    def test_报告写清文件和行号(self):
        问题 = 查一份('新原型/样式-试.css', '.a {}\n.b { color: #123456; }\n')
        self.assertIn('新原型/样式-试.css', 问题[0])
        self.assertIn('第 2 行', 问题[0])

    def test_不归它管的文件不查(self):
        # 防：令牌文件、检查脚本、编造数据、新原型以外的文件被误拦
        for path in ('新原型/设计令牌.css', '新原型/图标.js', '新原型/检查/侧栏.js', '新原型/数据-推特.js',
                     '原型/样式-外壳.css', '浏览器插件/通用/保存按钮.js',
                     'web/src/styles/tokens.css', 'web/src/shared/dateText.test.ts', 'web/vite.config.ts'):
            self.assertEqual(查一份(path, '.a { color: #123456; }'), [], path)

    def test_生成的颜色卡不查(self):
        # 防：DESIGN.md 里写了「→ 文件名」单独生成的颜色卡（安装引导的示意图那组）被当成写死的颜色拦下；不是生成的照查
        生成的 = 生成令牌.文件开头 + '\n\n:root {\n  --ill-ink: #1F1F1F;\n}\n'
        self.assertEqual(查一份('web/src/styles/guideIllustration.css', 生成的), [])
        self.assertTrue(查一份('web/src/styles/guideIllustration.css', ':root {\n  --ill-ink: #1F1F1F;\n}\n'))

    def test_正式版网页也查(self):
        # 防：正式版网页里写死的值没人拦
        for path in ('web/src/app/App.tsx', 'web/src/shared/a.ts', 'web/src/styles/shell.css'):
            self.assertTrue(查一份(path, ".a { color: #123456; }" if path.endswith('.css') else "const a = '#123456';"), path)

    def test_正式版网页的层级只许用令牌(self):
        # 防：菜单、提示条、确认框谁盖住谁写成散落的数，确认框开着时提示条还盖在上面能点（第 07 张工单审查）
        问题 = 查一份('web/src/parts/lib/a.css', '.a { z-index: 3000; }\n.b { z-index: var(--z-menu); }\n')
        self.assertEqual(len(问题), 2, 问题)
        self.assertIn('第 1 行', 问题[0])
        self.assertNotIn('第 2 行', 问题[0])
        self.assertIn('层级', 问题[1])

    def test_新原型的层级不查(self):
        # 新原型定稿了、不再改，里面的层级数照旧
        self.assertEqual(查一份('新原型/样式-试.css', '.a { z-index: 3000; }'), [])

    def test_豁免名单里的文件不查(self):
        # 名单里可以写单个文件，也可以写以 / 结尾的文件夹
        self.assertFalse(查样式._要查样式('新原型/样式-旧.css', ['新原型/样式-旧.css']))
        self.assertFalse(查样式._要查样式('新原型/旧/a.css', ['新原型/旧/']))
        self.assertTrue(查样式._要查样式('新原型/样式-新.css', ['新原型/样式-旧.css', '新原型/旧/']))


if __name__ == '__main__':
    unittest.main(verbosity=0)
