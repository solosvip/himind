#!/usr/bin/env python3
"""Swift 测试在 GitHub 的机器上怎么跑，工作流照下面这几个词叫。每台机器各跑一份，怎么分见 分Swift测试.py。

  还原时间           取好代码、取回上次的编译结果以后先跑：把 app/ 里每个文件的修改时间改成照内容定的。
                     编译器认修改时间，刚取的代码全是「现在」，不改就整个重编；照内容定，内容一样时间就一样，只编变了的
  备料               只在 Linux 上：取读写图片的 stb（版本和校验值写死，放 app/.build 里，跟着编译结果一起存）
  只留 2/3           编之前叫：这台机器只编第 2 份要的测试文件，借来的只留小工具，别的改名成「….swift.别份」（怎么挑见 挑Swift测试文件.py）。
                     也能写 只留 规模 2/3、只留 只在Mac，或者工作流里那台的名字（只留 后台 2/7、只留 后台规模 2/3）；只留 全部 是都改回来
  编                 外框、后台、共用、检查一起编好；最后一行印出编好的程序在哪（打包应用、全链路拿现成的用，不再各编各的）
  编 测试            只在 Linux 上：只编测试和测试要的，不出后台那个程序（只跑测试的机器用，少编一遍后台）。
                     后面带上那台的名字（编 测试 后台 3/7），这台没分到「共用」那几组检查的，那几份也不编，少等四五秒
  编 程序            只编外框和后台两个程序，不编检查（不跑 Swift 测试的机器用；参数一样，和上面那种共用一份编译结果）
  跑 2/3             跑第 2 份。没过的单独再跑一回，过了算偶发、大声标出来；这一份里有一条没跑到也算没过。
  跑 规模 2/3        规模和量速度分到三台上，跑第 2 台的（怎么分见 跑Swift规模.py）；不写 2/3 就在一台上挨着跑完
  跑 只在Mac         Linux 上跑不了的那些：外框的全部，和后台测试里圈在 #if os(macOS) 里的（名单从源码里认）
  跑 1/1 ShellTests  只跑名字这样开头的（只改了外框时）
  量用时 1/2         一条一条跑这一份，印出每组几秒，拿来更新 Swift测试用时.tsv
  重分 7             每组归哪台是写死在 Swift测试用时.tsv 里的，台数变了、分得不匀了才重算一回写回去（只算，不跑测试）。
                     重分以后头一趟每台都要多编半分钟

环境变量：HIMIND_SWIFT_BUILD_SYSTEM 用哪种编译方式（不写照这台 Xcode 的默认）；HIMIND_TEST_WIDTH 同时跑几条
（默认 Linux 10、Mac 6：第 1 份在 4 个核的 Linux 上 4 条 41 秒、6 条 39、10 条 26、16 条 32；Mac 上还没比过）；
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
import 挑Swift测试文件 as 挑
import 起Swift测试 as 起法
import 跑Swift规模 as 规模

工具 = Path(__file__).resolve().parent
仓库 = 工具.parent
应用 = 仓库 / 'app'
在CI = bool(os.environ.get('GITHUB_ACTIONS'))
# 不在普通的一份里跑的：量速度的几样要机器空着（和别的挤在一台，差一点点就超线）；规模那几组自己不开（要 HIMIND_LIST_SCALE），照样算在名单里、记成跳过
量速度的 = r'WindowRoutesTests[./]pushesNewItems|ExtractTests[./]staysQuickWithAQueue|ListPageSpeedTests|Knowledge(?:Find)?ScaleTests'
# 自己把处理器占满的：单独跑 1 秒，和别的挤在一起要二十到五十秒，同一台上两百条全跟着慢（2026-12-23「后台 4/7」）。等别的跑完再跑
占满机器的 = r'CancelRightAwayTests'
同时几条 = os.environ.get('HIMIND_TEST_WIDTH', '10' if sys.platform == 'linux' else '6')


def 还原时间(仓库=仓库):
    """修改时间 = 照 git 记的内容编号算一个固定的时刻（2001 到 2010 年之间）。不用提交时间：要带全部历史，两次提交落在同一秒还会认错。"""
    列 = subprocess.run(['git', '-C', str(仓库), 'ls-files', '-s', '-z', 'app'], check=True, stdout=subprocess.PIPE).stdout.decode()
    几个 = 0
    for 项 in filter(None, 列.split('\0')):
        头, 路径 = 项.split('\t', 1)
        时刻 = 1_000_000_000 + int(头.split()[1][:7], 16)
        文件 = 仓库 / 路径
        if 挑.摘过(文件):  # 字和原样的不一样了，时间也要错开：不然上一回编过整份的，这一回认成没变
            时刻 += 300_000_000
        if 文件.is_file() and not 文件.is_symlink():
            os.utime(文件, (时刻, 时刻))
            几个 += 1
    return 几个


# stb：公有领域的单文件小库，Linux 上读写图片用（app/Linux/CLinux/images.c）。升级时三行一起换
图片库的版本 = '21866938dc8288aec83f31bb02e655a0d3847cd7'
图片库 = [f'https://raw.githubusercontent.com/nothings/stb/{图片库的版本}/', f'https://cdn.jsdelivr.net/gh/nothings/stb@{图片库的版本}/']
图片库的文件 = {'stb_image.h': 'dfc2aadda6295f67f677587773f25e5bf8c8ad427ed0db7c518525c91e72e020',
          'stb_image_write.h': '5d89edc8bffd848f3e138b2a1dbec67aadbed591894bde16ade7c83dc233af9b'}


def 备料():
    放哪 = 应用 / '.build' / 'himind-linux' / 'stb'
    放哪.mkdir(parents=True, exist_ok=True)
    for 名, 该是 in 图片库的文件.items():
        文件 = 放哪 / 名
        if 文件.exists() and hashlib.sha256(文件.read_bytes()).hexdigest() == 该是:
            continue
        内容 = 下(名)
        if hashlib.sha256(内容).hexdigest() != 该是:
            raise SystemExit(f'下到的 {名} 和写死的 SHA256 对不上，不用')
        文件.write_bytes(内容)


def 下(名):
    """两个源轮着试，连不上 5 秒就换。有一台机器连不上头一个源，等满 60 秒也不换，四分多钟没往下走（2026-12-23）。"""
    for 源 in 图片库 * 3:
        try:
            with urllib.request.urlopen(源 + 名, timeout=5) as 回:
                return 回.read()
        except OSError as 错:
            print(f'下 {源 + 名} 没成，换一个源：{错}', flush=True)
    raise SystemExit(f'{名} 两个源各试了三回都没下到')


def 干净环境():
    """编的时候只带这几样。SwiftPM 把全部环境变量都算进「Package.swift 编没编过」的钥匙里，GitHub 每趟都换几个编号，
    带着它们就趟趟认不上、把 Package.swift 重编一遍（我们的和 libwebp 的各一遍，冷机器上 6～13 秒）。"""
    return {名: os.environ[名] for 名 in ('PATH', 'HOME', 'USER', 'LANG', 'LC_ALL', 'TMPDIR', 'DEVELOPER_DIR', 'SDKROOT') if 名 in os.environ}


def 有共用的(词):
    """这台分没分到 SharedTests 里的组。那几组加起来跑不到 0.1 秒，编要四五秒，还排在最后、别的都编完了干等它。"""
    if 词[0] == '后台规模':
        return False
    第几, 共几 = map(int, 词[1].split('/'))
    return any(组.startswith('SharedTests.') for 组 in 分好的份(共几)[1][第几 - 1])


def 编(只要='', *哪台):
    开始 = time.monotonic()
    只编后台的 = bool(哪台) and not 有共用的(哪台)
    if 只编后台的:  # 以前编的那份留着的话，名单里还有它，里面的组改了名就当成「多出来的」
        for 旧的 in (应用 / '.build/out/Products').glob('*/SharedTests-test-runner'):
            旧的.unlink()
    环境 = {**干净环境(), **({'HIMIND_TESTS_ONLY': 'AgentTests' if 只编后台的 else '1'} if 只要 == '测试' else {})}
    子 = subprocess.Popen(['swift', 'build', *([] if 只要 == '程序' else ['--build-tests']), '--explicit-target-dependency-import-check', 'error', *起法.swift参数()],
                         cwd=应用, env=环境, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors='replace')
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


表文件 = 工具 / 'Swift测试用时.tsv'


def 用时表():
    return 分法.读用时(表文件.read_text(encoding='utf-8'))


def 照源码(系统='Linux' if sys.platform == 'linux' else 'macOS'):
    """后台、共用两组测试，不用编就从源码里列出来。回（{组: [条, …]}，{组: {文件, …}}，后台测试的 {文件: 源码}）。"""
    组们, 在哪, 认不全 = {}, {}, []
    后台 = 挑.读源码(应用 / 'Tests/AgentTests')
    for 模块, 源码们 in (('AgentTests', 后台), ('SharedTests', 挑.读源码(应用 / 'Tests/SharedTests'))):
        几组, 哪几个, 不全 = 挑.认条(源码们, 模块, 系统)
        组们.update(几组)
        在哪.update(哪几个)
        认不全 += 不全
    if 认不全:
        raise SystemExit('这几个文件里的测试没认全（@Test 后面没找到 func），不能分份：' + '、'.join(文件.name for 文件 in 认不全))
    return 组们, 在哪, 后台


def 分好的份(共几):
    """每台机器各自算，算出来都一样。回（{组: [条, …]}，每份的组，每份大概几秒，每份的后台测试文件）。"""
    组们, 在哪, 后台 = 照源码()
    return 组们, *挑.分份(组们, 在哪, 后台, 用时表(), 共几, 分法.读分台(表文件.read_text(encoding='utf-8'), 共几))


def 重分(共几):
    """照 Linux 上跑的那些分（这几台都是 Linux）。表里原来的几条、几秒不动，只写最后一列；没量过的组添在后面，几秒写「-」。"""
    组们, 在哪, 后台 = 照源码('Linux')
    份们, 手上, _ = 挑.分份(组们, 在哪, 后台, 用时表(), 共几)
    归 = {组: f'{第几}/{共几}' for 第几, 份 in enumerate(份们, 1) for 组 in 份}
    最闲的 = f'{手上.index(min(手上)) + 1}/{共几}'
    归 |= {组: 最闲的 for 组 in 归 if 组.startswith('SharedTests.')}  # 放一起，别的台就不用编它们（见 有共用的）
    行们 = 表文件.read_text(encoding='utf-8').splitlines()
    新的 = [行 if 行.startswith('#') else '\t'.join(行.split('\t')[:3] + [归.pop(行.split('\t')[0], '-')]) for 行 in 行们]
    新的 += [f'{组}\t{len(组们[组])}\t-\t{台}' for 组, 台 in sorted(归.items())]
    表文件.write_text('\n'.join(新的) + '\n', encoding='utf-8')
    print('分好了，每台大概几格秒：' + '、'.join(f'{秒:.0f}' for 秒 in 手上))
    return 0


def 分得不匀(手上):
    """最忙的一台比平均多出三成以上：新加的测试把写死的分工压偏了，该重分了。"""
    return max(手上) > sum(手上) / len(手上) * 1.3


def 哪份(词):
    """工作流里那台的名字，写成「只留」认的样子：「后台 3/7」是 3/7，「后台规模 1/3」是 规模 1/3。"""
    return (['规模'] if 词[0] == '后台规模' else []) + 词[1:] if 词[:1] in (['后台'], ['后台规模']) else 词


def 要编的(哪份):
    """这台机器要编的后台测试文件：（整份的, 只要里头小工具的）。"""
    组们, 在哪, 后台 = 照源码()
    if 哪份 == ['全部']:
        return set(后台), set()
    if 哪份 == ['只在Mac']:
        # 写着「只在哪边」的文件，Mac 上那一半也只有这台编得到
        整份的 = {文件 for 文件, 源码 in 后台.items() if re.search(r'#(?:else)?if\b.*\bos\(', 源码)}
    elif 哪份[0] == '规模':
        整份的 = {文件 for 组 in 规模.用到的组(int(哪份[1][0])) for 文件 in 在哪[f'AgentTests.{组}']}
    else:
        第几, 共几 = map(int, 哪份[0].split('/'))
        return 分好的份(共几)[3][第几 - 1]
    return 整份的, 挑.连带(挑.谁用谁(后台), 整份的)


def 只留(哪份):
    """编之前叫。后台测试的文件只留这台要的，共用、外框的不多，照旧全编。"""
    后台, 要的 = 照源码()[2], 要编的(哪份)
    print(f'━━ 后台测试 {len(后台)} 个文件，这台编 {挑.只留(后台, *要的)} 个：{len(要的[0])} 个整份，{len(要的[1])} 个是借来的帮手')
    return 0


def 跑一份(第几, 共几):
    组们, 份们, 手上, _ = 分好的份(共几)
    编出来的 = 名单()
    我的 = {组: 组们[组] for 组 in 份们[第几 - 1]}
    该跑 = {条 for 组 in 我的 for 条 in 编出来的.get(组, [])}
    print(f'━━ 第 {第几}/{共几} 份：{len(我的)} 组 {len(该跑)} 条（全部 {len(组们)} 组 {sum(map(len, 组们.values()))} 条；'
          f'估 {"、".join(f"{秒:.0f}" for 秒 in 手上)} 格秒）', flush=True)
    if 第几 == 1 and 分得不匀(手上) and 在CI:
        print('::warning title=后台分得不匀::最忙的一台比平均多三成以上，跑一回 python3 工具/跑Swift测试.py 重分 ' + str(共几))
    没认出来 = [f'{组}：编好的程序里有，照源码没认出来' for 组 in sorted(编出来的.keys() - 组们.keys()) if not 组.startswith('ShellTests')]
    没过, 偶发 = 跑一段测试(该跑)
    return 收尾(没认出来 + [错 for 错 in 挑.对名单(我的, 编出来的) if not re.search(量速度的, 错)] + 没过, 偶发)


def 跑外框的(开头):
    全 = 名单(开头)
    if not 全:  # 名字写错了，或者这台没编那个文件：一条没跑不能算过
        return 收尾([f'编好的程序里没有名字以「{开头}」开头的测试'], [])
    return 收尾(*跑一段测试({条 for 条们 in 全.values() for 条 in 条们}))


def 跑只在Mac的():
    """Linux 上跑不了的：外框的全部，加上后台测试里圈着「只在 Mac」的那几条（挑Swift测试文件.列条 从源码里认）。"""
    全 = {条 for 条们 in 名单().values() for 条 in 条们}
    圈着 = {f'AgentTests.{组}.{函数}' for 源码 in 挑.读源码(应用 / 'Tests/AgentTests').values()
          for 组, 函数, 只在 in 挑.列条(源码) if 只在 == 'macOS'}
    该跑 = {条 for 条 in 全 if 条.startswith('ShellTests.') or 分法.归一(条).split('(')[0] in 圈着}
    没找着 = sorted(圈着 - {条.split('(')[0] for 条 in 该跑})
    print(f'━━ 只在 Mac 跑的：外框 {len(该跑) - len(圈着) + len(没找着)} 条，后台圈着的 {len(圈着)} 条', flush=True)
    没过, 偶发 = 跑一段测试(该跑)
    return 收尾([f'{条}：圈在「只在 Mac」里，名单里却没有' for 条 in 没找着] + 没过, 偶发)


def 先后(该跑):
    """分成（一起跑的，等它们跑完再跑的）。"""
    最后 = {条 for 条 in 该跑 if re.search(占满机器的, 条)}
    return 该跑 - 最后, 最后


def 跑一段测试(该跑):
    """回（没过的，偶发的）。第一回没过的、程序崩的时候在跑的，单独再跑一回：过了算偶发。"""
    没过, 偶发 = [], []
    with tempfile.TemporaryDirectory() as 夹:
        开始, 结果, 半路 = time.monotonic(), {}, set()
        for 第几, 这些 in enumerate(filter(None, 先后(该跑))):
            (Path(夹) / str(第几)).mkdir()
            这回, 这回半路 = 起法.跑这些(这些, Path(夹) / str(第几), {'SWT_EXPERIMENTAL_MAXIMUM_PARALLELIZATION_WIDTH': 同时几条})
            结果 |= 这回
            半路 |= 这回半路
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
    留, 没人管 = [], 起法.没人管的测试夹()
    for 一 in 夹.glob('*'):
        if not re.match(r'(himind|semantic)-', 一.name) or re.match(r'himind-(后台-|检查版|shots$)', 一.name):
            continue
        if re.fullmatch(r'himind-tests-\d+', 一.name) and 一 not in 没人管:
            continue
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
    我的 = [组 for 组 in 分好的份(共几)[1][第几 - 1] if 组 in 全]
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
    if 参数[:1] == ['只留']:
        参数 = ['只留'] + 哪份(参数[1:])
    if 参数[:1] == ['还原时间']:
        print(f'{还原时间()} 个文件的修改时间照内容定好了')
        return 0
    if len(参数) == 2 and 参数[0] == '重分' and 参数[1].isdigit() and int(参数[1]) > 0:
        return 重分(int(参数[1]))
    if 参数 == ['备料']:
        备料()
        return 0
    if 参数 in (['编'], ['编', '程序'], ['编', '测试']) or (参数[:2] == ['编', '测试'] and re.fullmatch(r'后台(规模)? \d+/\d+', ' '.join(参数[2:]))):
        return 编(*参数[1:])
    if 参数[:1] == ['只留'] and re.fullmatch(r'全部|只在Mac|规模 [123]/3|\d+/\d+', ' '.join(参数[1:])):
        return 只留(参数[1:])
    if 参数[:2] == ['跑', '规模'] and 参数[2:] in ([], ['1/3'], ['2/3'], ['3/3']):
        return 收尾(*规模.跑(int(参数[2][0]) if 参数[2:] else None))
    if 参数 == ['跑', '只在Mac']:
        return 跑只在Mac的()
    if len(参数) >= 2 and 参数[0] in ('跑', '量用时') and (找 := re.fullmatch(r'(\d+)/(\d+)', 参数[1])):
        第几, 共几 = int(找[1]), int(找[2])
        if 1 <= 第几 <= 共几:
            return 量用时(第几, 共几) if 参数[0] == '量用时' else 跑外框的(参数[2]) if 参数[2:] else 跑一份(第几, 共几)
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == '__main__':
    sys.exit(主(sys.argv[1:]))
