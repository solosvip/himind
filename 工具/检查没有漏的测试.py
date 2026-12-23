#!/usr/bin/env python3
"""防「悄悄少查」：检查全绿，其实有几条哪台机器都没跑。把各处的名单对到一起，漏一条就报红。

这几样别处已经守着，这里不重复：
- 后台几台合起来一组不少、规模几台合起来一样不少：跑Swift测试的测试.py、跑Swift规模的测试.py；编好的和源码里认的，跑的时候当场对
- 网页、全链路新加的脚本都写进了名单，全链路每一串都摆到了机器上：browserCheck.sh、跑检查.sh、同时跑.sh 开跑前自己对
- 改哪个文件开哪几组、每组都有工作流、「全部检查」等的是哪几组：CI写触发条件的测试.py、CI要不要跑的测试.py、CI闸的测试.py
要兼容 Python 3.9。
"""

import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from collections import Counter
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import 按改动挑检查 as 挑检查  # noqa: E402
import 跑Swift测试 as 跑  # noqa: E402
import 跑检查 as 入口  # noqa: E402

根 = Path(__file__).resolve().parent.parent
工作流 = 根 / '.github/workflows'
现有 = subprocess.run(['git', '-c', 'core.quotePath=false', 'ls-files'], cwd=根, capture_output=True, text=True, check=True).stdout.splitlines()


def 读(位置):
    return (根 / 位置).read_text(encoding='utf-8')


class Swift测试(unittest.TestCase):
    """普通那七台不跑的有两种：自己带着条件的、量速度被挑出去的。每一条都要有另一处真的跑它。"""

    def setUp(self):
        # 每一处：（挑哪几条的式子, 带着哪些环境变量）
        self.几处 = [(参数[参数.index('--filter') + 1].replace('/', '.'), set(环境 or {})) for 参数, 环境 in 跑.规模.活.values()]
        for 几样, 环境 in (入口.备份快慢('1/2'), 入口.备份快慢('2/2'), 入口.真ffmpeg('')):
            self.几处.append(('^' + re.escape(几样[0][1][-1]), set(环境)))

    def 有人跑(self, 条, 要的=frozenset()):
        return any(re.search(式子, 条) and 要的 <= 带着 for 式子, 带着 in self.几处)

    def test_有条件才跑的_有一处带着条件跑它(self):
        """防：条件写成「这台装了 ffmpeg 才跑」，没装的机器全都跳过，照样全绿（2026-12-23 之前真的 ffmpeg 那条就是这样）；
        或者量规模的那组里新加一条，忘了写进 跑Swift规模.py"""
        源码们 = [源码 for 模块 in ('AgentTests', 'SharedTests', 'ShellTests') for 源码 in 跑.挑.读源码(跑.应用 / 'Tests' / 模块).values()]
        全部 = [(组, 函数) for 源码 in 源码们 for 组, 函数, _ in 跑.挑.列条(源码)]
        没人跑, 几处条件 = [], 0
        for 源码 in 源码们:
            源码 = re.sub(r'^\s*//.*', '', 源码, flags=re.M)
            几处条件 += len(re.findall(r'\.(?:enabled|disabled)\(', 源码))
            for 种, 写着, 名 in re.findall(r'@(Suite|Test)\b(.*?)\b(?:struct|class|enum|actor|func) (\w+)', 源码, re.S):
                if not re.search(r'\.(?:enabled|disabled)\(', 写着):
                    continue
                几处条件 -= len(re.findall(r'\.(?:enabled|disabled)\(', 写着))
                要的 = set(re.findall(r'environment\["(\w+)"\]', 写着))
                几条 = [(组, 函数) for 组, 函数 in 全部 if 名 == (组 if 种 == 'Suite' else 函数)]
                没人跑 += ['%s 的条件不是环境变量：说不准有没有哪台真的跑它' % 名] if not 要的 else [
                    '%s.%s 要带着 %s 才跑，没有一处带着它跑' % (组, 函数, '、'.join(sorted(要的)))
                    for 组, 函数 in 几条 if not self.有人跑('AgentTests.%s.%s' % (组, 函数), 要的)]
                没人跑 += [] if 几条 else ['%s 里一条测试都没认出来' % 名]
        self.assertEqual(没人跑, [])
        self.assertEqual(几处条件, 0, '有几处 .enabled / .disabled 没认出是哪条测试的')

    def test_量速度挑出去的_规模那几台都跑(self):
        挑出去 = [条 for 条们 in 跑.照源码()[0].values() for 条 in 条们 if re.search(跑.量速度的, 条)]
        self.assertTrue(挑出去, '一条都没对上：量速度的那几条改名了')
        self.assertEqual([条 for 条 in 挑出去 if not self.有人跑(条)], [])


class 网页和插件怎么分(unittest.TestCase):
    def 说(self, 命令, **环境):
        做 = subprocess.run(命令, capture_output=True, text=True, timeout=60, env={**os.environ, **环境})
        self.assertEqual(做.returncode, 0, 做.stdout + 做.stderr)
        return 做.stdout.splitlines()

    def test_几台合起来_一串不少一串不重(self):
        """拿真的那份秒数算，再加一串几个脚本连着的、一串没量过的；台数比串还多时也一样"""
        表 = 根 / 'web/checks/seconds.txt'
        串们 = [行.split()[0] for 行 in 表.read_text(encoding='utf-8').splitlines() if 行.strip() and not 行.startswith('#')]
        串们 += ['没量过的', '连着的甲 连着的乙']
        self.assertGreater(len(串们), 100)
        脚本 = 'source "$1"; for (( i = 1; i <= $2; i++ )); do my_share $i/$2 "$3" "${@[4,-1]}" || exit 1; print -rl -- $shared; done'
        for 几台, 分的 in ((1, 串们), (8, 串们), (5, 串们[:3])):
            出 = self.说(['zsh', '-c', 脚本, 'zsh', str(根 / 'web/checks/lib/shares.zsh'), str(几台), str(表), *分的])
            self.assertEqual(Counter(行 for 行 in 出 if 行), Counter(分的), '%d 台' % 几台)

    def test_插件一台开几个浏览器_合起来正好是全部的份(self):
        """真的跑 几份同时跑.sh，只把它要叫的 跑检查.sh 换成记一笔的"""
        for 几台, 几个 in ((1, 4), (2, 3), (3, 2)):
            with tempfile.TemporaryDirectory() as 夹:
                shutil.copy(根 / '浏览器插件/检查/几份同时跑.sh', 夹)
                记一笔 = 'print -r -- "$HIMIND_PLUGIN_SHARE $HIMIND_PLUGIN_UNITS" >"$SAID/${HIMIND_PLUGIN_SHARE%/*}-$$"\n'
                Path(夹, '跑检查.sh').write_text(记一笔, encoding='utf-8')
                记 = Path(夹, '记')
                记.mkdir()
                for 第几 in range(1, 几台 + 1):
                    self.说(['zsh', str(Path(夹, '几份同时跑.sh'))], SAID=str(记), HIMIND_PLUGIN_LANES=str(几个), HIMIND_PLUGIN_SHARE='%d/%d' % (第几, 几台))
                说的 = [文件.read_text(encoding='utf-8').split() for 文件 in 记.iterdir()]
            共 = 几台 * 几个
            self.assertEqual(sorted(份 for 份, _ in 说的), sorted('%d/%d' % (i, 共) for i in range(1, 共 + 1)))
            self.assertEqual([单元 for _, 单元 in 说的].count('yes'), 1, '单元测试正好跑一遍')

    def test_插件每一段都写进了名单(self):
        """防：新加了一个平台的「…端到端.sh」，忘了写进 跑检查.sh 的 sections，一直没跑"""
        名单 = re.search(r'^sections=\((.+)\)$', 读('浏览器插件/检查/跑检查.sh'), re.M)[1].split()
        self.assertEqual(sorted(名单), sorted(文件.name[:-len('端到端.sh')] for 文件 in (根 / '浏览器插件/检查').glob('*端到端.sh')))


class 工作流里的每一台(unittest.TestCase):
    def test_名字写的就是它跑的_没过不放行(self):
        """防：照别的抄一份工作流，名字改了、跑哪一份忘了改；「全部检查」只认名字，看着都过了"""
        几台 = 0
        for 份 in sorted(工作流.glob('检查-*.yml')):
            for 台 in re.split(r'\n(?=  \w+:\n)', 份.read_text(encoding='utf-8').split('\njobs:', 1)[1])[1:]:
                几台 += 1
                名 = re.search(r'^    name: (.+)$', 台, re.M)[1]
                with self.subTest(名=名):
                    self.assertEqual(re.findall(r'^      HIMIND_PART: (.+)$', 台, re.M), [名])
                    self.assertIn(名.split()[0], 入口.各组)
                    跑的那步 = [步 for 步 in 台.split('\n      - ') if '跑检查.py' in 步]
                    self.assertEqual(len(跑的那步), 1)
                    self.assertRegex(跑的那步[0], re.compile(r'^        run: python3 工具/跑检查\.py \$HIMIND_PART$', re.M))
                    # 只许这一种条件：要用的文件一个字没变、上回一次就过（没变就不跑）
                    条件 = set(re.findall(r'^(?:        )?if: (.+)$', 跑的那步[0], re.M)) - {"steps.before.outputs.same != 'yes'"}
                    self.assertEqual(条件, set(), '跑检查那一步带了条件：条件不成立就不跑，照样算过')
                    几份 = re.search(r'^        share: \[(.+)\]$', 台, re.M)
                    self.assertEqual(bool(几份), 名.endswith(' ${{ matrix.share }}/${{ strategy.job-total }}'))
                    if 几份:
                        份们 = 几份[1].split(', ')
                        self.assertEqual(份们, [str(i + 1) for i in range(len(份们))])
        self.assertGreater(几台, 8, '工作流换了写法，一台都没认出来')
        for 份 in 工作流.glob('*检查*.yml'):
            self.assertNotIn('continue-on-error', 份.read_text(encoding='utf-8'), 份.name)

    def test_按需检查列的_入口都认得(self):
        列的 = re.search(r'options: \[(.+)\]', 读('.github/workflows/按需检查.yml'))[1].split(', ')
        self.assertEqual([名 for 名 in 列的 if 名 not in 入口.各组], [])


class 测试文件放在哪(unittest.TestCase):
    有人跑的 = re.compile(r'工具/[^/]+的测试\.py|tests/guard/test_[^/]+\.py|浏览器插件/检查/[^/]*单元测试\.mjs|web/src/.+\.test\.tsx?|web/tools/[^/]+\.test\.mjs'
                      r'|web/tools/fixtures/.+|app/Tests/(?:AgentTests|SharedTests|ShellTests)/.+\.swift')
    像测试的 = re.compile(r'(?:的测试|单元测试)\.\w+$|\.(?:test|spec)\.\w+$|(?:^|/)test_[^/]+\.py$|Tests?\.swift$')

    def test_都在有人跑的地方(self):
        """防：写了一份小测试，放错文件夹或者后缀写法不对，一直没有哪条命令带上它"""
        self.assertEqual([文件 for 文件 in 现有 if self.像测试的.search(文件) and not self.有人跑的.fullmatch(文件)], [])

    def test_工具的小测试_直接跑就真的跑(self):
        """防：末尾忘了写 unittest.main，跑它一条都没跑、照样算过"""
        self.assertEqual([文件.name for 文件 in (根 / '工具').glob('*的测试.py') if not re.search(r'^    unittest\.main\(', 文件.read_text(encoding='utf-8'), re.M)], [])


class 检查用到别处的文件(unittest.TestCase):
    """检查脚本用到自己文件夹外面的文件，改了那个文件也得挑到它。防：分份的办法放在网页那边，改了它只跑网页，插件没跑（2026-12-23）。"""
    哪里的 = {'web/checks/': ['网页'], '浏览器插件/检查/': ['插件', '插件连真后台'], '工具/全链路检查/': ['全链路', '真窗口']}
    用不着 = {('工具/打包应用.sh', '全链路')}   # 打成应用只在苹果机器上做，Linux 上的全链路走不到那一行

    def test_改了它们_挑得到用它的那几组(self):
        规则 = 挑检查.读清单(挑检查.清单.read_text(encoding='utf-8'))
        漏了, 用到 = set(), set()
        for 夹, 几部分 in self.哪里的.items():
            for 检查 in 现有:
                if not 检查.startswith(夹) or not 检查.endswith(('.sh', '.zsh', '.py', '.mjs', '.js')):
                    continue
                for 行 in 读(检查).splitlines():
                    if 行.strip().startswith(('#', '//')):
                        continue
                    for 头, 后半 in re.findall(r'(\$\{?(?:repo|root)\}?|\.\.(?:/\.\.)*)/([\w./-]+)', 行):
                        起 = 根 if 头.startswith('$') else (根 / 检查).parent / 头
                        文件 = os.path.relpath(os.path.normpath(起 / 后半), 根)
                        if 文件 not in 现有:
                            if not any(有.startswith(文件 + '/') for 有 in 现有):
                                continue   # 打包出来的、跑的时候才有的
                            文件 += '/没见过.x'
                        if 文件.startswith(夹):
                            continue
                        用到.add(文件)
                        挑到 = 挑检查.挑(规则, [文件])[0]
                        漏了 |= {'%s 用到 %s，改了它挑不到「%s」' % (检查, 文件, 部分)
                               for 部分 in 几部分 if 部分 not in 挑到 and (文件, 部分) not in self.用不着}
        self.assertIn('web/checks/lib/shares.zsh', 用到, '一个都没找到，多半是脚本里换了写法，这条在空转')
        self.assertEqual(sorted(漏了), [])


if __name__ == '__main__':
    unittest.main()
