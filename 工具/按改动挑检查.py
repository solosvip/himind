#!/usr/bin/env python3
"""按这次改了哪些文件，照 工具/按改动挑检查.txt 挑出要跑的检查部分，一行打出来（空格分开）。

用法（在仓库根目录运行）：python3 工具/按改动挑检查.py <和哪个版本比，比如 origin/main>
  GitHub 上改了哪些文件才开哪几台机器、「全部检查」那道闸要等哪几组（都见 工具/CI/要不要跑.py），用的也是它。
  比的是「现在的文件」和那个版本：没提交的改动、新加还没提交的文件都算。
  环境变量 HIMIND_PR_BODY（PR 描述）里单独一行写「全跑」，就全跑。
  第一行打要跑的部分，第二行起是为什么（给人看）。比不出来（git 出错）时全跑。
要兼容 Python 3.9（Mac 自带的那个）。小测试在 工具/按改动挑检查的测试.py。
"""

import fnmatch
import os
import re
import subprocess
import sys
from pathlib import Path

等苹果 = '等苹果机器'   # 不是哪一部分检查，是说合之前要不要等苹果机器那两组
全部 = ['规则', '插件', '网页', '应用', '后台规模', '插件连真后台', '全链路', '真窗口', 等苹果]
# 「外框」只跑应用里外框那块（只改外框时挑它），不在「全跑」里（「应用」已经包含它）
认得 = 全部 + ['外框']
顺序 = ['规则', '插件', '网页', '应用', '外框', '后台规模', '插件连真后台', '全链路', '真窗口', 等苹果]
清单 = Path(__file__).resolve().parent / '按改动挑检查.txt'


def 读清单(文字):
    """[(位置, [部分…])…]，照文件里的顺序。写错的部分名字直接报错，免得悄悄少跑。"""
    规则 = []
    for 行号, 行 in enumerate(文字.splitlines(), 1):
        行 = 行.strip()
        if not 行 or 行.startswith('#'):
            continue
        位置, *部分 = 行.split()
        for 名字 in 部分:
            if 名字 != '全跑' and 名字 not in 认得:
                raise ValueError('按改动挑检查.txt 第 %d 行：不认识的部分「%s」' % (行号, 名字))
        if not 部分:
            raise ValueError('按改动挑检查.txt 第 %d 行：「%s」后面没写要跑哪些部分' % (行号, 位置))
        规则.append((位置, 部分))
    return 规则


def 对得上(位置, 文件):
    if 位置.startswith('*.'):
        return 文件.endswith(位置[1:])
    if '*' in 位置:
        return fnmatch.fnmatchcase(文件, 位置)
    if 位置.endswith('/'):
        return 文件.startswith(位置)
    return 文件 == 位置


def 挑(规则, 文件们, pr描述=''):
    """返回 (要跑的部分, 为什么)。部分照 全部 的顺序。"""
    if any(行.strip() == '全跑' for 行 in pr描述.splitlines()):
        return list(全部), ['PR 描述里写了「全跑」']
    if not 文件们:
        return ['规则'], ['没改文件']
    要跑 = {'规则'}
    为什么 = []
    for 文件 in 文件们:
        部分 = next((p for 位置, p in 规则 if 对得上(位置, 文件)), None)
        if 部分 is None:
            return list(全部), ['%s 不在清单里' % 文件]
        if '全跑' in 部分:
            return list(全部), ['改了 %s' % 文件]
        要跑.update(部分)
    if '应用' in 要跑:
        要跑.discard('外框')
    return [p for p in 顺序 if p in 要跑], ['改了 %d 个文件，都在清单里' % len(文件们)]


def 改了哪些(基准):
    def git(*参数):
        return subprocess.run(('git',) + 参数, capture_output=True, text=True, check=True).stdout.splitlines()
    文件们 = git('-c', 'core.quotePath=false', 'diff', '--name-only', 基准)
    文件们 += git('-c', 'core.quotePath=false', 'ls-files', '--others', '--exclude-standard')
    return sorted(set(f for f in 文件们 if f))


def main(参数):
    if len(参数) != 1:
        sys.exit('用法：python3 工具/按改动挑检查.py <和哪个版本比，比如 origin/main>')
    try:
        文件们 = 改了哪些(参数[0])
    except (subprocess.CalledProcessError, OSError) as 错:
        print(' '.join(全部))
        print('和 %s 比不出改了什么（%s），全跑' % (参数[0], getattr(错, 'stderr', '') or 错))
        return
    部分, 为什么 = 挑(读清单(清单.read_text(encoding='utf-8')), 文件们, os.environ.get('HIMIND_PR_BODY', ''))
    print(' '.join(部分))
    for 一条 in 为什么:
        print(一条)


if __name__ == '__main__':
    main(sys.argv[1:])
