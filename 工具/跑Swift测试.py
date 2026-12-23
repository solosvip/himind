#!/usr/bin/env python3
"""Swift 测试在 GitHub 的机器上怎么跑，工作流照下面这几个词叫。每台机器各跑一份，怎么分见 分Swift测试.py。

  还原时间           取好代码、取回上次的编译结果以后先跑：把 app/ 里每个文件的修改时间改成照内容定的。
                     编译器认修改时间，刚取的代码全是「现在」，不改就整个重编；照内容定，内容一样时间就一样，只编变了的
  备料               只在 Linux 上：取读写图片的 stb（版本和校验值写死，放 app/.build 里，跟着编译结果一起存）
  编                 外框、后台、共用、检查一起编好；最后一行印出编好的程序在哪（打包应用、全链路拿现成的用，不再各编各的）
  编 程序            只编外框和后台两个程序，不编检查（不跑 Swift 测试的机器用；参数一样，和上面那种共用一份编译结果）
  跑 2/3             跑第 2 份。没过的单独再跑一回，过了算偶发、大声标出来；这一份里有一条没跑到也算没过。
  跑 规模 2/3        规模和量速度分到三台上，跑第 2 台的（怎么分见 跑Swift规模.py）；不写 2/3 就在一台上挨着跑完
  跑 只在Mac         Linux 上跑不了的那些：外框的全部，和后台测试里圈在 #if os(macOS) 里的（名单从源码里认）
  跑 1/1 ShellTests  只跑名字这样开头的（只改了外框时）
  量用时 1/2         一条一条跑这一份，印出每组几秒，拿来更新 Swift测试用时.tsv

环境变量：HIMIND_SWIFT_BUILD_SYSTEM 用哪种编译方式（不写照这台 Xcode 的默认）；HIMIND_TEST_WIDTH 同时跑几条（默认 10：第 1 份在 4 个核的 Linux 上 4 条 41 秒、6 条 39、10 条 26、16 条 32）；
HIMIND_SCALE_KEEP 造好的五十万条放哪（工作流存进缓存，下回接着用）。
"""
import hashlib
import os
import re
import subprocess
import sys
import tempfile
import time
import urllib.request
from collections import defaultdict
from pathlib import Path

import 分Swift测试 as 分法
import 起Swift测试 as 起法
import 跑Swift规模 as 规模

工具 = Path(__file__).resolve().parent
仓库 = 工具.parent
应用 = 仓库 / 'app'
在CI = bool(os.environ.get('GITHUB_ACTIONS'))
# 不在普通的一份里跑的：量速度的两样要机器空着；规模那几组自己不开（要 HIMIND_LIST_SCALE），照样算在名单里、记成跳过
量速度的 = r'WindowRoutesTests[./]pushesNewItems|ListPageSpeedTests'
同时几条 = os.environ.get('HIMIND_TEST_WIDTH', '10')


def 还原时间(仓库=仓库):
    """修改时间 = 照 git 记的内容编号算一个固定的时刻（2001 到 2010 年之间）。不用提交时间：要带全部历史，两次提交落在同一秒还会认错。"""
    列 = subprocess.run(['git', '-C', str(仓库), 'ls-files', '-s', '-z', 'app'], check=True, stdout=subprocess.PIPE).stdout.decode()
    几个 = 0
    for 项 in filter(None, 列.split('\0')):
        头, 路径 = 项.split('\t', 1)
        时刻 = 1_000_000_000 + int(头.split()[1][:7], 16)
        文件 = 仓库 / 路径
        if 文件.is_file() and not 文件.is_symlink():
            os.utime(文件, (时刻, 时刻))
            几个 += 1
    return 几个


# stb：公有领域的单文件小库，Linux 上读写图片用（app/Linux/CLinux/images.c）。升级时三行一起换
图片库 = 'https://raw.githubusercontent.com/nothings/stb/21866938dc8288aec83f31bb02e655a0d3847cd7/'
图片库的文件 = {'stb_image.h': 'dfc2aadda6295f67f677587773f25e5bf8c8ad427ed0db7c518525c91e72e020',
          'stb_image_write.h': '5d89edc8bffd848f3e138b2a1dbec67aadbed591894bde16ade7c83dc233af9b'}


def 备料():
    放哪 = 应用 / '.build' / 'himind-linux' / 'stb'
    放哪.mkdir(parents=True, exist_ok=True)
    for 名, 该是 in 图片库的文件.items():
        文件 = 放哪 / 名
        if 文件.exists() and hashlib.sha256(文件.read_bytes()).hexdigest() == 该是:
            continue
        with urllib.request.urlopen(图片库 + 名, timeout=60) as 回:
            内容 = 回.read()
        if hashlib.sha256(内容).hexdigest() != 该是:
            raise SystemExit(f'下到的 {名} 和写死的 SHA256 对不上，不用')
        文件.write_bytes(内容)


def 编(只要程序=False):
    开始 = time.monotonic()
    子 = subprocess.Popen(['swift', 'build', *([] if 只要程序 else ['--build-tests']), '--explicit-target-dependency-import-check', 'error', *起法.swift参数()],
                         cwd=应用, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors='replace')
    编了, 读工具链 = defaultdict(int), None
    for 行 in 子.stdout:
        行 = 行.rstrip()
        读工具链 = 读工具链 or time.monotonic() - 开始
        if 找 := re.search(r'\bCompiling (\S+)', 行):
            编了[找[1]] += 1
        print(行, flush=True)
    码 = 子.wait()
    print(f'⏱ 编 用了 {time.monotonic() - 开始:.0f} 秒（第 {读工具链 or 0:.0f} 秒才印出第一行）；编了：' + ('、'.join(f'{名} {数}' for 名, 数 in 编了.items()) or '没有'), flush=True)
    if 码 == 0:
        print(起法.编好的在哪())
    return 码


def 名单(开头=''):
    全 = 分法.读名单(起法.列名单())
    留 = {组: [条 for 条 in 条们 if not re.search(量速度的, 条)] for 组, 条们 in 全.items() if 组.startswith(开头)}
    return {组: 条们 for 组, 条们 in 留.items() if 条们}


def 用时表():
    return 分法.读用时((工具 / 'Swift测试用时.tsv').read_text(encoding='utf-8'))


def 跑一份(第几, 共几, 开头=''):
    全 = 名单(开头)
    份们, 手上 = 分法.分(全, 用时表(), 共几)
    该跑 = {条 for 组 in 份们[第几 - 1] for 条 in 全[组]}
    print(f'━━ 第 {第几}/{共几} 份：{len(份们[第几 - 1])} 组 {len(该跑)} 条（全部 {len(全)} 组 {sum(map(len, 全.values()))} 条；'
          f'估 {"、".join(f"{秒:.0f}" for 秒 in 手上)} 格秒）', flush=True)
    return 收尾(*跑一段测试(该跑))


def 跑只在Mac的():
    """Linux 上跑不了的：外框的全部，加上后台测试里圈着「只在 Mac」的那几条（分Swift测试.只在Mac 从源码里认）。"""
    全 = {条 for 条们 in 名单().values() for 条 in 条们}
    圈着 = {f'AgentTests.{一}' for 文件 in sorted((应用 / 'Tests/AgentTests').rglob('*.swift')) for 一 in 分法.只在Mac(文件.read_text(encoding='utf-8'))}
    该跑 = {条 for 条 in 全 if 条.startswith('ShellTests.') or 分法.归一(条).split('(')[0] in 圈着}
    没找着 = sorted(圈着 - {条.split('(')[0] for 条 in 该跑})
    print(f'━━ 只在 Mac 跑的：外框 {len(该跑) - len(圈着) + len(没找着)} 条，后台圈着的 {len(圈着)} 条', flush=True)
    没过, 偶发 = 跑一段测试(该跑)
    return 收尾([f'{条}：圈在「只在 Mac」里，名单里却没有' for 条 in 没找着] + 没过, 偶发)


def 跑一段测试(该跑):
    """回（没过的，偶发的）。第一回没过的、程序崩的时候在跑的，单独再跑一回：过了算偶发。"""
    没过, 偶发 = [], []
    with tempfile.TemporaryDirectory() as 夹:
        开始 = time.monotonic()
        结果, 半路 = 起法.跑这些(该跑, Path(夹), {'SWT_EXPERIMENTAL_MAXIMUM_PARALLELIZATION_WIDTH': 同时几条})
        print(f'⏱ 测试 用了 {time.monotonic() - 开始:.0f} 秒', flush=True)
        坏 = {条 for 条, (过, _) in 结果.items() if 过 is False} | 半路
        没过 += [f'{条}：没跑到（半路停了，或者名字对不上）' for 条 in sorted(该跑 - set(结果) - 半路)]
        if 坏:
            print(f'━━ {len(坏)} 条第一回没过，单独再跑一回', flush=True)
            (Path(夹) / '再跑').mkdir()
            又, 又半路 = 起法.跑这些(坏, Path(夹) / '再跑')
            for 条 in sorted(坏):
                (偶发 if 又.get(条, (False, 0))[0] and 条 not in 又半路 else 没过).append(条)
    if 留下 := 临时留下的():
        没过.append(f'检查跑完在系统临时文件夹里留下了 {len(留下)} 个：{"、".join(留下[:5])}（建临时文件一律用 TestTemp.root）')
    return 没过, 偶发


def 临时留下的():
    夹 = Path(os.environ.get('TMPDIR') or tempfile.gettempdir())
    留 = []
    for 一 in 夹.glob('*'):
        if not re.match(r'(himind|semantic)-', 一.name) or re.match(r'himind-(后台-|检查版)', 一.name):
            continue
        if 号 := re.fullmatch(r'himind-tests-(\d+)', 一.name):
            try:
                os.kill(int(号[1]), 0)
                continue
            except OSError:
                pass
        留.append(一.name)
    return sorted(留)


def 收尾(没过, 偶发):
    for 条 in 偶发:
        print(f'⚠ 偶发：{条} 第一回没过，单独再跑一回过了（照规矩记一张待定）')
        if 在CI:
            print(f'::warning title=偶发没过::{条}')
    for 条 in 没过:
        print(f'✗ {条}')
        if 在CI:
            print(f'::error title=没过::{条}')
    print('━━ ' + (f'没通过：{len(没过)} 样' if 没过 else '全部通过'), flush=True)
    return 1 if 没过 else 0


def 量用时(第几, 共几):
    """一条一条跑，每条从开始到结束就是它自己的用时（同时跑的话，排队也算在里面，量不出来）。"""
    全 = 名单()
    我的 = 分法.分(全, 用时表(), 共几)[0][第几 - 1]
    with tempfile.TemporaryDirectory() as 夹:
        该跑 = {条 for 组 in 我的 for 条 in 全[组]}
        结果, _ = 起法.跑这些(该跑, Path(夹), 参数=['--no-parallel'])
    每组 = defaultdict(lambda: [0, 0.0])
    for 条, (过, 秒) in 结果.items():
        每组[分法.哪一组(条)][0] += 1
        每组[分法.哪一组(条)][1] += 秒
        if 秒 >= 3 or 过 is False:
            print(f'慢的\t{条}\t{秒:.1f}\t{"没过" if 过 is False else ""}')
    for 组, (几条, 秒) in sorted(每组.items()):
        print(f'用时\t{组}\t{几条}\t{秒:.2f}')
    漏 = 该跑 - set(结果)
    print(f'━━ 量了 {len(结果)} 条，加起来 {sum(秒 for _, 秒 in 结果.values()):.0f} 秒；没跑到 {len(漏)} 条 {sorted(漏)[:5]}')
    return 0


def 主(参数):
    if 参数[:1] == ['还原时间']:
        print(f'{还原时间()} 个文件的修改时间照内容定好了')
        return 0
    if 参数 == ['备料']:
        备料()
        return 0
    if 参数 in (['编'], ['编', '程序']):
        return 编(只要程序=len(参数) == 2)
    if 参数[:2] == ['跑', '规模'] and 参数[2:] in ([], ['1/3'], ['2/3'], ['3/3']):
        return 收尾(*规模.跑(int(参数[2][0]) if 参数[2:] else None))
    if 参数 == ['跑', '只在Mac']:
        return 跑只在Mac的()
    if len(参数) >= 2 and 参数[0] in ('跑', '量用时') and (找 := re.fullmatch(r'(\d+)/(\d+)', 参数[1])):
        第几, 共几 = int(找[1]), int(找[2])
        if 1 <= 第几 <= 共几:
            return 跑一份(第几, 共几, *参数[2:3]) if 参数[0] == '跑' else 量用时(第几, 共几)
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == '__main__':
    sys.exit(主(sys.argv[1:]))
