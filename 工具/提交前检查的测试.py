#!/usr/bin/env python3
"""工具/提交前检查.py 的小测试：正式版网页的令牌文件（tokens.css 和单独的颜色卡）和 DESIGN.md 对不上要拦住，对得上放过；
快捷键的修饰键顺序写反要拦住；检查里在菜单里找项没排除淡出中的菜单要拦住；界面文字后面带省略号要拦住；合并冲突留下的标记要拦住；版本管理.md 的旧条目被合丢了行要拦住，改字和补行放过。

用法（在仓库根目录运行）：python3 工具/提交前检查的测试.py
工具/跑检查.py 的「规则」会跑 工具/ 里所有「…的测试.py」。要兼容 Python 3.9（苹果系统自带的是 3.9）。
"""

import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import 提交前检查  # noqa: E402
import 生成令牌  # noqa: E402

DESIGN = '# 设计\n\n```yaml\n颜色:\n  c-text: "#1D1D1F"  # 正文\n间距:\n  sp-2: 8px\n```\n'


# 有一组单独生成一份颜色卡（「→ 文件名」）的令牌区
DESIGN_带颜色卡 = DESIGN.replace('```\n', '示意图 → guideIllustration.css:\n  ill-ink: "#1F1F1F"\n```\n')
颜色卡 = 'web/src/styles/guideIllustration.css'


def 核对(design, 令牌, 别的=None):
    """令牌是 tokens.css 的全文，别的是 {颜色卡的相对路径: 全文}"""
    提醒 = []
    读 = lambda path: 令牌 if path == 生成令牌.输出相对路径 else (别的 or {}).get(path)  # noqa: E731
    问题 = 提交前检查.核对令牌(design, 读, 生成令牌, 提醒)
    return 问题, 提醒


class 设计令牌(unittest.TestCase):
    def test_对得上放过(self):
        问题, 提醒 = 核对(DESIGN, 生成令牌.render(生成令牌.parse(DESIGN)))
        self.assertEqual((问题, 提醒), ([], []))

    def test_手改了令牌文件拦住(self):
        # 防：有人直接改 tokens.css，DESIGN.md 不再是唯一来源
        问题, _ = 核对(DESIGN, 生成令牌.render(生成令牌.parse(DESIGN)).replace('8px', '9px'))
        self.assertEqual(len(问题), 1)
        self.assertIn(生成令牌.对不上的提示, 问题[0])

    def test_改了DESIGN忘了重新生成拦住(self):
        # 防：改了 DESIGN.md 的值，网页里还是旧值
        旧令牌 = 生成令牌.render(生成令牌.parse(DESIGN))
        问题, _ = 核对(DESIGN.replace('8px', '10px'), 旧令牌)
        self.assertEqual(len(问题), 1)

    def test_令牌文件没有拦住(self):
        # 防：tokens.css 被删了或没 git add，检查还当它没事
        问题, _ = 核对(DESIGN, None)
        self.assertEqual(len(问题), 1)

    def test_单独的颜色卡也要对得上(self):
        # 防：示意图那组颜色手改了颜色卡、或改了 DESIGN.md 忘了重新生成，tokens.css 对得上就放过去
        生成的 = 生成令牌.render_all(生成令牌.parse(DESIGN_带颜色卡))
        self.assertEqual(list(生成的), [生成令牌.输出相对路径, 颜色卡])
        self.assertNotIn('ill-ink', 生成的[生成令牌.输出相对路径], '「→」那一组不进 tokens.css')
        self.assertIn('--ill-ink: #1F1F1F;', 生成的[颜色卡])
        self.assertEqual(核对(DESIGN_带颜色卡, 生成的[生成令牌.输出相对路径], {颜色卡: 生成的[颜色卡]}), ([], []))
        self.assertEqual(len(核对(DESIGN_带颜色卡, 生成的[生成令牌.输出相对路径], {颜色卡: 生成的[颜色卡].replace('1F', '2F')})[0]), 1)
        self.assertEqual(len(核对(DESIGN_带颜色卡, 生成的[生成令牌.输出相对路径])[0]), 1, '颜色卡没有也拦')

    def test_颜色卡的文件名写错拦住(self):
        for 坏 in ('tokens.css', 'Guide.css', 'guide.js', 'web/src/x.css'):
            问题, _ = 核对(DESIGN_带颜色卡.replace('guideIllustration.css', 坏), '')
            self.assertEqual(len(问题), 1, 坏)
            self.assertIn('令牌区写法有错', 问题[0])

    def test_令牌区写法有错拦住并说出来(self):
        问题, _ = 核对(DESIGN.replace('c-text', 'C_Text'), '')
        self.assertEqual(len(问题), 1)
        self.assertIn('令牌区写法有错', 问题[0])

    def test_还没有DESIGN或令牌区只提醒(self):
        # 项目刚开始时没有 DESIGN.md 或令牌区，先跳过，不挡提交
        self.assertEqual(核对(None, None)[0], [])
        self.assertEqual(len(核对(None, None)[1]), 1)
        问题, 提醒 = 核对('# 设计\n\n还没有令牌区\n', None)
        self.assertEqual((问题, len(提醒)), ([], 1))


class 快捷键写法(unittest.TestCase):
    def test_照顺序写的放过(self):
        self.assertEqual(提交前检查.核对快捷键('a.ts', "label: '铺满窗口阅读', key: '⇧⌘↩'\n// ⌥⌘S 收起侧栏，⌃⌥⇧⌘K\n"), [])

    def test_写反了拦住并说出哪行怎么改(self):
        # 防：同一个快捷键各处写法不一样（新原型里「⌘⇧↩」和「⇧⌘↩」都出现过）
        问题 = 提交前检查.核对快捷键('a.tsx', "ok\ntip('铺满', '⌘⇧↩')\n")
        self.assertEqual(len(问题), 1)
        self.assertIn('第 2 行', 问题[0])
        self.assertIn('「⇧⌘」', 问题[0])

    def test_写了例外的那一行不查(self):
        self.assertEqual(提交前检查.核对快捷键('a.test.ts', "expect(x('⌘⇧[')).toBe(null) // 快捷键例外：故意写错的\n"), [])

    def test_单个修饰键不算(self):
        self.assertEqual(提交前检查.核对快捷键('a.ts', "'⌘[' '⌘]' '⇧ ⌘'"), [])


class 检查里找菜单项(unittest.TestCase):
    def test_排除了淡出中的放过(self):
        self.assertEqual(提交前检查.核对菜单项('web/checks/a.sh', "q('.menu:not([data-leaving]) [role=menuitemradio]')\n"
                                                              "$$('.menu:not([data-leaving]) .menu-item')\n"), [])

    def test_没排除的拦住并说出哪行(self):
        # 防：刚关的菜单还在淡出、排在前面，脚本点中它存的是旧样子（2026-11-20 PR #108 挑完 3 点存成了 12 点）
        问题 = 提交前检查.核对菜单项('web/checks/a.sh', "ok\nq('.menu [role=menuitem]')\nq(\".menu .menu-item\")\nq('.menu [role^=menuitem]')\n")
        self.assertEqual(len(问题), 3)
        self.assertIn('第 2 行', 问题[0])
        self.assertIn(':not([data-leaving])', 问题[0])

    def test_数菜单个数和专找淡出中的不算(self):
        # partsFloat.sh 这类本来就在查菜单自己：数有几个、等淡出的拿掉
        self.assertEqual(提交前检查.核对菜单项('web/checks/a.sh', "q('.menu').length\nn.matches('.menu[data-leaving]')\nq('.menu-item')\n# 刚关的 .menu 里面\n"), [])

    def test_写了例外的那一行不查(self):
        self.assertEqual(提交前检查.核对菜单项('web/checks/a.sh', "q('.menu [role=menuitem]') # 菜单例外：就是要看淡出中的\n"), [])


class 测试里读地址(unittest.TestCase):
    def test_用共用会话的拦住并说出哪行(self):
        # 防：系统缓存记住了上一份，端口撞上时读到别的测试那一份（待定第 50 张）
        问题 = 提交前检查.核对共用会话('app/Tests/AgentTests/a.swift', "ok\nlet (d, _) = try await URLSession.shared.data(from: url)\n")
        self.assertEqual(len(问题), 1)
        self.assertIn('第 2 行', 问题[0])
        self.assertIn('TestHTTP.session', 问题[0])

    def test_注释和写了例外的不查(self):
        self.assertEqual(提交前检查.核对共用会话('app/Tests/AgentTests/a.swift', "    // 系统共用的那个（URLSession.shared）会记住\n"
                                                                       "URLSession.shared.data(from: u) // 会话例外：就是要看缓存\n"
                                                                       "TestHTTP.session.data(from: u)\n"), [])


class 作废网络会话(unittest.TestCase):
    def test_用了的拦住并说出哪行(self):
        # 防：Linux 上收尾时去数没做完的任务，和正在划掉的撞上，检查程序整个崩掉（待定第 226 张）。撞上全看运气，跑测试撞不出来，只能拦写法
        问题 = 提交前检查.核对作废会话('app/Sources/Agent/a.swift', 'ok\n        defer { session.invalidateAndCancel() }\n')
        self.assertEqual(len(问题), 1)
        self.assertIn('第 2 行', 问题[0])
        self.assertIn('finishTasksAndInvalidate', 问题[0])

    def test_注释和写了例外的不查(self):
        self.assertEqual(提交前检查.核对作废会话('app/Sources/Agent/a.swift', '    // 不用 invalidateAndCancel：会崩\n'
                                                                      'defer { s.invalidateAndCancel() }  // 作废例外：要掐断没读完的\n'
                                                                      'defer { s.finishTasksAndInvalidate() }\n'), [])


class 脚本里从零数(unittest.TestCase):
    def test_写了的拦住并说出哪行怎么改(self):
        # 防：引号里的页面式子写成 $rows[0].y，zsh 当成取数组，整段脚本断掉、不收尾，那台机器拖到时限（2026-12-24 撞到过两回）
        问题 = 提交前检查.核对从零数('web/checks/a.sh', 'ok\ncheck "对齐" "$rows[0].y === 4"\n')
        self.assertEqual(len(问题), 1)
        self.assertIn('第 2 行', 问题[0])
        self.assertIn('${rows}[0]', 问题[0])

    def test_别的写法不拦(self):
        self.assertEqual(提交前检查.核对从零数('web/checks/a.sh', '# 别写 $rows[0]\nx="${rows}[0].y"\nprint $rows[1] $rows[-1]\ny="\\$rows[0]"\n'), [])


class 测试里空等(unittest.TestCase):
    def test_不歇的和好了不停的拦住(self):
        # 防：几条检查一起空转，占满机器的核，后台的活两分钟轮不上，等的那件事一直不来（2026-12-31 连跑十二遍撞到两回）
        不歇 = 'ok\n    for _ in Patience() {\n        if try await done() { return }\n    }\n    try await Task.sleep(for: .seconds(1))\n'
        不停 = 'for _ in Patience() where !好了() { try await Task.sleep(for: .milliseconds(10)) }\n'
        问题 = 提交前检查.核对空等('app/Tests/AgentTests/a.swift', 不歇)
        self.assertEqual(len(问题), 1)
        self.assertIn('第 2 行', 问题[0])
        self.assertIn('中间不歇', 问题[0])
        self.assertIn('好了以后也不停下', 提交前检查.核对空等('app/Tests/AgentTests/a.swift', 不停)[0])

    def test_歇着等的和写了例外的不拦(self):
        self.assertEqual(提交前检查.核对空等('app/Tests/AgentTests/a.swift',
                                       'for _ in Patience() { guard 还没好 { x() } else { break }; try await Task.sleep(for: .milliseconds(10)) }\n'
                                       '/// 别写成 for _ in Patience() where 还没好 {\n'
                                       'for _ in Patience() {  // 空等例外：每一圈都在等后台回话\n    x = await feed.next(hold: .seconds(5))\n}\n'), [])


class 界面文字不带省略号(unittest.TestCase):
    def test_文字后面带的拦住并说出哪行(self):
        # 防：照苹果的老规矩又给按钮、菜单、状态加上省略号（2026-12-01 用户定一律不带）
        for 行 in ("label: '放进分类…'", '          彻底删除…', 'title="另存为 HTML…"', "`正在下载 ${name}…`", 'case .openSettings: "设置…"',
                   "<p>正在读取…</p>", "`正在更新组件…（${ONCE}）`", "'服务器（SFTP）…'"):
            问题 = 提交前检查.核对省略号('web/src/a.tsx', 'ok\n' + 行 + '\n')
            self.assertEqual(len(问题), 1, 行)
            self.assertIn('第 2 行', 问题[0])

    def test_截断长文_注释_等等不算(self):
        for 行 in ("// 点「设置…」", ' * 菜单「放进分类…」', "{/* 正在读取… */}", "run(); // 以前写「设置…」", "kept + \"…\"", "`…${file.slice(at)}`",
                   "'图片、视频……'", "`${a.slice(0, 12)}…` // 省略号例外：截断的长文"):
            self.assertEqual(提交前检查.核对省略号('web/src/a.tsx', 行 + '\n'), [], 行)


class 冲突标记(unittest.TestCase):
    def test_没合完拦住(self):
        # 防：冲突没合好就提交，文件里带着 <<<<<<< 和 >>>>>>>
        text = '## v1\n<<<<<<< Updated upstream\n甲\n=======\n乙\n>>>>>>> Stashed changes\n'
        问题 = 提交前检查.核对冲突标记('版本管理.md', text)
        self.assertEqual(len(问题), 1)
        self.assertIn('第 2 行', 问题[0])

    def test_标题下划线和行中间的不算(self):
        # 防：Markdown 用「=======」画标题下划线、正文里提到 <<<<<<< 也被拦
        text = '标题\n=======\n冲突时文件里会出现 <<<<<<< 这样的标记\n'
        self.assertEqual(提交前检查.核对冲突标记('说明.md', text), [])

    def test_二进制文件不查(self):
        self.assertEqual(提交前检查.核对冲突标记('图.png', '\0\n<<<<<<< x\n'), [])


旧版本管理 = '# 版本管理\n\n## v1｜日期｜甲\n\n- 改了什么：甲\n- 适合回退到此的情形：不涉及（只改检查）。\n'


class 版本条目(unittest.TestCase):
    def test_末尾加新条目放过(self):
        新 = 旧版本管理 + '\n## v2｜日期｜乙\n\n- 改了什么：乙\n- 适合回退到此的情形：不涉及（只改检查）。\n'
        self.assertEqual(提交前检查.核对版本条目(旧版本管理, 新), [])

    def test_合冲突把旧条目的最后一行合走了拦住(self):
        # 防：两条最后一行一样，git 当成共有的，合完 v1 少了「适合回退」那行、挂到了 v2 后面（2026-12-02 丢了五回）
        新 = ('# 版本管理\n\n## v1｜日期｜甲\n\n- 改了什么：甲\n\n## v2｜日期｜乙\n\n- 改了什么：乙\n'
             '- 适合回退到此的情形：不涉及（只改检查）。\n')
        问题 = 提交前检查.核对版本条目(旧版本管理, 新)
        self.assertEqual(len(问题), 1)
        self.assertIn('v1 这一条原来 4 行，现在只有 3 行', 问题[0])
        self.assertIn('少了「- 适合回退到此的情形', 问题[0])

    def test_旧条目改字和补回丢的行放过(self):
        # 防：写错了更正（日期）、把丢了的行补回来也被拦
        改字 = 旧版本管理.replace('｜日期｜', '｜另一天｜')
        self.assertEqual(提交前检查.核对版本条目(旧版本管理, 改字), [])
        self.assertEqual(提交前检查.核对版本条目(旧版本管理, 旧版本管理 + '- 补回来的一行\n'), [])

    def test_新条目插在旧条目前面放过(self):
        # 防：PR 先后合，小号的条目排在大号前面也被拦（2026-11 有过两回，是有意排的）
        插中间 = 旧版本管理.replace('## v1', '## v0｜日期｜新\n\n- 改了什么：新\n\n## v1')
        self.assertEqual(提交前检查.核对版本条目(旧版本管理, 插中间), [])

    def test_少了一条或换了先后拦住(self):
        # 防：旧条目整条没了、两条旧条目换了先后
        两条 = 旧版本管理 + '\n## v2｜日期｜乙\n\n- 改了什么：乙\n'
        换先后 = '# 版本管理\n\n## v2｜日期｜乙\n\n- 改了什么：乙\n\n' + 旧版本管理.split('\n\n', 1)[1]
        self.assertIn('v1 这一条不见了', 提交前检查.核对版本条目(旧版本管理, '# 版本管理\n')[0])
        self.assertIn('v2 这一条不见了', 提交前检查.核对版本条目(两条, 换先后)[0])


class 全量查的文件(unittest.TestCase):
    """本机自测（--all）查的文件连同还没 git add 的新文件，.gitignore 挡掉的不算（2026-12-04：自测说过了，提交时才拦下）。"""

    def setUp(self):
        # 提交时跑小测试会带着真仓库的 GIT_DIR、GIT_INDEX_FILE，不清掉 git 会落到真仓库上
        self.原环境 = {k: v for k, v in os.environ.items() if k.startswith('GIT_')}
        for k in self.原环境:
            del os.environ[k]
        self.目录 = tempfile.TemporaryDirectory()
        self.原仓库根 = 提交前检查.仓库根
        提交前检查.仓库根 = Path(self.目录.name)
        for path, text in (('.gitignore', 'build/\n'), ('web/旧.ts', 'a\n'), ('web/新.ts', 'b\n'), ('build/生成.ts', 'c\n')):
            (提交前检查.仓库根 / path).parent.mkdir(parents=True, exist_ok=True)
            (提交前检查.仓库根 / path).write_text(text, encoding='utf-8')
        for args in (('init', '-q'), ('add', '.gitignore', 'web/旧.ts')):
            subprocess.run(('git',) + args, cwd=self.目录.name, check=True, stdout=subprocess.DEVNULL)

    def tearDown(self):
        提交前检查.仓库根 = self.原仓库根
        self.目录.cleanup()
        os.environ.update(self.原环境)

    def test_连同没加进git的新文件_挡掉的不算(self):
        self.assertEqual(sorted(提交前检查._受管文件()), ['.gitignore', 'web/新.ts', 'web/旧.ts'])


if __name__ == '__main__':
    unittest.main(verbosity=0)
