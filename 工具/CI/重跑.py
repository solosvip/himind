#!/usr/bin/env python3
"""一版检查里没过的重跑，过了的不动。检查分在几份工作流里（检查*.yml），一份份去点容易漏掉那道闸，用这个一回办完。

  python3 工具/CI/重跑.py <分支>
先重跑没过的几份，等 GitHub 真的重新排上了，再重开「全部检查」那道闸：闸开早了会照旧的那次马上报红。
要兼容 Python 3.9。小测试在 工具/CI重跑的测试.py。
"""

import json
import re
import subprocess
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import 看检查  # noqa: E402

坏的 = ('failure', 'cancelled', 'timed_out', 'startup_failure')
闸那份 = '检查'


def 挑(回们):
    """从这一版的几回里挑：(要重跑的, 还没跑完、现在动不了的, 闸那一回)。同一份工作流只看最新一回。"""
    新 = {回['name']: 回 for 回 in sorted(回们, key=lambda 回: 回['id']) if re.match(r'检查(-|$)', 回['name'])}
    闸 = 新.pop(闸那份, None)
    没完 = [回 for 回 in 新.values() if 回['status'] != 'completed']
    要跑 = [回 for 回 in 新.values() if 回['status'] == 'completed' and 回['conclusion'] in 坏的]
    return 要跑, 没完, 闸


def gh(*参数):
    回 = subprocess.run(('gh',) + 参数, capture_output=True, text=True)
    if 回.returncode:
        sys.exit('✗ gh %s：%s' % (' '.join(参数[:3]), 回.stderr.strip()[-300:]))
    return 回.stdout


def main(参数):
    if len(参数) != 1:
        sys.exit('用法：python3 工具/CI/重跑.py <分支>')
    try:
        提交 = 看检查.停在哪(参数[0])
    except 看检查.问不到 as 错:
        sys.exit('✗ 没连上 GitHub，过一会儿再来：%s' % 错)
    if not 提交:
        sys.exit('GitHub 上没有 ' + 参数[0])

    def 看():
        return json.loads(gh('api', 'repos/{owner}/{repo}/actions/runs?per_page=50&head_sha=' + 提交))['workflow_runs']
    要跑, 没完, 闸 = 挑(看())
    if not 闸:
        sys.exit('这一版上没有「%s」那一回' % 闸那份)
    for 回 in 要跑:
        gh('run', 'rerun', str(回['id']), '--failed')
        print('重跑 %s（%d）' % (回['name'], 回['id']))
    for _ in range(20):
        还没排上 = [回['name'] for 回 in 看() if 回['id'] in {x['id'] for x in 要跑} and 回['status'] == 'completed']
        if not 还没排上:
            break
        time.sleep(2)
    if 没完:
        print('还在跑、现在动不了：%s。里面要是已经有没过的，等它跑完再来一次' % '、'.join(回['name'] for 回 in 没完))
    if 闸['status'] == 'completed' and 闸['conclusion'] != 'success':
        gh('run', 'rerun', str(闸['id']), '--failed')
        print('重开那道闸（%d）' % 闸['id'])
    elif not 要跑:
        print('没有要重跑的')


if __name__ == '__main__':
    main(sys.argv[1:])
