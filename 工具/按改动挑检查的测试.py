#!/usr/bin/env python3
"""工具/按改动挑检查.py 的小测试：照真的那份清单，每一类改动挑对部分；对不上的、写了「全跑」的全跑；清单写错要报错。

用法（在仓库根目录运行）：python3 工具/按改动挑检查的测试.py
工具/跑检查.py 的「规则」会跑 工具/ 里所有「…的测试.py」。要兼容 Python 3.9（苹果系统自带的是 3.9）。
"""

import re
import sys
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import 按改动挑检查 as 工具  # noqa: E402

真清单 = 工具.读清单(工具.清单.read_text(encoding='utf-8'))
全部 = 工具.全部


def 挑(*文件们, 描述=''):
    return 工具.挑(真清单, list(文件们), 描述)[0]


class 照真清单挑(unittest.TestCase):
    def test_只改文档和工单_只跑规则(self):
        self.assertEqual(挑('版本管理.md', '.scratch/第1段施工/issues/41-长列表.md', 'docs/adr/0010.md', 'DESIGN.md'), ['规则'])

    def test_只改网页_跑网页和全链路(self):
        self.assertEqual(挑('web/src/parts/lib/navRow.css', '版本管理.md'), ['规则', '网页', '全链路', '真窗口'])

    def test_真窗口从不打开的几块网页_不占苹果机器(self):
        self.assertEqual(挑('web/src/inbox/lib/List.tsx', 'web/src/tidy/index.ts'), ['规则', '网页', '全链路'])
        # 防：和要真窗口看的一起改了，真窗口那一份被漏掉
        self.assertEqual(挑('web/src/inbox/lib/List.tsx', 'web/src/player/index.ts'), ['规则', '网页', '全链路', '真窗口'])

    def test_新原型的编造数据_跑网页(self):
        self.assertEqual(挑('新原型/数据.js'), ['规则', '网页'])

    def test_只改插件_跑插件两套(self):
        self.assertEqual(挑('浏览器插件/内容脚本.js'), ['规则', '插件', '插件连真后台'])

    def test_网页加插件_合在一起(self):
        self.assertEqual(挑('web/src/a.ts', '浏览器插件/b.js'), ['规则', '插件', '网页', '插件连真后台', '全链路', '真窗口'])

    def test_改到窗口外框的_等苹果机器_别的不等(self):
        """2026-12-23 用户定：只有改到窗口外框的，合之前才等苹果机器。漏写一行，外框就没查先合进主线"""
        for 文件 in ('app/Sources/Shell/MainWindow.swift', 'app/Sources/Shared/WindowAPI.swift', 'app/Tests/ShellTests/a.swift', 'app/Resources/x.icon',
                   'app/Package.swift', '工具/打包应用.sh', '工具/应用签名.py', '工具/全链路检查/卡住.sh', '.github/workflows/检查-真窗口.yml'):
            self.assertIn(工具.等苹果, 挑('web/src/a.ts', 文件), 文件)
        for 文件 in ('app/Sources/Agent/x.swift', 'app/Tests/AgentTests/x.swift', 'web/src/styles/tokens.css', '浏览器插件/内容脚本.js', 'README.md'):
            self.assertNotIn(工具.等苹果, 挑('web/src/a.ts', 文件), 文件)

    def test_Swift_工具_检查配置_全跑(self):
        # 防：动了两边共用的消息样例、检查脚本自己，只跑了一部分
        for 文件 in ('app/Tests/Samples/WindowMessages.json', 'app/Package.swift', '工具/跑检查.py',
                   '工具/按改动挑检查.txt', '.github/workflows/检查.yml', '.githooks/pre-commit'):
            self.assertEqual(挑('web/src/a.ts', 文件), 全部, 文件)

    def test_知识库的消息样例_只有后台和网页读_不等苹果机器(self):
        """防：改一份知识库样例也全跑、等苹果机器（2026-12-23 一回因此等了四分钟）；哪天外框也读它了，这里要跟着改"""
        self.assertEqual(挑('app/Tests/Samples/knowledge/settle.json'), ['规则', '网页', '应用'])
        仓库 = Path(__file__).resolve().parents[1]
        for 地方 in ('app/Tests/ShellTests', 'app/Tests/SharedTests', 'app/Sources/Shell'):
            for 文件 in (仓库 / 地方).rglob('*.swift'):
                self.assertNotIn('Samples/knowledge', 文件.read_text(encoding='utf-8'), 文件)

    def test_只改后台_不跑网页和插件(self):
        # 网页的检查接假外框、插件的检查接假后台，碰不到 Swift；省下网页那 14 分钟
        self.assertEqual(挑('app/Sources/Agent/Backup/Backups.swift', '版本管理.md'), ['规则', '应用', '后台规模', '插件连真后台', '全链路', '真窗口'])

    def test_只在Linux上用的零件_不占苹果机器(self):
        self.assertEqual(挑('app/Linux/Security/Keychain.swift'), ['规则', '应用', '后台规模', '插件连真后台', '全链路'])

    def test_只改外框_只跑外框的检查和真窗口(self):
        self.assertEqual(挑('app/Sources/Shell/MainWindow.swift'), ['规则', '外框', '真窗口', 工具.等苹果])
        self.assertEqual(挑('app/Sources/Shell/MainWindow.swift', 'app/Tests/ShellTests/MainWindowTests.swift'), ['规则', '外框', '真窗口', 工具.等苹果])
        self.assertEqual(挑('app/Tests/ShellTests/MainWindowTests.swift'), ['规则', '外框', 工具.等苹果])

    def test_外框加后台_跑整个应用_不另跑外框(self):
        self.assertEqual(挑('app/Sources/Shell/MainWindow.swift', 'app/Sources/Agent/x.swift'),
                         ['规则', '应用', '后台规模', '插件连真后台', '全链路', '真窗口', 工具.等苹果])
        self.assertEqual(挑('app/Tests/ShellTests/a.swift', 'app/Tests/AgentTests/b.swift'), ['规则', '应用', '后台规模', 工具.等苹果])

    def test_只改后台的检查_跑应用和后台规模(self):
        self.assertEqual(挑('app/Tests/AgentTests/SearchScaleTests.swift'), ['规则', '应用', '后台规模'])

    def test_后台加网页_网页那套也跑(self):
        self.assertEqual(挑('app/Sources/Agent/x.swift', 'web/src/a.ts'), ['规则', '网页', '应用', '后台规模', '插件连真后台', '全链路', '真窗口'])

    def test_只改提交前检查_只跑规则(self):
        # 原来「工具/」一律全跑：只改了提交前检查也要等 9 分钟（2026-12-02 #284）
        self.assertEqual(挑('工具/提交前检查.py', '工具/提交前检查的测试.py', 'README.md', '版本管理.md'), ['规则'])
        self.assertEqual(挑('工具/合并打标签.py', '工具/样式豁免.txt'), ['规则'])

    def test_工具脚本只跑用得到它的部分(self):
        self.assertEqual(挑('工具/截图要变的页面.py'), ['规则', '网页'])
        self.assertEqual(挑('工具/全链路检查/跑检查.sh'), ['规则', '全链路', '真窗口', 工具.等苹果])
        self.assertEqual(挑('工具/打包应用.sh', '工具/应用签名.py'), ['规则', '真窗口', 工具.等苹果])
        self.assertEqual(挑('工具/盯着跑.py'), ['规则', '应用'])

    def test_工具里新加的没列的_全跑(self):
        # 防：新加了一个工具脚本被检查用上，清单没补，结果用到它的那部分没跑
        self.assertEqual(挑('工具/新的脚本.py'), 全部)

    def test_网页的检查脚本和小测试_只跑网页(self):
        # 它们不打进应用，检查版 himind 的真窗口里看不到，不用跑全链路
        self.assertEqual(挑('web/checks/listPage.sh', 'web/src/item-list/lib/listCache.test.ts', 'web/tools/checkBoundaries.mjs'),
                         ['规则', '网页'])
        self.assertEqual(挑('web/src/item-list/lib/listCache.ts', 'web/checks/listPage.sh'), ['规则', '网页', '全链路', '真窗口'])

    def test_清单里没有的文件_全跑(self):
        # 防：新加了一个顶层文件夹，没人记得补清单，结果什么都不查
        self.assertEqual(挑('版本管理.md', '新文件夹/x.py'), 全部)
        self.assertEqual(挑('package.json'), 全部)

    def test_文件夹里的md照文件夹算(self):
        # 防：app 里的说明文档被「*.md 只跑规则」截走（app/ 写在 *.md 前面）
        self.assertEqual(挑('app/README.md'), 全部)

    def test_像文件夹名开头的不算在文件夹里(self):
        self.assertEqual(挑('web2/x.ts'), 全部)

    def test_PR描述写了全跑(self):
        self.assertEqual(挑('版本管理.md', 描述='## 做了什么\n全跑\n'), 全部)
        self.assertEqual(挑('版本管理.md', 描述='这次不用全跑'), ['规则'])

    def test_没改文件_只跑规则(self):
        self.assertEqual(挑(), ['规则'])


class 只跑规则的工具没被别的检查用上(unittest.TestCase):
    """清单里只跑「规则」的工具脚本，别的检查（网页、插件、全链路、后台的检查、检查配置）不许用到它：
    用上了却还只跑规则，改它的 PR 就不跑用它的那部分。用上了就在清单里给它加上那一部分，这条检查就过了。"""

    def test_没有别的检查用到(self):
        根 = Path(__file__).resolve().parent.parent
        只规则 = [位置 for 位置, 部分 in 真清单 if 位置.startswith('工具/') and '*' not in 位置 and 部分 == ['规则']]
        检查们 = [p for 夹 in ('web/checks', '浏览器插件/检查', '工具/全链路检查', 'app/Tests', '.github')
                 for p in (根 / 夹).rglob('*') if p.is_file() and p.suffix in ('.sh', '.py', '.mjs', '.js', '.ts', '.swift', '.yml')]
        检查们 += [根 / '工具/打包应用.sh']
        用到 = []
        for 检查 in 检查们:
            for 行 in 检查.read_text(encoding='utf-8', errors='replace').splitlines():
                正文 = 行.strip()
                if 正文.startswith(('#', '//', "- '")):   # 「- '…'」是工作流开头照这份清单生成的 paths，不是真的用到
                    continue
                用到 += ['%s 用到 %s' % (检查.relative_to(根), 位置) for 位置 in 只规则 if Path(位置).name in 正文]
        self.assertEqual(用到, [])


class 应用的测试读外面的文件(unittest.TestCase):
    """app/Tests 里有几条直接读 app/ 外面的文件来比（令牌、插件的协议、假服务）：改了那些文件，也得挑到跑它们的那一段。

    防：2026-12-22 PR #657 改了 tokens.css，只挑了网页和全链路，「导出网页里抄的令牌」没跑，带着红合进了主线。
    """

    def test_改了它们_挑得到跑它们的那一段(self):
        根 = Path(__file__).resolve().parent.parent
        读到 = {}
        for 测试 in sorted((根 / 'app/Tests').rglob('*.swift')):
            要 = '外框' if 'ShellTests' in 测试.parts else '应用'
            for 后半 in re.findall(r'"(?:\.\./)+([^"]+)"', 测试.read_text(encoding='utf-8')):
                # 「../../Sources/…」是 app/ 里面的，归 app/ 那几行管
                if (根 / 后半).is_file():
                    读到.setdefault(后半, set()).add(要)
        # 一个都没找到，多半是测试里换了写法，这条在空转
        self.assertIn('web/src/styles/tokens.css', 读到)
        漏了 = []
        for 文件, 要跑 in sorted(读到.items()):
            挑到 = set(挑(文件))
            if '应用' in 挑到:
                挑到.add('外框')  # 「应用」包含外框那块
            漏了 += ['改了 %s 挑不到「%s」' % (文件, 一段) for 一段 in sorted(要跑 - 挑到)]
        self.assertEqual(漏了, [])


class 清单写错(unittest.TestCase):
    def test_部分名字写错要报错(self):
        # 防：写成「网页检查」这种不认识的名字，悄悄什么都不跑
        with self.assertRaises(ValueError):
            工具.读清单('web/   网页检查\n')

    def test_没写部分要报错(self):
        with self.assertRaises(ValueError):
            工具.读清单('web/\n')


if __name__ == '__main__':
    unittest.main(verbosity=0)
