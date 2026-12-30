#!/usr/bin/env python3
"""检查的统一入口：一回只跑一份。

  python3 工具/跑检查.py 规则              himind 自己的规矩、护栏、检查脚本自己的小测试
  python3 工具/跑检查.py 写法              网页：类型、模块边界、小测试
  python3 工具/跑检查.py 网页 3/8          网页：在后台浏览器里接假外框点一遍，八份里的第三份
  python3 工具/跑检查.py 网页规模          网页：列表接十万条，快速滚动、跳到深处多快
  python3 工具/跑检查.py 插件 1/1          浏览器插件：装进后台浏览器，在仿的页面上点一遍，对着假后台
  python3 工具/跑检查.py 插件连真后台 1/2  同一套点击，对着真的 himind 后台（先编好，位置写在 HIMIND_SWIFT_BIN）
  python3 工具/跑检查.py 截图 1/2          和主线比样子，列出这次变了的页面；主线拍过的放在 ~/himind-shots，存着就不用重拍
  python3 工具/跑检查.py 主线截图          只拍主线的存进 ~/himind-shots，合并以后在主线上跑
  python3 工具/跑检查.py 全链路 1/2        真网页、真后台，没有窗口：外框由 工具/全链路检查/桥.mjs 替（编好的在 HIMIND_SWIFT_BIN）
  python3 工具/跑检查.py 真窗口 1/1        苹果机器：打包检查版 himind，在真窗口里走全链路（编好的在 HIMIND_SWIFT_BIN）
  python3 工具/跑检查.py 只在Mac           苹果机器：外框的 Swift 测试，和后台里离不开苹果系统的那二十几条
  python3 工具/跑检查.py 后台 3/7          后台的 Swift 测试（先用 工具/跑Swift测试.py 编好）
  python3 工具/跑检查.py 后台规模 1/3      后台量规模和速度的那几样：十万条列表、五十万条搜索，哪台量什么见 工具/跑Swift规模.py
按需跑的（GitHub 上手动开「按需检查」，平时的 PR 不跑）：百万条 1/2、备份快慢 1/2、真ffmpeg（苹果机器）、原型（两版定稿的界面原型还好不好）

一条都不在用户的电脑上跑（用户 2026-12-23 定）：GitHub 上几十台机器同一刻开工，一台跑一份，见 .github/workflows/检查*.yml；
推一条 try/全套… 的分支上去就是跑一整套。哪个 PR 要跑哪几组，照 工具/按改动挑检查.txt。
没过的把最后那段输出、偶发的把是哪一条，挂到检查页上：不用下日志就看得到。
要兼容 Python 3.9。小测试在 工具/跑检查的测试.py。
"""

import os
import re
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

仓库 = Path(__file__).resolve().parent.parent
py = [sys.executable, '-B']
# 自己会把没过的单独再跑一回的那几种（网页、Swift），再跑一回过了就印这么一行
偶发 = re.compile(r'^⚠ 偶发：(.+)$', re.M)
# 过是过了，可挂了提醒（重跑才过、量不准、测试程序崩过）：这一回不能当「上回过了」用，见 工具/CI/没变.py
不作数 = re.compile(r'^⚠ 偶发：|::warning', re.M)
# 少给了一个参数、用了没定过的名字：zsh 有时丢下脚本后半段、照样回 0，后面的一条没查
停在半路 = re.compile(r'^.+: parameter not set$', re.M)


def 规则(份):
    """慢的排前头先开。护栏从分叉起逐个提交查，要带着历史。"""
    小测试 = sorted((仓库 / '工具').glob('*的测试.py'), key=lambda 测: -测.stat().st_size)
    return [('护栏', py + ['scripts/check.py', '--base', 'origin/main']), ('提交前检查', py + ['工具/提交前检查.py', '--all'])] + [
        (测.stem, py + [str(测)]) for 测 in 小测试], {}


def 写法(份):
    几样 = (('小测试', 'test'), ('类型检查', 'typecheck'), ('模块边界', 'lint:boundaries'), ('工具的测试', 'test:tools'))
    return [(名, ['npm', 'run', '-s', '--prefix', 'web', 命令]) for 名, 命令 in 几样], {}


def 网页(份):
    # 一台 4 个核：开 5 个浏览器刚好用满，3 个闲着、7 个互相拖，6 个和 5 个一样快（2026-12-23 在 GitHub 的机器上量的）
    return [('网页', ['zsh', 'web/checks/browserCheck.sh'])], {'HIMIND_WEB_SHARE': 份, 'HIMIND_WEB_LANES': '5'}


def 网页规模(份):
    return [('网页规模', ['zsh', 'web/checks/browserCheck.sh'])], {'HIMIND_SCALE': '100000'}


def 插件(份, 对着='假后台', 几个='4'):
    # 一台查得完：最长的一段就要 15 秒，分两台也快不了多少。开 4、5 个浏览器一样快，6 个反而慢（2026-12-23 在 GitHub 的机器上量的）
    return [('插件', ['zsh', '浏览器插件/检查/跑检查.sh', 对着])], {'HIMIND_PLUGIN_SHARE': 份, 'HIMIND_PLUGIN_LANES': 几个}


def 插件连真后台(份):
    几样, 环境 = 插件(份, '真后台', '3')
    return [('插件连真后台', 几样[0][1])], 环境


def 截图(份, **另带):
    # 一台 4 个核开 5 个浏览器：同一台机器上 4、5、6、8 个量下来差不到两秒（2026-12-23），取中间的
    return [('截图', ['zsh', 'web/checks/browserCheck.sh'])], {
        'HIMIND_WEB_ONLY': 'compareMain', 'HIMIND_SHOTS_PART': 份, 'HIMIND_SHOTS_LANES': '5',
        'HIMIND_SHOTS_KEPT': str(Path.home() / 'himind-shots'), **另带}


def 主线截图(份):
    几样, 环境 = 截图('1/1', HIMIND_BASE='HEAD', HIMIND_SHOTS_ONLY_KEEP='1')
    return [('主线截图', 几样[0][1])], 环境


def 全链路(份):
    # 几台机器、每台跑哪几串写在 同时跑.sh 里，苹果机器和 Linux 各一张表
    return [('全链路', ['zsh', '工具/全链路检查/同时跑.sh', 份])], {}


def 真窗口(份):
    return [('真窗口', ['zsh', '工具/全链路检查/同时跑.sh', 份])], {}


def 后台(份):
    return [('后台', py + ['工具/跑Swift测试.py', '跑', 份])], {}


def 后台规模(份):
    # 量快慢的（五十万条搜得多快、长列表取得多快）单独占机器：和别的测试挤在一台上，量出来的不算数
    return [('后台规模', py + ['工具/跑Swift测试.py', '跑', '规模', 份])], {}


def 只在Mac(份):
    return [('只在Mac', py + ['工具/跑Swift测试.py', '跑', '只在Mac'])], {}


# 造一百万条、造 90 份历史版本，中间一个字都不印：照平时「三分钟没动静就停」，一回都跑不完（2026-12-23）
闷头算 = {'HIMIND_STALL_SECONDS': '1800'}


def 百万条(份):
    # 两样都量快慢，挤在一台上量不准：第一份是后台，第二份是网页
    if 份.startswith('1/'):
        return [('后台一百万条', py + ['工具/跑Swift测试.py', '跑', '规模'])], {'HIMIND_SCALE_COUNT': '1000000', **闷头算}
    return [('网页一百万条', ['zsh', 'web/checks/browserCheck.sh'])], {'HIMIND_SCALE': '1000000'}


def 备份快慢(份):
    哪组 = {'1/2': 'AgentTests.BackupDifferenceScaleTests', '2/2': 'AgentTests.TidySpeedTests'}[份]
    return [('备份快慢', py + ['工具/跑Swift测试.py', '跑', '1/1', 哪组])], {'HIMIND_DIFFERENCE_SCALE': '1', **闷头算}


def 真ffmpeg(份):
    return [('真ffmpeg', py + ['工具/跑Swift测试.py', '跑', '1/1', 'AgentTests.RealFFmpegTests'])], {'HIMIND_REAL_FFMPEG': '1'}


def 原型(份):
    return [('新原型', ['新原型/检查/跑检查.sh']), ('原型', ['原型/检查/跑检查.sh'])], {}


# 每一组：给它第几份，回（同时跑的几样，另外带的环境变量）
各组 = {'规则': 规则, '写法': 写法, '网页': 网页, '网页规模': 网页规模, '插件': 插件, '插件连真后台': 插件连真后台, '后台': 后台, '后台规模': 后台规模,
      '截图': 截图, '主线截图': 主线截图, '全链路': 全链路, '真窗口': 真窗口, '只在Mac': 只在Mac,
      '百万条': 百万条, '备份快慢': 备份快慢, '真ffmpeg': 真ffmpeg, '原型': 原型}
不分份 = ('规则', '写法', '网页规模', '主线截图', '只在Mac', '真ffmpeg', '原型')


def 挂出来(级别, 标题, 话):
    """在 GitHub 上把这段话挂到检查页；别处不印。查日志那一类接口的次数几个项目共用，常常用光，挂出来的走另一份。"""
    if os.environ.get('GITHUB_ACTIONS'):
        print('::%s title=%s::%s' % (级别, 标题, 话.replace('%', '%25').replace('\r', '').replace('\n', '%0A')), flush=True)


def 要紧的(出):
    """没过时挂出来的：带 ✗ 的那几行在前，再跟上最后一段。检查页上一条提醒放不下整份输出。"""
    红 = '\n'.join(行 for 行 in 出.split('\n') if '✗' in 行 or '✘' in 行)[:2500]
    尾 = 出.rstrip()[-3000:]
    return 红 + '\n……\n' + 尾 if 红 and 红 not in 尾 else 尾


def 跑一样(名字, 命令, 环境, 边跑边印):
    起, 行们 = time.monotonic(), []
    进程 = subprocess.Popen(命令, cwd=str(仓库), env=环境, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    for 行 in 进程.stdout:
        行们.append(行.decode('utf-8', 'replace'))
        if 边跑边印:
            print(行们[-1], end='', flush=True)
    码, 停在 = 进程.wait(), 停在半路.search(''.join(行们))
    if not 码 and 停在:
        码 = 1
        行们.append('✗ %s 的脚本停在半路，后面的都没查：%s\n' % (名字, 停在[0]))
        print(行们[-1], end='', flush=True)
    return 名字, 码, time.monotonic() - 起, ''.join(行们)


def 跑一份(要跑的, 环境):
    """要跑的几样一样一个进程，互不等。回没过的名字；印每样几秒，想再压时间就看排头的。"""
    起, 没过, 用时, 提醒过 = time.monotonic(), [], [], []
    with ThreadPoolExecutor(max_workers=2 * (os.cpu_count() or 4)) as 池:
        for 完 in as_completed([池.submit(跑一样, 名, 命令, 环境, len(要跑的) == 1) for 名, 命令 in 要跑的]):
            名字, 码, 秒, 出 = 完.result()
            用时.append((秒, 名字))
            提醒过 += 不作数.findall(出)
            for 哪条 in 偶发.findall(出):
                挂出来('warning', '偶发没过', 哪条)
            if 码:
                没过.append(名字)
                if len(要跑的) > 1:
                    print('✗ %s 没过（%.1f 秒）：\n%s' % (名字, 秒, 出.rstrip()), flush=True)
                挂出来('error', 名字 + ' 没过', 要紧的(出))
    各样 = '、'.join('%s %.1f' % (名, 秒) for 秒, 名 in sorted(用时, reverse=True))
    print('⏱ ' + 各样)
    if len(要跑的) > 1:
        挂出来('notice', '每样几秒', 各样)
    print('━━ %s（共 %d 秒）' % ('没通过：' + '、'.join(没过) if 没过 else '全部通过', time.monotonic() - 起))
    if not 没过 and not 提醒过 and os.environ.get('GITHUB_OUTPUT'):
        with open(os.environ['GITHUB_OUTPUT'], 'a', encoding='utf-8') as 写:
            写.write('clean=yes\n')
    return 没过


def main(参数):
    if not 1 <= len(参数) <= 2 or 参数[0] not in 各组:
        sys.exit('用法：python3 工具/跑检查.py <%s> [第几份/共几份]' % '|'.join(各组))
    组, 份 = 参数[0], (参数[1:] or [''])[0]
    if (组 in 不分份) == bool(re.match(r'^[1-9]\d*/[1-9]\d*$', 份)) or (组 in 不分份 and 份):
        sys.exit('「%s」%s' % (组, '不分份' if 组 in 不分份 else '要写第几份，像 3/12'))
    几样, 另带 = 各组[组](份)
    # 清掉 GIT_ 开头的环境变量：带着的话，小测试在临时文件夹里造仓库时被它带偏，git 命令会落到真仓库上
    # （2026-12-03 改了主仓库的配置、挪了分支，见 v0.4.322）
    环境 = {名: 值 for 名, 值 in os.environ.items() if not 名.startswith('GIT_')}
    环境.update(另带)
    return 1 if 跑一份(几样, 环境) else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
