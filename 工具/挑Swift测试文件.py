"""一台机器只编它要跑的那几个 Swift 测试文件（跑Swift测试.py 用）。这里从源码里认，不用先编出来。

为什么：后台的测试有两百多个文件，共用的接口一改就得全部重编，一台机器要 47 秒，可每台只跑七分之一。
做法：先照源码列出有哪些条、照用时分好份；这一份要的文件，加上它们用到的别的文件（照名字一层层找）留下，
别的改名成「….swift.别份」，编的时候看不见，算名单时照样读得到，所以每台机器算出来的分法都一样。
漏带了一个文件会编不过，不会悄悄少跑；编好以后再和测试程序里的名单对一遍（对名单）。
"""
import re
from pathlib import Path

import 分Swift测试 as 分法

别份 = '.别份'
# 多编一行大概抵几秒的测试：266 个文件 3.8 万行全编要一台机器 47 秒，同一台 47 秒能跑完单跑合计 190 秒的测试
编一行 = 0.005
一条 = re.compile(r'^\s*@Test\b')
外层 = re.compile(r'^(?:@\w+(?:\([^\n]*\))?\s+)*((?:public |private |fileprivate |final |indirect )*)'
                r'(struct|class|enum|actor|extension|protocol|func|let|var|typealias) +([A-Za-z_]\w*)')
里面的 = re.compile(r'^ {4}(?:@\w+ +|\w+ )*(?:func|let|var|case) +(\w+)')  # 只认第一层，函数里面的变量不算


def 读源码(测试夹):
    """{文件: 源码}，改了名的也读，键一律写成没改名的样子。"""
    读 = {}
    for 文件 in sorted(Path(测试夹).rglob('*.swift*')):
        if 文件.name.endswith(('.swift', '.swift' + 别份)):
            读[Path(str(文件).removesuffix(别份))] = 文件.read_text(encoding='utf-8')
    return 读


def 列条(源码):
    """一个文件里的测试：[(组, 函数名, 只在哪)]，只在哪是 'macOS'、'Linux' 或 None（两边都跑）。不在任何一组里的，组就是函数名。"""
    找到, 组, 圈, 等着 = [], '', [], None
    for 行 in 源码.splitlines():
        if 条件 := re.match(r'\s*#(if|else|elseif|endif)\b(.*)', 行):
            if 条件[1] == 'if':
                圈.append((re.fullmatch(r'os\((macOS|Linux)\)', 条件[2].strip()) or [None, None])[1])
            elif 条件[1] == 'endif':
                圈.pop()
            else:
                圈[-1] = {'macOS': 'Linux', 'Linux': 'macOS'}.get(圈[-1]) if 条件[1] == 'else' else None
        elif (名 := 外层.match(行)) and 名[2] in ('struct', 'class', 'enum', 'actor', 'extension'):
            组 = 名[3]
        elif 行.startswith('}'):
            组 = ''
        if 一条.match(行):
            等着 = [哪 for 哪 in 圈 if 哪]
        if 等着 is not None and (函数 := re.search(r'\bfunc (\w+)\s*[(<]', 行)):
            找到.append((组 or 函数[1], 函数[1], 等着[0] if 等着 else None))
            等着 = None
    return 找到


def 认条(源码们, 模块, 系统):
    """（{组: [条, …]}，{组: {文件, …}}，认不全的文件）；条写成「AgentTests.组.函数名」。"""
    组们, 在哪, 认不全 = {}, {}, []
    for 文件, 源码 in 源码们.items():
        条们 = 列条(源码)
        if len(条们) != len(re.findall(r'@Test\b', re.sub(r'//.*', '', 源码))):
            认不全.append(文件)
        for 组, 函数, 只在 in 条们:
            if 只在 in (None, 系统):
                组们.setdefault(f'{模块}.{组}', []).append(f'{模块}.{组}.{函数}')
                在哪.setdefault(f'{模块}.{组}', set()).add(文件)
    return 组们, 在哪, 认不全


def 给出的名字(源码):
    """别的文件用得到的名字。给外面的类型加的东西，用的地方不一定写出那个类型，所以里面每样的名字也算。"""
    名们, 在扩展里 = set(), False
    for 行 in 源码.splitlines():
        if 找 := 外层.match(行):
            if 'private' not in 找[1]:
                名们.add(找[3])
                在扩展里 = 找[2] == 'extension'
        elif 行.startswith('}'):
            在扩展里 = False
        elif 在扩展里 and 'private' not in 行 and (找 := 里面的.match(行)):
            名们.add(找[1])
    return 名们


def 谁用谁(源码们):
    """{文件: 它直接用到的文件}。算一次一百毫秒，后面一层层找都查它。"""
    谁给的 = {}
    for 文件, 源码 in 源码们.items():
        for 名 in 给出的名字(源码):
            谁给的.setdefault(名, set()).add(文件)
    return {文件: set().union(*(谁给的[名] for 名 in set(re.findall(r'[A-Za-z_]\w*', 源码)) & 谁给的.keys())) for 文件, 源码 in 源码们.items()}


def 连带(用着, 要的):
    """要的这几个文件，加上它们用到的、用到的又用到的。"""
    留, 还没看 = set(要的), list(要的)
    while 还没看:
        新的 = 用着[还没看.pop()] - 留
        留 |= 新的
        还没看 += 新的
    return 留


def 分份(组们, 在哪, 源码们, 用时, 份数, 定好的=None):
    """（每份的组，每份大概几秒，每份编哪几个文件）。
    除了跑几秒，多带进来的文件要多编几秒也算上：借用同一批帮手的组就自然凑到一台。
    哪一份都没用到的文件归第一份编：写坏了的不会因为没人编就看不见。"""
    用着 = 谁用谁(源码们)
    一组的 = {组: 连带(用着, [文件 for 文件 in 文件们 if 文件 in 源码们]) for 组, 文件们 in 在哪.items()}
    几行 = {文件: 源码.count('\n') for 文件, 源码 in 源码们.items()}
    每份 = [set() for _ in range(份数)]

    def 多编(组, 第几, 放=False):
        多的 = 一组的[组] - 每份[第几]
        if 放:
            每份[第几].update(多的)
        return 编一行 * sum(几行[文件] for 文件 in 多的)

    份们, 手上 = 分法.分(组们, 用时, 份数, 多编, 定好的)
    每份[0] |= set(源码们) - set().union(*每份)
    return 份们, 手上, 每份


def 只留(源码们, 留):
    """别的改名，编的时候看不见；上一回改过名、这回要的改回来。回留了几个。"""
    for 文件 in 源码们:
        藏着 = Path(str(文件) + 别份)
        if 文件 in 留 and 藏着.exists():
            藏着.rename(文件)
        elif 文件 not in 留 and 文件.exists():
            文件.rename(藏着)
    return len(留)


def 对名单(组们, 编出来的):
    """照源码该有的条，和编好的程序里有的对一遍，回对不上的说法。编出来的：{组: [条, …]}，可以多出别份的组。"""
    错 = []
    for 组, 条们 in 组们.items():
        该有 = {条.split('.')[-1] for 条 in 条们}
        有 = {条.split('(')[0].split('.')[-1] for 条 in 编出来的.get(组, [])}
        错 += [f'{组}.{名}：源码里有，编好的程序里没有' for 名 in sorted(该有 - 有)]
        错 += [f'{组}.{名}：编好的程序里有，照源码没认出来' for 名 in sorted(有 - 该有)]
    return 错
