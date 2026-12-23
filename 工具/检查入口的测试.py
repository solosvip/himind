"""检查入口（工具/跑检查.sh）单独再跑一回时只跑没过的：「规则」只跑没过的那几个脚本，「插件」从没过的那一段接着跑，
偶发那条提醒写出是谁；一开头扫一遍旧临时。
搭一个小仓库：入口用真的，它叫的脚本全换成假的，每跑一回在账上记一笔，头几回不过是写好的。"""
import os
import re
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

这里 = Path(__file__).resolve().parent
假脚本 = '''import sys
from pathlib import Path
名, 账 = Path(__file__).stem, Path(__file__).resolve().parents[1] / '账'
with (账 / 名).open('a') as 写:
    写.write('.')
sys.exit(len((账 / 名).read_text()) <= {头几回不过})
'''


class 小仓库(unittest.TestCase):
    def setUp(self):
        放 = tempfile.TemporaryDirectory()
        self.addCleanup(放.cleanup)
        self.根 = Path(放.name)
        self.账 = self.根 / '账'
        self.账.mkdir()
        self.放一份('工具/跑检查.sh', (这里 / '跑检查.sh').read_text(encoding='utf-8'))
        self.放一份('工具/扫旧临时.py', 假脚本.format(头几回不过=0))

    def 放一份(self, 哪里, 写什么):
        (self.根 / 哪里).parent.mkdir(parents=True, exist_ok=True)
        (self.根 / 哪里).write_text(写什么, encoding='utf-8')

    def 跑(self, 哪一部分):
        # GITHUB_ACTIONS 不带进去：带着的话，里面这回的偶发会在真的 PR 上挂提醒
        环境 = {键: 值 for 键, 值 in os.environ.items() if 键 != 'GITHUB_ACTIONS'}
        结果 = subprocess.run(['zsh', str(self.根 / '工具' / '跑检查.sh'), 哪一部分], env=环境, capture_output=True, text=True, timeout=120)
        return 结果.returncode, 结果.stdout + 结果.stderr

    def 几回(self, *名字们):
        return [len((self.账 / 名).read_text()) if (self.账 / 名).exists() else 0 for 名 in 名字们]


class 规则那一段(小仓库):
    四样 = ('提交前检查', '甲的测试', '乙的测试', 'check')

    def 跑规则(self, **头几回不过):
        for 名 in ('工具/提交前检查', '工具/甲的测试', '工具/乙的测试', 'scripts/check'):
            self.放一份(f'{名}.py', 假脚本.format(头几回不过=头几回不过.get(Path(名).name, 0)))
        return self.跑('规则')

    def test_只重跑没过的那个_过了记成偶发写出是谁(self):
        退出码, 印的 = self.跑规则(乙的测试=1)
        self.assertEqual(退出码, 0, 印的)
        self.assertEqual(self.几回(*self.四样), [1, 1, 2, 1])
        self.assertIn('规则（乙的测试）第一回没过，单独再跑一回过了', 印的)
        # 一开头叫了「扫旧临时」：它在旁边跑，不等它，所以这里等一等
        到 = time.monotonic() + 60
        while self.几回('扫旧临时') == [0] and time.monotonic() < 到:
            time.sleep(0.05)
        self.assertEqual(self.几回('扫旧临时'), [1], '没扫旧临时')

    def test_前面的没过_后面的照跑_两回都没过才算没过(self):
        退出码, 印的 = self.跑规则(提交前检查=9, check=1)
        self.assertEqual(退出码, 1, 印的)
        self.assertEqual(self.几回(*self.四样), [2, 1, 1, 2])
        self.assertIn('━━ 没通过：规则', 印的)


class 插件那一段(小仓库):
    """各段换成假的；一段一段跑、记账、接着跑，用的是插件检查里真的那几行（从「一段一段跑」到最后）。"""

    def test_从没过的那一段接着跑(self):
        真的 = (这里.parent / '浏览器插件' / '检查' / '跑检查.sh').read_text(encoding='utf-8')
        接着的 = 真的[真的.index('# 一段一段跑'):]
        各段 = re.search(r'sections=\((.+?)\)', 接着的)[1].split()
        self.放一份('浏览器插件/检查/跑检查.sh', 'set -euo pipefail\nhere=${0:A:h}\nonly=${2-}\n' + 接着的)
        for 段 in 各段:
            self.放一份(f'浏览器插件/检查/{段}端到端.sh',
                      f'账="$here/../../账/{段}"\nprint -n . >>$账\n(( $(wc -c <$账) > {1 if 段 == "抖音" else 0} ))\n')
        退出码, 印的 = self.跑('插件')
        self.assertEqual(退出码, 0, 印的)
        self.assertEqual(dict(zip(各段, self.几回(*各段))), {段: 2 if 段 == '抖音' else 1 for 段 in 各段}, 印的)
        self.assertIn('插件（从抖音接着跑）第一回没过，单独再跑一回过了', 印的)


if __name__ == '__main__':
    unittest.main()
