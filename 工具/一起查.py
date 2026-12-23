#!/usr/bin/env python3
"""几件一起查：排着队的几条分支接成一串，只拿最后那条整个查一遍，前面每一条就不用各查一遍了。

为什么：每个 PR 合并前都要查，一回 30～60 分钟；八九件排着队，一件一件查要大半天，还把整台电脑拖慢。
怎么接：第二条分支把第一条合进来，第三条把第二条合进来……最后那条的内容，就是几件都合完以后的 main。
  它全过了，把接在它里面的每一条分支的「内容号」（git 的 tree：文件一个字不差才一样）一起记下。
  轮到每一条自己的 PR 来查，内容号记过、要跑的部分都过了，就只跑「规则」（看这个 PR 自己的提交合不合规矩），别的不再跑第二遍。
  差一个字照旧整个查。每件事照旧一个 PR、一条版本条目、一个标签。
没全过的也不白跑：偶发没过、到点被停掉的那回，过了的几部分记在这一版自己名下，原样重跑时只跑剩下的；接在里面的分支要等全过了才记。

用法（工具/跑检查.sh 按改动 用它，只在 CI 里用；本机跑检查不看它）：
  python3 工具/一起查.py 还要跑 <部分…>            第一行印这回还要跑的部分（规则每回都跑），省掉了几部分的，后面再印一句为什么
  python3 工具/一起查.py 记下 "<一共要跑的>" <过了的…>   记下这回过了哪几部分；加上以前记的，一共要跑的都过了，接在里面的分支一起记
记在虚拟机里（~/himind-查过的，一个内容号一个文件，放 14 天），不进仓库；虚拟机重建了就从头查，不会放过没查的。
要兼容 Python 3.9（CI 虚拟机里是 3.9）。小测试在 工具/一起查的测试.py。
"""

import json
import os
import subprocess
import sys
import time
from pathlib import Path

放几天 = 14


def 放哪():
    return Path(os.environ.get('HIMIND_CHECKED_DIR') or Path.home() / 'himind-查过的')


def git(*参数):
    return subprocess.run(('git', '-c', 'core.quotePath=false') + 参数, capture_output=True, text=True, check=True).stdout.strip()


def 在里面(老, 新):
    """老的那个提交是不是已经包含在新的里面。"""
    return subprocess.run(('git', 'merge-base', '--is-ancestor', 老, 新), capture_output=True).returncode == 0


def 内容号(提交='HEAD'):
    return git('rev-parse', 提交 + '^{tree}')


def 接在里面的():
    """GitHub 上的分支里，已经合进这一版、又还没进 main 的：[(分支名, 内容号)…]。"""
    出 = []
    for 行 in git('for-each-ref', '--format=%(refname) %(objectname)', 'refs/remotes/origin').splitlines():
        名, 提交 = 行.rsplit(' ', 1)
        名 = 名[len('refs/remotes/origin/'):]
        if 名 in ('main', 'HEAD') or not 在里面(提交, 'HEAD') or 在里面(提交, 'origin/main'):
            continue
        出.append((名, 内容号(提交)))
    return 出


def 读(号):
    """这个内容号记过什么；没记过、记坏了都是空的。"""
    try:
        记 = json.loads((放哪() / (号 + '.json')).read_text(encoding='utf-8'))
        return 记 if isinstance(记['跑过'], list) else {}
    except (OSError, ValueError, KeyError, TypeError):
        return {}


def 差哪几部分(要跑, 跑过):
    """「应用」里已经有外框那块，跑过应用就算跑过外框。"""
    有 = set(跑过) | ({'外框'} if '应用' in 跑过 else set())
    return [部分 for 部分 in 要跑 if 部分 not in 有]


def 还要跑(要跑):
    """(这回还要跑的, 给人看的一句)。没省掉哪一部分的不说话。"""
    记 = 读(内容号())
    差 = set(差哪几部分(要跑, 记.get('跑过', []))) | {'规则'}
    if '后台规模' in 差:
        差.add('规模准备')  # 后台规模接着用它造好的五十万条
    剩 = [部分 for 部分 in 要跑 if 部分 in 差] or ['规则']
    省 = [部分 for 部分 in 要跑 if 部分 not in 剩]
    if not 省:
        return 剩, ''
    说 = '内容和 %s 那回（%s）一个字不差' % (记.get('哪天'), 记.get('哪一回'))
    if 记.get('分支'):
        说 += '，是和「%s」接成一串一起查的' % 记.get('那一版')
    return 剩, '%s，那回过了的不再跑第二遍：%s；这回跑：%s' % (说, '、'.join(省), '、'.join(剩))


def 记下(一共, 过了):
    """记下这一版过了哪几部分，返回 (还差哪几部分, 一起记了的分支)。顺手扫掉放久了的。"""
    夹 = 放哪()
    夹.mkdir(parents=True, exist_ok=True)
    for 旧 in 夹.glob('*.json'):
        if time.time() - 旧.stat().st_mtime > 放几天 * 86400:
            旧.unlink()
    回 = os.environ.get('GITHUB_RUN_ID')
    这回 = '%s/%s/actions/runs/%s' % (os.environ.get('GITHUB_SERVER_URL', ''), os.environ.get('GITHUB_REPOSITORY', ''), 回) if 回 else '本机'
    自己 = 内容号()
    跑过 = sorted(set(读(自己).get('跑过', [])) | set(过了))
    差 = 差哪几部分(一共, 跑过)
    分支们 = [] if 差 else 接在里面的()
    记 = {'哪一回': 这回, '哪天': time.strftime('%Y-%m-%d %H:%M'), '那一版': git('log', '-1', '--no-merges', '--format=%s'), '跑过': 跑过}
    for 分支, 号 in [(None, 自己)] + [(分支, 号) for 分支, 号 in 分支们 if 号 != 自己]:
        (夹 / (号 + '.json')).write_text(json.dumps(dict(记, 分支=分支), ensure_ascii=False, indent=1) + '\n', encoding='utf-8')
    return 差, [分支 for 分支, _ in 分支们]


def main(参数):
    if len(参数) < 2 or 参数[0] not in ('还要跑', '记下'):
        sys.exit('用法：python3 工具/一起查.py 还要跑 <部分…>｜记下 "<一共要跑的>" <过了的…>')
    if 参数[0] == '还要跑':
        剩, 说 = 还要跑(参数[1:])
        print(' '.join(剩) + ('\n' + 说 if 说 else ''))
        return
    差, 分支们 = 记下(参数[1].split(), 参数[2:])
    if 差:
        print('记下了：这一版过了 %s；原样重跑时只跑剩下的：%s' % ('、'.join(参数[2:]), '、'.join(差)))
    else:
        print('记下了：这一版%s查过了' % ('' if not 分支们 else '，和接在它里面的 %s，' % '、'.join(分支们)))


if __name__ == '__main__':
    main(sys.argv[1:])
