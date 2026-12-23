"""把编好的 Swift 测试起起来、收结果（跑Swift测试.py 用）。哪台跑哪几组不归这里管，见 分Swift测试.py。

- Linux 上直接跑编好的测试程序（app/.build/out/Products/Debug-linux-…/<模块>-test-runner），不经 `swift test`：
  它每回要把整套工具链读进来、再问一遍怎么编，一条测试没跑先花掉十几秒；测试起的程序没收干净时，它还会一直等着、退不出来。
- Mac 上照旧 `swift test`。
- 结果从「事件」里收：测试程序每开始、跑完一条就往文件里添一行。半路崩了，前面跑完的照样算数，知道崩的时候在跑哪几条；
  还没轮到的接着再起一回跑完，不会一条崩了、后面两百条都成了「没跑到」。
"""
import json
import os
import re
import subprocess
import sys
from pathlib import Path

import 分Swift测试 as 分法

工具 = Path(__file__).resolve().parent
应用 = 工具.parent / 'app'
最多几回 = 6


def swift参数():
    """编和跑要写一样的参数：不一样时 SwiftPM 当成另一种编法，从头再编。索引、调试信息检查用不着，不写省时间也省缓存。
    C 写的库（压 WebP 的、读写图片的）开优化编：不开时压一张图慢好几倍，下载图片那几组全耗在这上面。"""
    方式 = os.environ.get('HIMIND_SWIFT_BUILD_SYSTEM')
    return (['--build-system', 方式] if 方式 else []) + ['--manifest-cache', 'local', '--disable-index-store', '-debug-info-format', 'none',
                                                                 '-Xcc', '-O2']


def 编好的在哪():
    """Linux 上固定在这；Mac 上问 SwiftPM（两种编译方式放的地方不一样）。"""
    if sys.platform == 'linux':
        for 夹 in sorted((应用 / '.build/out/Products').glob('Debug-linux-*')):
            return 夹
    return Path(出(['swift', 'build', *swift参数(), '--show-bin-path']).strip().splitlines()[-1])


def 出(命令):
    return subprocess.run(命令, cwd=应用, check=True, stdout=subprocess.PIPE, text=True).stdout


def 测试程序():
    """{模块: 编好的测试程序}；Mac 上是空的（经 swift test）。"""
    if sys.platform != 'linux':
        return {}
    找到 = {文件.name[:-len('-test-runner')]: 文件 for 文件 in sorted(编好的在哪().glob('*-test-runner'))}
    if not 找到:
        raise SystemExit(f'✗ {编好的在哪()} 里没有编好的测试程序，先跑「编」')
    return 找到


直接跑 = ['--testing-library', 'swift-testing']


def 列名单():
    """每个模块印的测试名单，连在一起。"""
    if 程序们 := 测试程序():
        return '\n'.join(出([str(程序), '--list-tests', *直接跑]) for 程序 in 程序们.values())
    return 出(['swift', 'test', 'list', '--skip-build', *swift参数()])


def 起(参数, 环境=None, 写到=None, 模块='AgentTests'):
    """经「盯着跑」跑一段：三分钟一行输出都没有就印出卡在哪条、停掉。写到：同时跑的几路先写进文件，完了再整段印。"""
    程序们 = 测试程序()
    命令 = [str(程序们[模块]), *直接跑] if 程序们 else ['swift', 'test', '--skip-build', '--ignore-lock', *swift参数()]
    命令 = [sys.executable, str(工具 / '盯着跑.py'), '180', '--', *命令, *参数]
    return subprocess.run(命令, cwd=应用, env={**os.environ, **(环境 or {})}, stdout=写到, stderr=subprocess.STDOUT if 写到 else None).returncode


def 读事件(文字):
    """测试程序边跑边记的事件 → ({条: (过没过, 几秒)}，跳过的过没过是 None；{开始了没跑完的条})。"""
    开始, 结果, 坏 = {}, {}, set()
    for 行 in 文字.splitlines():
        try:
            记 = json.loads(行)
        except ValueError:
            continue  # 崩的那一刻可能只写了半行
        事 = 记.get('payload', {})
        号 = 事.get('testID')
        if 记.get('kind') != 'event' or not 号:
            continue
        条 = 分法.归一(re.sub(r'/[^/]+\.swift:\d+:\d+$', '', 号))
        if '(' not in 条:
            continue  # 一整组的开始、结束
        时 = 事.get('instant', {}).get('absolute', 0)
        种 = 事.get('kind')
        if 种 == 'testStarted':
            开始[条] = 时
        elif 种 == 'issueRecorded':
            问题 = 事.get('issue', {})
            if not 问题.get('isKnown') and 问题.get('severity', 'error') == 'error':
                坏.add(条)
        elif 种 == 'testSkipped':
            结果[条] = (None, 0.0)
        elif 种 in ('testEnded', 'testCancelled'):
            结果[条] = (条 not in 坏, 时 - 开始.get(条, 时))
    return 结果, set(开始) - set(结果)


def 跑这些(该跑, 夹, 环境=None, 参数=()):
    """该跑：条的名字（分法.归一 过的）。回 ({条: (过没过, 几秒)}, 程序崩或停下时正在跑的条)。没轮到的接着再起一回，直到都跑过或没有进展。"""
    全, 半路 = {}, set()
    for 模块 in sorted({条.split('.')[0] for 条 in 该跑}) if 测试程序() else ['']:
        剩 = {条 for 条 in 该跑 if 条.startswith(模块 + '.' if 模块 else '')}
        for 第几回 in range(最多几回):
            文件 = 夹 / f'事件-{模块}-{第几回}.jsonl'
            起(['--filter', 分法.筛选这些(剩), '--event-stream-output-path', str(文件), *参数], 环境, 模块=模块)
            结果, 没完 = 读事件(文件.read_text(encoding='utf-8', errors='replace') if 文件.exists() else '')
            全.update(结果)
            没完 &= 剩
            半路 |= 没完
            后来 = 剩 - set(结果) - 没完
            if 没完:
                print(f'━━ 测试程序半路没了，当时在跑的 {len(没完)} 条等下单独再跑；还没轮到的 {len(后来)} 条接着跑：{"、".join(sorted(没完))}', flush=True)
            if not 后来 or 后来 == 剩:
                break
            剩 = 后来
    return 全, 半路
