#!/usr/bin/env python3
"""检查分在几份工作流里（.github/workflows/检查*.yml），改了哪些文件才开哪一份，由 GitHub 自己照每份开头的 paths 判：
用不着的一台机器都不开。那一段 paths 是照 工具/按改动挑检查.txt 生成的，不手改。

  python3 工具/CI/写触发条件.py          改了那份清单、加了一份工作流以后跑它，把每一份的 paths 重写一遍
  python3 工具/CI/写触发条件.py 查       只看对不对得上，不改（「规则」里跑）
原来每台机器都先开起来、取了代码才问「这次用不用我跑」：几个项目合用 40 台，忙的时候光是说「不用」就把位子占满了（2026-12-23）。
GitHub 的读法和清单正好反着：它从上往下看，后写的盖过前写的；清单是第一行对得上的算。所以倒着写，再把写了等于没写的去掉。
要兼容 Python 3.9。小测试在 工具/CI写触发条件的测试.py。
"""

import importlib.util
import re
import sys
from pathlib import Path

这里 = Path(__file__).resolve().parent
工作流 = 这里.parent.parent / '.github' / 'workflows'
从 = '    # ↓ 照 工具/按改动挑检查.txt 生成的（python3 工具/CI/写触发条件.py），别手改\n'
到 = '    # ↑\n'


def 取(名字):
    规格 = importlib.util.spec_from_file_location('needed', str(这里 / 名字))
    模块 = importlib.util.module_from_spec(规格)
    规格.loader.exec_module(模块)
    return 模块


def 换写法(位置):
    """清单里的位置换成 GitHub 的写法：* 在清单里能跨文件夹，在它那里要写成 **。"""
    if re.search(r'[\[\]?+!\\]|\*\*', 位置):
        raise ValueError('「%s」里有 GitHub 另有用处的记号，换个写法' % 位置)
    return 位置 + '**' if 位置.endswith('/') else 位置.replace('*', '**')


def 对得上(写法, 文件):
    """照 GitHub 的读法：** 什么都对得上，* 不跨文件夹。"""
    return re.fullmatch('.*'.join('[^/]*'.join(re.escape(段) for 段 in 块.split('*')) for 块 in 写法.split('**')), 文件) is not None


def 会开(几行, 文件们):
    """照 GitHub 的读法，改了这些文件开不开。小测试拿它和清单比。"""
    def 一个(文件):
        开 = False
        for 行 in 几行:
            if 对得上(行.lstrip('!'), 文件):
                开 = not 行.startswith('!')
        return 开
    return any(一个(文件) for 文件 in 文件们)


def 哪里(写法):
    """一条写法管的地方：('全',) 什么都管，('里', 文件夹) 整个文件夹，('个', 文件) 一个文件，('花', 写法) 带通配符、说不准。"""
    if 写法 == '**':
        return ('全',)
    if '*' not in 写法:
        return ('个', 写法)
    return ('里', 写法[:-2]) if 写法.endswith('/**') and '*' not in 写法[:-2] else ('花', 写法)


def 盖得住(甲, 乙):
    """甲管的地方是不是把乙整个包住：True 包住，False 不沾边，None 说不准或者只沾一部分。"""
    if 甲[0] == '全' or 甲 == 乙:
        return True
    if '花' in (甲[0], 乙[0]):
        return True if 乙[0] == '个' and 对得上(甲[1], 乙[1]) else (False if 乙[0] == '个' else None)
    if 甲[0] == '里':
        return True if 乙[1].startswith(甲[1]) else (None if 乙[0] == '里' and 甲[1].startswith(乙[1]) else False)
    return None if 乙[0] in ('里', '全') and (乙[0] == '全' or 甲[1].startswith(乙[1])) else False


def 触发条件(规则, 几部分):
    """改了哪些文件要跑这几部分里的任何一部分，写成 GitHub 的 paths。清单里没写到的文件一律要跑，所以从 ** 开始。"""
    行们 = ['**']
    for 位置, 部分 in reversed(规则):
        写法 = 换写法(位置)
        要 = '全跑' in 部分 or bool(set(部分) & set(几部分))
        for 前 in reversed(行们):
            盖 = 盖得住(哪里(前.lstrip('!')), 哪里(写法))
            if 盖 is False:
                continue
            if not (盖 and 要 == (not 前.startswith('!'))):
                行们.append(('' if 要 else '!') + 写法)
            break
    return 行们


def 哪几组(文字):
    """一份工作流里有哪几组：名字的头一个词（「网页 ${{ … }}」是「网页」）。"""
    return list(dict.fromkeys(re.findall(r'^    name: (\S+)', 文字, re.M)))


def 该写成(文字, 规则, 组):
    几部分 = sorted({部分 for 名 in 哪几组(文字) for 部分 in 组[名]})
    新 = ''.join("      - '%s'\n" % 行 for 行 in 触发条件(规则, 几部分))
    头, 剩 = 文字.split(从, 1)
    return 头 + 从 + '    paths:\n' + 新 + 到 + 剩.split(到, 1)[1]


def 各份():
    """带着那一段的几份工作流。「全部检查」「规则」那一份每回都开，没有这一段。"""
    return [份 for 份 in sorted(工作流.glob('检查*.yml')) if 从 in 份.read_text(encoding='utf-8')]


def main(参数):
    if 参数 not in ([], ['查']):
        sys.exit('用法：python3 工具/CI/写触发条件.py [查]')
    要不要跑 = 取('要不要跑.py')
    挑 = 要不要跑.挑检查()
    规则 = 挑.读清单(挑.清单.read_text(encoding='utf-8'))
    旧了 = []
    for 份 in 各份():
        文字 = 份.read_text(encoding='utf-8')
        新 = 该写成(文字, 规则, 要不要跑.组)
        if 新 != 文字:
            旧了.append(份.name)
            if not 参数:
                份.write_text(新, encoding='utf-8')
    if 参数 and 旧了:
        sys.exit('✗ 这几份工作流的触发条件和 工具/按改动挑检查.txt 对不上：%s。跑一遍 python3 工具/CI/写触发条件.py' % '、'.join(旧了))
    print('重写了：' + '、'.join(旧了) if 旧了 else '✓ 都对得上')


if __name__ == '__main__':
    main(sys.argv[1:])
