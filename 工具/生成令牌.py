#!/usr/bin/env python3
"""把 DESIGN.md 的「令牌区」生成成正式版网页的 web/src/styles/tokens.css（和几份单独的颜色卡，见下面「→ 文件名」）。

令牌区是全项目样式数值（颜色、字号、间距、圆角……）的唯一来源。改了 DESIGN.md 就运行一次本脚本；
提交前检查会核对 tokens.css 和 DESIGN.md 对不对得上，对不上不让提交。
新原型已定稿，它的 设计令牌.css 停在定稿时的样子，本脚本不再生成它。

用法（在仓库根目录运行）：
  python3 工具/生成令牌.py            生成 web/src/styles/tokens.css 和单独的颜色卡
  python3 工具/生成令牌.py --check    只比较、不写文件：对得上就安静退出；对不上就说明并退出 1

令牌区是 DESIGN.md 里第一个 ```yaml 代码块，写法：
  颜色:                                     # 组名顶格、冒号结尾；后面可以写「# 说明」
    c-text: "#1D1D1F"                       # 一个令牌一行：两个空格缩进，名字: 值  # 说明
    c-accent: var(--system-accent, #007AFF)
  窗口在后台 @ .win[data-inactive]:          # 组名后面写「 @ 选择器」：这组生成到这个选择器下
    glass-base: "#EEEEEF"
  减少动态效果 @ @media (prefers-reduced-motion: reduce) | :root:
    motion-scale: .35                       # 「@media … | 选择器」：生成到 @media 里的这个选择器下
  安装引导示意图 → guideIllustration.css:    # 组名后面写「 → 文件名」：这组不进 tokens.css，单独生成到 web/src/styles/ 里的这份颜色卡
    ill-ink: "#1F1F1F"                      # （只给一处用的一大组颜色单独成卡，tokens.css 不跟着变长；用它的模块自己 import 这份）

几条规矩：
  · 令牌名字只用小写字母、数字、连字符（生成后前面自动加 --）。
  · 值外面的双引号会去掉（颜色写成 "#1D1D1F" 是为了不被当成说明）。
  · 说明以「空白 + # + 空格」开头；#1D1D1F 这种 # 后面紧跟字符的是颜色，不是说明。
  · 同一组里同一个名字只能出现一次。
  · 「→ 文件名」只写文件名（英文字母、数字开头小写的驼峰，.css 结尾），不能是 tokens.css；「@ 选择器」写在它前面。

别的脚本可以 import 本文件，用 parse(DESIGN.md 全文) 拿到各组令牌（提交前检查用它读间距档）。
"""

import re
import sys
from pathlib import Path

仓库根 = Path(__file__).resolve().parent.parent
DESIGN_路径 = 仓库根 / 'DESIGN.md'
输出相对路径 = 'web/src/styles/tokens.css'

输出文件夹 = 'web/src/styles/'

文件开头 = '/* 这个文件由 工具/生成令牌.py 从 DESIGN.md 的令牌区生成，别手改：改 DESIGN.md，再运行 python3 工具/生成令牌.py */'
对不上的提示 = 'web/src/styles/ 里的令牌文件（tokens.css 和单独的颜色卡）和 DESIGN.md 对不上，运行 python3 工具/生成令牌.py 重新生成'
没有令牌区的提示 = (
    'DESIGN.md 里还没有令牌区。\n'
    '令牌区是 DESIGN.md 里第一个 ```yaml 代码块，写法见 工具/生成令牌.py 开头的说明。'
)


class NoTokenArea(Exception):
    """DESIGN.md 里没有 ```yaml 代码块。"""


class TokenError(Exception):
    """令牌区写法有错；消息里带 DESIGN.md 的行号。"""


_开头围栏 = re.compile(r'^\s*```+\s*yaml\b', re.IGNORECASE)
_结尾围栏 = re.compile(r'^\s*```+\s*$')
_令牌名 = re.compile(r'^[a-z0-9-]+$')
_令牌行 = re.compile(r'^\s+([^\s:]+)\s*:(.*)$')
_组名带选择器 = re.compile(r'^(.*?)\s+@\s+(.*)$')
_组名带文件 = re.compile(r'^(.*?)\s+→\s*(\S+)$')
_颜色卡文件名 = re.compile(r'^[a-z][A-Za-z0-9]*\.css$')


def _找令牌区(text):
    """返回 [(DESIGN.md 里的行号, 这一行), ...]；没有 yaml 代码块时抛 NoTokenArea。"""
    lines = text.splitlines()
    for i, line in enumerate(lines):
        if _开头围栏.match(line):
            body = []
            for j in range(i + 1, len(lines)):
                if _结尾围栏.match(lines[j]):
                    return body
                body.append((j + 1, lines[j]))
            raise TokenError('第 %d 行开始的 ```yaml 代码块没有用 ``` 收尾' % (i + 1))
    raise NoTokenArea(没有令牌区的提示)


def _拆出说明(s):
    """把一行拆成（正文, 说明）。说明以「空白 + # + 空格（或行尾）」开头，引号里面的 # 不算。"""
    引号 = None
    for i, ch in enumerate(s):
        if 引号:
            if ch == 引号:
                引号 = None
        elif ch in '"\'':
            引号 = ch
        elif ch == '#' and i > 0 and s[i - 1].isspace() and (i + 1 == len(s) or s[i + 1].isspace()):
            return s[:i].rstrip(), s[i + 1:].strip()
    return s.rstrip(), ''


def _去外层引号(v):
    if len(v) >= 2 and v[0] == '"' and v[-1] == '"' and '"' not in v[1:-1]:
        return v[1:-1]
    return v


def parse(text):
    """读 DESIGN.md 全文，返回令牌区里的各组（按出现顺序）。

    每组是一个 dict：
      name      组名
      note      组名后面的说明（没有就是空字符串）
      media     '@media …'；不在 @media 里就是 None
      selector  生成到哪个选择器下，默认 ':root'
      file      单独生成到哪份颜色卡（仓库里的相对路径）；进 tokens.css 的是 None
      line      组名在 DESIGN.md 里的行号
      tokens    [{'name', 'value', 'note', 'line'}, ...]
    没有令牌区抛 NoTokenArea；写法有错抛 TokenError。
    """
    groups = []
    for 行号, 原文 in _找令牌区(text):
        if not 原文.strip() or 原文.strip().startswith('#'):
            continue
        正文, 说明 = _拆出说明(原文)
        if not 原文[0].isspace():
            groups.append(_读组名(行号, 正文, 说明))
            continue
        m = _令牌行.match(正文)
        if not m:
            raise TokenError('第 %d 行看不懂：令牌要写成「  名字: 值」（两个空格缩进）' % 行号)
        名字, 值 = m.group(1), _去外层引号(m.group(2).strip())
        if 名字.startswith('-'):
            raise TokenError('第 %d 行：令牌名字「%s」前面不用写 --，生成时会自动加' % (行号, 名字))
        if not _令牌名.match(名字):
            raise TokenError('第 %d 行：令牌名字「%s」只能用小写字母、数字、连字符' % (行号, 名字))
        if not 值:
            raise TokenError('第 %d 行：令牌「%s」没有写值' % (行号, 名字))
        if not groups:
            raise TokenError('第 %d 行：令牌「%s」前面还没有组名（组名顶格写、冒号结尾）' % (行号, 名字))
        组 = groups[-1]
        for 已有 in 组['tokens']:
            if 已有['name'] == 名字:
                raise TokenError('第 %d 行：「%s」组里已经有令牌「%s」了（第 %d 行），同一组里名字不能重复'
                                 % (行号, 组['name'], 名字, 已有['line']))
        组['tokens'].append({'name': 名字, 'value': 值, 'note': 说明, 'line': 行号})
    return groups


def _读组名(行号, 正文, 说明):
    if not 正文.endswith(':'):
        raise TokenError('第 %d 行看不懂：顶格写的是组名，要以冒号结尾；令牌行要缩进两个空格' % 行号)
    头 = 正文[:-1].strip()
    media, selector, file = None, ':root', None
    m = _组名带文件.match(头)
    if m:
        头, 文件名 = m.group(1).strip(), m.group(2)
        if not _颜色卡文件名.match(文件名) or 文件名 == 'tokens.css':
            raise TokenError('第 %d 行：「→」后面写单独的颜色卡的文件名，小写字母开头的驼峰、.css 结尾，不能是 tokens.css' % 行号)
        file = 输出文件夹 + 文件名
    m = _组名带选择器.match(头)
    if m:
        头, 目标 = m.group(1).strip(), m.group(2).strip()
        if 目标.startswith('@'):
            if '|' in 目标:
                media, selector = (x.strip() for x in 目标.rsplit('|', 1))
            else:
                media = 目标
            if not media or not selector:
                raise TokenError('第 %d 行：@media 那一组要写成「组名 @ @media (…) | 选择器:」' % 行号)
        else:
            selector = 目标
        if not selector:
            raise TokenError('第 %d 行：「@」后面要写选择器' % 行号)
    if not 头:
        raise TokenError('第 %d 行：组名是空的' % 行号)
    return {'name': 头, 'note': 说明, 'media': media, 'selector': selector, 'file': file, 'line': 行号, 'tokens': []}


def _注释(s):
    return '/* %s */' % s.replace('*/', '* /')


def _组标题(g):
    return _注释(g['name'] + ('：' + g['note'] if g['note'] else ''))


def _令牌(t):
    s = '--%s: %s;' % (t['name'], t['value'])
    return s + ' ' + _注释(t['note']) if t['note'] else s


def render(groups):
    """把 parse() 的结果里进 tokens.css 的那些组生成成 tokens.css 的全文。"""
    return _一份([g for g in groups if not g['file']])


def render_all(groups):
    """要生成的每一份文件：{仓库里的相对路径: 全文}，tokens.css 在最前，单独的颜色卡照组出现的顺序。"""
    files = {输出相对路径: render(groups)}
    for path in dict.fromkeys(g['file'] for g in groups if g['file']):
        files[path] = _一份([g for g in groups if g['file'] == path])
    return files


def _一份(groups):
    out = [文件开头]
    放根上 = [g for g in groups if g['media'] is None and g['selector'] == ':root']
    单独成块 = [g for g in groups if not (g['media'] is None and g['selector'] == ':root')]
    if 放根上:
        out += ['', ':root {']
        for i, g in enumerate(放根上):
            if i:
                out.append('')
            out.append('  ' + _组标题(g))
            out += ['  ' + _令牌(t) for t in g['tokens']]
        out.append('}')
    for g in 单独成块:
        out += ['', _组标题(g)]
        if g['media']:
            out += [g['media'] + ' {', '  ' + g['selector'] + ' {']
            out += ['    ' + _令牌(t) for t in g['tokens']]
            out += ['  }', '}']
        else:
            out.append(g['selector'] + ' {')
            out += ['  ' + _令牌(t) for t in g['tokens']]
            out.append('}')
    return '\n'.join(out) + '\n'


def spacing_steps(groups):
    """令牌区里名字形如 sp-数字 的令牌对应的 px 数（排好序）；一个都没有就返回空列表。
    值是「数字px」就用值，否则用名字里的数字。"""
    steps = set()
    for g in groups:
        for t in g['tokens']:
            m = re.match(r'^sp-(\d+)$', t['name'])
            if not m:
                continue
            v = re.match(r'^(\d+(?:\.\d+)?|\.\d+)px$', t['value'].strip())
            steps.add(float(v.group(1)) if v else float(m.group(1)))
    return sorted(steps)


def main(argv):
    if any(a in ('-h', '--help') for a in argv):
        print(__doc__)
        return 0
    只比较 = '--check' in argv
    多余 = [a for a in argv if a != '--check']
    if 多余:
        print('看不懂的参数：%s。用法：python3 工具/生成令牌.py [--check]' % ' '.join(多余))
        return 1
    if not DESIGN_路径.exists():
        print('找不到 DESIGN.md（应该在仓库根目录）。')
        return 1
    try:
        groups = parse(DESIGN_路径.read_text(encoding='utf-8'))
    except NoTokenArea as e:
        print(e)
        return 1
    except TokenError as e:
        print('DESIGN.md 的令牌区写法有错：%s' % e)
        return 1
    要改 = {}
    for 相对路径, 新内容 in render_all(groups).items():
        路径 = 仓库根 / 相对路径
        if (路径.read_text(encoding='utf-8') if 路径.exists() else None) != 新内容:
            要改[相对路径] = 新内容
    if 只比较:
        if 要改:
            print(对不上的提示)
            return 1
        return 0
    if not 要改:
        print('令牌文件已经是最新的，不用改。')
        return 0
    for 相对路径, 新内容 in 要改.items():
        (仓库根 / 相对路径).parent.mkdir(parents=True, exist_ok=True)
        (仓库根 / 相对路径).write_text(新内容, encoding='utf-8')
        这份 = [g for g in groups if (g['file'] or 输出相对路径) == 相对路径]
        print('已生成 %s：%d 组、%d 个令牌。' % (相对路径, len(这份), sum(len(g['tokens']) for g in 这份)))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
