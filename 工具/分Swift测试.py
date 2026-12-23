"""把 Swift 测试照用时分成几份，跑完对一遍有没有漏（跑Swift测试.py 用）。这里只管算，不跑东西。

- 名单：`swift test list` 印的，一行一条「AgentTests.BackupTests/foo()」。一组（@Suite）不拆开。
- 用时：工具/Swift测试用时.tsv，一行一组：组名、几条、加起来几秒，在 GitHub 的 Mac 上一条一条跑量的。没量过的组按每条的中间值估。
- 分法：从最慢的组排起，每回放进手上活最少的那一份。名单和用时一样，哪台机器算出来都一样：一条不漏、一条不重。
"""
import re
import statistics

一条 = re.compile(r'^(\w+)\.(.+)$')


def 归一(名字):
    """「AgentTests.BackupTests/foo()」和测试结果里的「AgentTests.BackupTests.foo()」写成同一个样子；函数名里的参数照留。"""
    括号 = 名字.find('(')
    前, 后 = (名字, '') if 括号 < 0 else (名字[:括号], 名字[括号:])
    return 前.replace('/', '.') + 后


def 哪一组(名字):
    """一条属于哪一组：「AgentTests.BackupTests」；不在任何一组里的，自己算一组。"""
    段 = 归一(名字).split('(')[0].split('.')
    return '.'.join(段[:2])


def 读名单(印的):
    """{组: [条, …]}。编译提示、空行这些不是测试的行不要。"""
    组们 = {}
    for 行 in 印的.splitlines():
        行 = 行.strip()
        if ' ' in 行.split('(')[0] or not 一条.match(行) or not ('/' in 行 or 行.endswith(')')):
            continue
        组们.setdefault(哪一组(行), []).append(归一(行))
    return 组们


def 读用时(文字):
    """{组: (几条, 几秒)}。# 开头的是说明。"""
    表 = {}
    for 行 in 文字.splitlines():
        if 行.strip() and not 行.startswith('#'):
            组, 几条, 秒 = 行.split('\t')[:3]
            表[组] = (int(几条), float(秒))
    return 表


def 估(组, 几条, 用时):
    """这一组大概要几秒：量过的照每条平均乘现在的条数，没量过的照所有组每条的中间值。"""
    if 组 in 用时:
        原来几条, 秒 = 用时[组]
        return 秒 / max(1, 原来几条) * 几条
    每条 = [秒 / 条 for 条, 秒 in 用时.values() if 条 and 秒]
    return (statistics.median(每条) if 每条 else 1.0) * 几条


def 分(名单, 用时, 份数):
    """回一串，第几个就是第几份的组名；和每份大概几秒。"""
    手上 = [0.0] * 份数
    份们 = [[] for _ in range(份数)]
    for 秒, 组 in sorted(((估(组, len(条们), 用时), 组) for 组, 条们 in 名单.items()), key=lambda 一: (-一[0], 一[1])):
        到 = min(range(份数), key=lambda i: (手上[i], i))
        手上[到] += 秒
        份们[到].append(组)
    return [sorted(份) for 份 in 份们], 手上


def 只在Mac(源码):
    """一个测试文件里圈在 `#if os(macOS)` 里的那几条，写成「组.函数名」。名单从源码认，不另记一份，圈了就算数、放出来就不算。"""
    找到, 组, 圈 = [], '', []
    等着 = False
    for 行 in 源码.splitlines():
        if 条件 := re.match(r'\s*#(if|else|elseif|endif)\b(.*)', 行):
            if 条件[1] == 'if':
                圈.append(条件[2].strip() == 'os(macOS)')
            elif 条件[1] == 'endif':
                圈.pop()
            else:
                圈[-1] = False
        elif 名 := re.match(r'(?:@\w+(?:\(.*?\))? )*(?:(?:private|final) )*(?:struct|class|enum|actor|extension) (\w+)', 行):
            组 = 名[1]
        if re.search(r'^\s*@Test\b', 行):
            等着 = any(圈)
        if 等着 and (函数 := re.search(r'\bfunc (\w+)\(', 行)):
            找到.append(f'{组}.{函数[1]}')
            等着 = False
    return 找到


def 筛选这些(条们):
    """测试程序 --filter 认的式子：正好是这几条，名字开头一样的别的条不带上。一组的放在一起写，比起来快。"""
    组们 = {}
    for 条 in sorted(条们):
        前, 括, 后 = 条.partition('(')
        组, _, 名 = 前.rpartition('.')
        组们.setdefault(组, []).append(re.escape(名 + 括 + 后))
    return '^(' + '|'.join(re.escape(组).replace(r'\.', '[./]') + '[./](' + '|'.join(名们) + ')' for 组, 名们 in 组们.items()) + ')(/|$)'
