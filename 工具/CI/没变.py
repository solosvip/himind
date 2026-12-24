#!/usr/bin/env python3
"""这一份检查要用的文件一个字没变、上回又是一次就过的，这回不再跑（2026-12-23）。

最常见的是 PR 排队等合：主线每进一个，后面的都要接一回主线、整套重跑，可跑的东西往往一个字没变。

  看 <名字>    每台一开工先叫，名字是工作流里那台的（「后台 3/7」）。算出这一份的钥匙，写进 GITHUB_OUTPUT：
               key 钥匙，read 写 yes 才许看上回的（写了「全跑」、手动开的、试跑的、点了重跑的、外人的 PR，都照跑）
  说 <找到的>  找到上回记的那一条以后叫：印一句「和哪一趟一样」，挂到检查页上，闸照它写进表里

钥匙 = 没变-名字-这一份用到的文件算出来的一串-机器系统的版本-哪一趟。前四段一样，就是同样的东西在同样的机器上过过。
- 哪些文件算这一份的：照 工具/按改动挑检查.txt，和「改了哪些文件才开这一组」同一份清单；清单里没写到的、写「全跑」的都算。
- 别的组的工作流不算。后台那几台还刨掉这台不编的测试文件。拿不准的一律算进去：多跑一回不要紧，少跑一回看不出来。
- 只记一次就过的：有偶发（重跑才过）、量不准的不记（跑检查.py 的 clean）。
「规则」要看历史，「截图」要和主线比、还看 PR 描述，这两组每回照跑。
要兼容 Python 3.9。小测试在 工具/CI没变的测试.py。
"""

import hashlib
import json
import os
import re
import subprocess
import sys
from pathlib import Path

这里 = Path(__file__).resolve().parent
sys.path[:0] = [str(这里), str(这里.parent)]
import 要不要跑  # noqa: E402

照跑的组 = ('规则', '截图')
后台测试 = 'app/Tests/AgentTests/'


def 组名(名字):
    return 名字.split(' ')[0]


def 写着这组(文字, 组):
    """这份工作流里有没有这一组：每一份的名字头一个词是组名。"""
    return any(行.startswith('    name: ') and 行.split()[1] == 组 for 行 in 文字.splitlines())


def 是它的(文件, 组, 规则, 挑, 读):
    if 文件.startswith('.github/workflows/'):
        return 写着这组(读(文件), 组)
    部分 = next((p for 位置, p in 规则 if 挑.对得上(位置, 文件)), None)
    return 部分 is None or '全跑' in 部分 or bool(set(部分) & set(要不要跑.组[组]))


def 不编的(名字):
    """后台那几台：别的台才编的测试文件。算不出来就一个都不刨。"""
    if 组名(名字) not in ('后台', '后台规模'):
        return set()
    import 跑Swift测试 as 跑
    后台 = 跑.照源码()[2]
    整份的, 小份的 = 跑.要编的(跑.哪份(名字.split()))
    return {str(文件.relative_to(跑.仓库)) for 文件 in 后台 if 文件 not in 整份的 | 小份的}


def 文件们():
    """[(路径, 内容的编号), …]：取代码取到的这一版，git 早就给每个文件的内容编好号了，不用再读一遍。"""
    出 = subprocess.run(('git', '-c', 'core.quotePath=false', 'ls-files', '-s'), capture_output=True, text=True, check=True).stdout
    return [(行.split('\t', 1)[1], 行.split()[0] + 行.split()[1]) for 行 in 出.splitlines()]


def 算(名字, 全部文件, 刨掉=(), 读=lambda 文件: Path(文件).read_text(encoding='utf-8')):
    """这一份用到的文件算成一串。"""
    挑 = 要不要跑.挑检查()
    规则 = 挑.读清单(挑.清单.read_text(encoding='utf-8'))
    料 = [名字] + ['%s %s' % (编号, 文件) for 文件, 编号 in sorted(全部文件)
                 if 文件 not in 刨掉 and 是它的(文件, 组名(名字), 规则, 挑, 读)]
    return hashlib.sha256('\n'.join(料).encode()).hexdigest()[:24]


def 系统(环境):
    """这台机器装的是哪一版系统。说不清的回空：不看、也不记。"""
    几样 = [环境.get(名, '') for 名 in ('ImageOS', 'RUNNER_ARCH', 'ImageVersion')]
    return '_'.join(几样) if all(几样) else ''


def 许看(事件名, 事件, 第几回):
    """上回过了的这回能不能不跑。回 ''（能）或者为什么不能。"""
    pr = 事件.get('pull_request') or {}
    if 事件名 != 'pull_request':
        return '不是 PR'
    if any(行.strip() == '全跑' for 行 in (pr.get('body') or '').splitlines()):
        return 'PR 描述里写了「全跑」'
    if 第几回 != '1':
        return '点了重跑'
    # 外人能在自己的 PR 里先改工作流、存一条假的，再改回来
    谁的 = ((pr.get('head') or {}).get('repo') or {}).get('full_name')
    if not 谁的 or 谁的 != (事件.get('repository') or {}).get('full_name'):
        return '外人的 PR，或者说不清是谁的'
    return ''


def 这回许看():
    事件 = json.loads(Path(os.environ['GITHUB_EVENT_PATH']).read_text(encoding='utf-8'))
    return 许看(os.environ.get('GITHUB_EVENT_NAME', ''), 事件, os.environ.get('GITHUB_RUN_ATTEMPT', ''))


def 哪一趟(钥匙):
    """钥匙最后一段是那一趟的编号。"""
    return '%s/%s/actions/runs/%s' % (os.environ.get('GITHUB_SERVER_URL', 'https://github.com'),
                                      os.environ.get('GITHUB_REPOSITORY', ''), 钥匙.rsplit('-', 1)[1])


def 份名(文字, 组):
    """这一组分几台，每台叫什么：「真窗口 1/1」；不分台的就是组名。照工作流里写的 share 数。"""
    段 = next(段 for 段 in re.split(r'(?m)^(?=  \w+:$)', 文字) if re.search(r'(?m)^    name: %s( |$)' % re.escape(组), 段))
    几台 = re.search(r'\n        share: \[([^\]]+)\]', 段)
    共 = len(几台[1].split(',')) if 几台 else 0
    return ['%s %d/%d' % (组, i, 共) for i in range(1, 共 + 1)] or [组]


def 记过的(名字, 串, 条们, 来处):
    """闸替苹果机器看：它自己在 Linux 上，不知道这回会分到哪一版系统，就照最近一回见到的那版算。
    条们是这个名字存过的 [{'key', 'ref'}, …]，新的在前；来处是这个 PR 看得到的分支。回找到的那条钥匙，没有回空。"""
    拆开 = [(条['key'].rsplit('-', 3), 条) for 条 in 条们 if 条['key'].startswith('没变-%s-' % 名字)]
    if not 拆开:
        return ''
    最近的系统 = 拆开[0][0][2]
    return next((条['key'] for (_, 哪串, 机器, _), 条 in 拆开 if 哪串 == 串 and 机器 == 最近的系统 and 条['ref'] in 来处), '')


def 写出(**几样):
    with open(os.environ['GITHUB_OUTPUT'], 'a', encoding='utf-8') as 出:
        出.writelines('%s=%s\n' % 一 for 一 in 几样.items())


def 看(名字):
    机器 = 系统(os.environ)
    if 组名(名字) in 照跑的组 or not 机器:
        print('这一份每回都跑' if 机器 else '说不清这台机器是哪一版系统，照跑')
        return 写出(key='', read='no')
    为什么照跑 = 这回许看()
    头 = '没变-%s-%s-%s-' % (名字, 算(名字, 文件们(), 不编的(名字)), 机器)
    print('钥匙：%s%s' % (头, '；%s，照跑' % 为什么照跑 if 为什么照跑 else ''))
    写出(key=头, read='no' if 为什么照跑 else 'yes')


def 说(找到的):
    print('━━ 要用的文件一个字没变，那回一次就过了，这回不跑：%s' % 哪一趟(找到的))
    print('::notice title=没变::%s' % 哪一趟(找到的))


if __name__ == '__main__':
    if len(sys.argv) != 3 or sys.argv[1] not in ('看', '说'):
        print(__doc__, file=sys.stderr)
        sys.exit(2)
    {'看': 看, '说': 说}[sys.argv[1]](sys.argv[2])
