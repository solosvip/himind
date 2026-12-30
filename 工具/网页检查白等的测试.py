"""网页检查等一样东西、等满时限也没等到：算没过；一串太长：检查页上报一句（web/checks/browserCheck.sh 的 ab、lap）；
一段停在半路：算没过（web/checks/lib/sections.zsh）。

2026-12-23：两处等的东西页面上根本不会出现，每回白等 25 秒；那几句都带着「>/dev/null || true」，检查照样过，
整份慢了一倍也没人看见。这里把入口里的那几个函数原样拿出来，配一个假的浏览器命令跑。
工具/跑检查.py 的「规则」会跑 工具/ 里所有「…的测试.py」。要兼容 Python 3.9。
"""
import os
import re
import subprocess
import tempfile
import unittest
from pathlib import Path

仓库 = Path(__file__).resolve().parent.parent
入口 = (仓库 / 'web' / 'checks' / 'browserCheck.sh').read_text(encoding='utf-8')


def 函数(名):
    """入口里的一个函数，原样；写成一行的、写成几行的都认"""
    找到 = re.search(rf'^{名}\(\) \{{(?:[^\n]*\}}|\n.*?^\}})\n', 入口, re.M | re.S)
    if not 找到:
        raise AssertionError(f'browserCheck.sh 里找不到 {名}()，改了名字的话这里一起改')
    return 找到[0]


def 跑(脚本, **环境):
    平时 = {名: 值 for 名, 值 in os.environ.items() if 名 != 'GITHUB_ACTIONS'}
    跑完 = subprocess.run(['zsh', '-f', '-c', 脚本], capture_output=True, encoding='utf-8', timeout=20, env={**平时, **环境})
    return 跑完.stdout, 跑完.stderr


假浏览器 = """
session=x
settle() { :; }
agent-browser() { [[ $1 != wait || $3 != *没有的* ]] }
"""


class 白等(unittest.TestCase):
    def test_等满了没等到_就算后面写着不管它_也印一行没过(self):
        出, 错 = 跑(假浏览器 + 函数('in_vain') + 函数('ab') + """
exec {aloud}>&1
ab wait --fn "有的" >/dev/null 2>&1 || true
ab wait --fn "没有的" >/dev/null 2>&1 || true
ab eval "没有的" >/dev/null 2>&1 || true
print 往下走
""")
        self.assertEqual(出, '✗ 白等了一回：等满时限也没等到 --fn 没有的\n往下走\n', 错)

    def test_领活跑的那一圈_开了那条口子(self):
        self.assertRegex(入口, r'(?m)^ +exec \{aloud\}>&1$', '不开它，白等的那行印不出来，等于没拦')


class 停在半路(unittest.TestCase):
    def 跑一段(self, 正文):
        with tempfile.TemporaryDirectory() as 夹:
            (Path(夹) / 'some.sh').write_text('if section 1 头一段; then\n%s\nfi\n' % 正文, encoding='utf-8')
            分段 = 仓库 / 'web' / 'checks' / 'lib' / 'sections.zsh'
            return 跑(f'''set -euo pipefail; here={夹}; source {分段}
( source_section some.1; print 跑完了 ) 2>&1 & wait $! && print 算过 || print 没过''')[0]

    def test_函数少给一个参数_后面的没查_算没过(self):
        """防：zsh 丢下后半段、照样往下走，十几条没查却一直是绿的"""
        出 = self.跑一段('say() { [[ $2 != held ]] || print 停住; }\nprint 头一条\nsay 一句\nprint 后面的')
        self.assertIn('✗ some.1 停在半路，后面的都没查', 出)
        self.assertTrue(出.endswith('没过\n'), 出)

    def test_好好跑完的照过(self):
        self.assertEqual(self.跑一段('print 头一条\n[[ a == b ]] || print 后面的'), '—— 第 1 段：头一段\n头一条\n后面的\n跑完了\n算过\n')


class 一串太长(unittest.TestCase):
    def 用了(self, 名, 几秒, **环境):
        return 跑(f'zmodload zsh/datetime\n{函数("lap")}\nlap_from=$(( EPOCHREALTIME - {几秒} ))\nlap {名}', **环境)[0]

    def test_超过三十五秒_检查页上报一句_短的不报(self):
        self.assertRegex(self.用了('knowledge.2', 40, GITHUB_ACTIONS='true'), r'⏱ knowledge\.2 用了 40\.\d 秒\n::notice title=一串太长::网页 knowledge\.2 一串就要 40 秒')
        self.assertNotIn('::notice', self.用了('knowledge.2', 30, GITHUB_ACTIONS='true'))

    def test_截图对比本来就长_本机跑也不报(self):
        self.assertNotIn('::notice', self.用了('compareMain', 400, GITHUB_ACTIONS='true'))
        self.assertNotIn('::notice', self.用了('knowledge.2', 40))


if __name__ == '__main__':
    unittest.main()
