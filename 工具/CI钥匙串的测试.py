"""全链路检查在 CI 里换钥匙串（工具/全链路检查/CI钥匙串.sh）：拿一个假的 security 命令跑，换回来以后默认钥匙串和名单都是好的；
全链路检查收尾要用的变量在挂收尾钩子之前都设过（没设过的，set -u 下收尾半路停下，钥匙串换不回来）。"""
import json
import os
import re
import subprocess
import tempfile
import unittest
from pathlib import Path

这里 = Path(__file__).resolve().parent
钥匙串脚本 = 这里 / '全链路检查' / 'CI钥匙串.sh'
全链路脚本 = 这里 / '全链路检查' / '跑检查.sh'

# 假的 security：名单和默认记在一个 JSON 里；删掉默认的那个钥匙串以后默认变空（真的 security 也这样，2026-11-20 CI 虚拟机就是这么丢的默认）
假security = r'''#!/usr/bin/env python3
import json, os, sys
from pathlib import Path
状态文件 = Path(os.environ['FAKE_KEYCHAIN_STATE'])
状态 = json.loads(状态文件.read_text())
参数 = sys.argv[1:]
def 存(): 状态文件.write_text(json.dumps(状态))
def 印(路径们):
    for 路径 in 路径们: print(f'    "{路径}"')
命令 = 参数[0]
if 命令 == 'list-keychains':
    if '-s' in 参数:
        状态['名单'] = 参数[参数.index('-s') + 1:]; 存()
    else:
        印(状态['名单'])
elif 命令 == 'default-keychain':
    if '-s' in 参数:
        状态['默认'] = 参数[参数.index('-s') + 1]; 存()
    elif 状态['默认'] is None:
        print('security: SecKeychainCopyDomainDefault user: A default keychain could not be found.', file=sys.stderr); sys.exit(1)
    else:
        印([状态['默认']])
elif 命令 == 'create-keychain':
    路径 = Path(参数[-1])
    if 路径.exists(): sys.exit(48)
    路径.write_text('钥匙串'); 状态['名单'].append(str(路径)); 存()
elif 命令 in ('set-keychain-settings', 'unlock-keychain'):
    if not Path(参数[-1]).exists(): sys.exit(50)
elif 命令 == 'delete-keychain':
    路径 = 参数[-1]
    if not Path(路径).exists(): sys.exit(50)
    Path(路径).unlink()
    状态['名单'] = [p for p in 状态['名单'] if p != 路径]
    if 状态['默认'] == 路径: 状态['默认'] = None
    存()
else:
    sys.exit(2)
'''

# 照全链路检查的样子：set -euo pipefail，出错就响的 ZERR；开着的时候记下默认和名单，再换回去
驱动 = r'''
set -euo pipefail
trap 'print -r -- "ZERR 响了"; exit 9' ZERR
source $1
ci_keychain_open $2
security default-keychain -d user | tr -d ' "' > $2/开着时的默认.txt
security list-keychains -d user | tr -d ' "' > $2/开着时的名单.txt
ci_keychain_close
'''


class 换钥匙串测试(unittest.TestCase):
    def 跑(self, 名单, 默认, 另有=()):
        """名单、默认里写 '登录'、'旧的' 这些代号；另有：要先摆出来的文件（代号）。回：(退出码, 输出, 开着时, 换回后, 代号表)"""
        目录 = tempfile.TemporaryDirectory()  # Mac 自带的 python3 是 3.9，没有 enterContext
        self.addCleanup(目录.cleanup)
        临时 = Path(目录.name)
        家 = 临时 / '家'
        (家 / 'Library' / 'Keychains').mkdir(parents=True)
        代号 = {
            '登录': 家 / 'Library' / 'Keychains' / 'login.keychain-db',
            '这回': 临时 / 'himind-e2e-check.AAAAAA' / 'ci.keychain-db',
            '旧的': 临时 / 'himind-e2e-check.OLDOLD' / 'ci.keychain-db',
            '用户另加的': 家 / 'Library' / 'Keychains' / '另一个.keychain-db',
        }
        代号['登录'].write_text('登录钥匙串')
        代号['这回'].parent.mkdir()
        for 名字 in 另有:
            代号[名字].parent.mkdir(parents=True, exist_ok=True)
            代号[名字].write_text('钥匙串')
        假命令 = 临时 / '假命令'
        假命令.mkdir()
        (假命令 / 'security').write_text(假security)
        (假命令 / 'security').chmod(0o755)
        状态 = 临时 / '状态.json'
        状态.write_text(json.dumps({'名单': [str(代号[n]) for n in 名单], '默认': str(代号[默认]) if 默认 else None}))
        环境 = dict(os.environ, PATH=f'{假命令}:{os.environ["PATH"]}', HOME=str(家), FAKE_KEYCHAIN_STATE=str(状态))
        结果 = subprocess.run(['zsh', '-f', '-c', 驱动, 'zsh', str(钥匙串脚本), str(代号['这回'].parent)],
                            env=环境, capture_output=True, text=True)
        反查 = {str(路径): 名字 for 名字, 路径 in 代号.items()}
        def 读(文件):
            return [反查.get(行, 行) for 行 in 文件.read_text().split()] if 文件.exists() else None
        开着时 = (读(代号['这回'].parent / '开着时的默认.txt'), 读(代号['这回'].parent / '开着时的名单.txt'))
        最后 = json.loads(状态.read_text())
        换回后 = (反查.get(最后['默认'], 最后['默认']), [反查.get(p, p) for p in 最后['名单']])
        return 结果.returncode, 结果.stdout + 结果.stderr, 开着时, 换回后, 代号

    def test_正常的时候用完换回登录钥匙串_临时的删掉(self):
        码, 输出, 开着时, 换回后, 代号 = self.跑(['登录'], '登录')
        self.assertEqual(码, 0, 输出)
        self.assertEqual(开着时, (['这回'], ['这回', '登录']))
        self.assertEqual(换回后, ('登录', ['登录']))
        self.assertFalse(代号['这回'].exists())

    def test_默认空了_名单挂着删掉的临时钥匙串_照样开得起来_换回登录钥匙串(self):
        # 防：2026-11-20 CI 虚拟机里碰到的样子，以前开头读默认就停、全链路一开头就没通过
        码, 输出, 开着时, 换回后, _ = self.跑(['旧的', '登录'], None)
        self.assertEqual(码, 0, 输出)
        self.assertEqual(开着时, (['这回'], ['这回', '登录']))
        self.assertEqual(换回后, ('登录', ['登录']))

    def test_上回被打断_临时钥匙串还在_默认指着它_换回登录钥匙串不再带着它(self):
        # 防：照抄开跑前的样子，前一回的临时钥匙串一直挂在名单里、当默认，等它被删掉默认就空了
        码, 输出, _, 换回后, _ = self.跑(['旧的', '登录'], '旧的', 另有=['旧的'])
        self.assertEqual(码, 0, 输出)
        self.assertEqual(换回后, ('登录', ['登录']))

    def test_用户另加的钥匙串照留_顺序和默认都不变(self):
        # 防：为了去掉检查自己的，把别的也清掉
        码, 输出, 开着时, 换回后, _ = self.跑(['登录', '用户另加的'], '用户另加的', 另有=['用户另加的'])
        self.assertEqual(码, 0, 输出)
        self.assertEqual(开着时[1], ['这回', '登录', '用户另加的'])
        self.assertEqual(换回后, ('用户另加的', ['登录', '用户另加的']))


def 没先设的(文本):
    """收尾（cleanup）里 stop 的那些进程号变量，在挂收尾钩子（trap cleanup）之前没设过的"""
    收尾 = re.search(r'^cleanup\(\) \{\n(.*?)^\}', 文本, re.M | re.S).group(1)
    钩子 = re.search(r"^trap '?cleanup\b", 文本, re.M).start()  # trap cleanup … 或 trap 'cleanup >&… ' …
    return [名字 for 名字 in dict.fromkeys(re.findall(r'stop "\$(\w+)"', 收尾))
            if not re.search(rf'^{名字}=""$', 文本[:钩子], re.M)]


class 收尾变量测试(unittest.TestCase):
    def test_全链路检查收尾要停的进程号_挂钩子之前都设过空(self):
        # 防：ai_pid 以前没先设，假 AI 服务起来之前出错时 set -u 让收尾在这儿停下，钥匙串没换回来、检查版的密钥没删
        self.assertEqual(没先设的(全链路脚本.read_text()), [])

    def test_查得出没先设的(self):
        样子 = 'a_pid=""\ncleanup() {\n  stop "$a_pid"\n  stop "$b_pid"\n}\ntrap cleanup EXIT\nb_pid=$!\n'
        self.assertEqual(没先设的(样子), ['b_pid'])


if __name__ == '__main__':
    unittest.main()
