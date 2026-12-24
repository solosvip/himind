"""一台机器只编它要跑的那几个 Swift 测试文件（跑Swift测试.py 用）。这里从源码里认，不用先编出来。

为什么：后台的测试有三百多个文件，共用的接口一改就得全部重编，编它们要占掉一台机器一大半时间，可每台只跑七分之一。
做法：先照源码列出有哪些条、照用时分好份。这一份要跑的文件整份留下；它们用到的别的文件（照名字一层层找）也带上，
带上的要是也是测试文件，只留里头的小工具，这台不跑的测试摘掉。别的改名成「….swift.别份」，编的时候看不见；
摘过的那几份，原样的也叫这个名字放在旁边。算名单一律读原样的，所以每台机器算出来的分法都一样。
漏带了一个文件、多摘了一段会编不过，不会悄悄少跑；编好以后再和测试程序里的名单对一遍（对名单）。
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
里面的 = re.compile(r'^ {4}(?:@\w+ +|\w+ )*(?:func|let|var|case|struct|class|enum|actor|protocol|typealias) +(\w+)')  # 只认第一层，函数里面的变量不算
说不出名字的 = re.compile(r'^ {4}(?:@\w+ +|\w+ )*(?:init\b|subscript\b|func +[^\w\s])')
注释 = re.compile(r'(?m)(?:^|(?<=\s))//.*$')  # 网址里的 // 前面不是空白，不会当成注释


def 读源码(测试夹):
    """{文件: 源码}，改了名的也读，键一律写成没改名的样子；旁边放着原样的，读原样的（它的名字排在后面，盖住前一个）。"""
    读 = {}
    for 文件 in sorted(Path(测试夹).rglob('*.swift*')):
        if 文件.name.endswith(('.swift', '.swift' + 别份)):
            读[Path(str(文件).removesuffix(别份))] = 文件.read_text(encoding='utf-8')
    return 读


def 只剩小工具(源码):
    """把每条 @Test 换成空行，别的一字不动。行号不变：编不过时报的还是原来那一行。"""
    出, 缩进, 进了函数, 字里 = [], None, False, False
    for 行 in 源码.split('\n'):
        原来在字里, 字里 = 字里, 字里 ^ (行.count('"""') % 2 == 1)
        if 缩进 is None:
            找 = None if 原来在字里 else re.match(r'( *)@Test\b', 行)
            if not 找:
                出.append(行)
                continue
            缩进, 进了函数 = 找[1], False
        出.append('')
        if 进了函数:
            if not 原来在字里 and 行.startswith(缩进 + '}'):
                缩进 = None
        elif 找 := re.search(r'\bfunc \w+.*', 注释.sub('', 行)):
            进了函数 = True
            if 找[0].rstrip().endswith('}') and 找[0].count('{') == 找[0].count('}'):  # 整条写在一行里
                缩进 = None
    return '\n'.join(出)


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
    """别的文件用得到的名字。回（这里写的，{(给现成的类型加的一样, 那个类型)}）。
    加的是协议、init、下标的，用的地方看不见名字，算写了那个类型。"""
    写的, 加的, 扩展的 = set(), set(), None
    for 行 in 源码.splitlines():
        if 找 := 外层.match(行):
            扩展的 = None
            if 'private' in 找[1]:
                continue
            if 找[2] != 'extension':
                写的.add(找[3])
                continue
            扩展的 = 找[3]
            头, _, 写在一行里的 = 行[找.end():].partition('{')
            if ':' in 头.split(' where ')[0]:
                写的.add(扩展的)
            加的 |= {(名, 扩展的) for 名 in re.findall(r'\b(?:func|let|var|case) +(\w+)', 写在一行里的)}
        elif 行.startswith('}'):
            扩展的 = None
        elif 扩展的 and 'private' not in 行:
            if 说不出名字的.match(行):
                写的.add(扩展的)
            elif 找 := 里面的.match(行):
                加的.add((找[1], 扩展的))
    return 写的, 加的


def 谁用谁(源码们):
    """{文件: (整份编时用到谁, 只剩小工具时用到谁)}，一样写成（用到的文件, 有这几个之一才算），后一样空着是一定要带。算一次零点几秒。
    注释里提到的不算（帮手文件开头写一句「怎么比另有某某检查」，七台就都去编那份检查）。
    给测试里自己写的类型加的东西，要那个类型也带上了才算：folder、states、next 这种名字，不相干的文件里多得是。"""
    小工具们 = {文件: 只剩小工具(源码) for 文件, 源码 in 源码们.items()}
    谁写的, 谁加的 = {}, {}
    for 文件, 源码 in 小工具们.items():
        写的, 加的 = 给出的名字(源码)
        for 名 in 写的:
            谁写的.setdefault(名, set()).add(文件)
        for 名, 类型 in 加的:
            谁加的.setdefault(名, set()).add((文件, 类型))

    def 用到(源码):
        名们 = set(re.findall(r'[A-Za-z_]\w*', 注释.sub('', 源码)))
        一定 = set().union(*(谁写的[名] for 名 in 名们 & 谁写的.keys()))
        看着办 = set().union(*(谁加的[名] for 名 in 名们 & 谁加的.keys()))
        return [(谁, frozenset()) for 谁 in 一定] + [(谁, frozenset(谁写的.get(类型, ()))) for 谁, 类型 in 看着办 if 谁 not in 一定]
    return {文件: (用到(源码), 用到(小工具们[文件])) for 文件, 源码 in 源码们.items()}


def 连带(用着, 整份的):
    """整份编的这几个用到的、用到的又用到的：那些只要小工具。回带进来的那些，不算整份的。"""
    整份的, 留, 等着 = set(整份的), set(), []
    还没看 = 整份的
    while 还没看:
        留 = 留 | 还没看
        等着 += [一样 for 文件 in 还没看 for 一样 in 用着[文件][0 if 文件 in 整份的 else 1]]
        还没看 = {谁 for 谁, 有它 in 等着 if not 有它 or 有它 & 留} - 留
        等着 = [(谁, 有它) for 谁, 有它 in 等着 if 谁 not in 留 | 还没看]
    return 留 - 整份的


def 分份(组们, 在哪, 源码们, 用时, 份数, 定好的=None):
    """（每份的组，每份大概几秒，每份编哪几个文件：（整份的, 只要小工具的））。
    除了跑几秒，多带进来的文件要多编几秒也算上：借用同一批帮手的组就自然凑到一台。
    哪一份都没用到的文件归第一份编：写坏了的不会因为没人编就看不见。"""
    用着 = 谁用谁(源码们)
    自己的 = {组: {文件 for 文件 in 文件们 if 文件 in 源码们} for 组, 文件们 in 在哪.items()}
    借的 = {组: 连带(用着, 文件们) for 组, 文件们 in 自己的.items()}
    有字的 = [{文件: sum(1 for 行 in 字.split('\n') if 行.strip()) for 文件, 字 in 几份.items()}
           for 几份 in (源码们, {文件: 只剩小工具(源码) for 文件, 源码 in 源码们.items()})]
    整份的, 小份的 = [set() for _ in range(份数)], [set() for _ in range(份数)]

    def 多编(组, 第几, 放=False):
        整, 小 = 自己的[组] - 整份的[第几], 借的[组] - 整份的[第几] - 小份的[第几]
        几行 = sum(有字的[0][文件] - (有字的[1][文件] if 文件 in 小份的[第几] else 0) for 文件 in 整) + sum(有字的[1][文件] for 文件 in 小)
        if 放:
            整份的[第几] |= 整
            小份的[第几] = (小份的[第几] | 小) - 整份的[第几]
        return 编一行 * 几行

    份们, 手上 = 分法.分(组们, 用时, 份数, 多编, 定好的)
    整份的[0] |= set(源码们) - set().union(*整份的, *小份的)
    return 份们, 手上, list(zip(整份的, 小份的))


def 只留(源码们, 整份的, 小份的):
    """整份的原样留着；小份的换成只剩小工具的，原样的改名放在旁边；别的也改名。上一回动过的照这一回的来。回留了几个。"""
    for 文件, 源码 in 源码们.items():
        原样的, 小工具 = Path(str(文件) + 别份), 只剩小工具(源码) if 文件 in 小份的 else None
        if 文件 in 整份的 or 小工具 == 源码:
            if 原样的.exists():
                原样的.replace(文件)
            continue
        if not 原样的.exists():
            文件.rename(原样的)
        if 小工具 is None:
            文件.unlink(missing_ok=True)
        else:
            文件.write_text(小工具, encoding='utf-8')
    return len(整份的) + len(小份的)


def 摘过(文件):
    """这一份是不是「只剩小工具」的那一版：原样的放在旁边。"""
    return Path(str(文件) + 别份).exists()


def 对名单(组们, 编出来的):
    """照源码该有的条，和编好的程序里有的对一遍，回对不上的说法。编出来的：{组: [条, …]}，可以多出别份的组。"""
    错 = []
    for 组, 条们 in 组们.items():
        该有 = {条.split('.')[-1] for 条 in 条们}
        有 = {条.split('(')[0].split('.')[-1] for 条 in 编出来的.get(组, [])}
        错 += [f'{组}.{名}：源码里有，编好的程序里没有' for 名 in sorted(该有 - 有)]
        错 += [f'{组}.{名}：编好的程序里有，照源码没认出来' for 名 in sorted(有 - 该有)]
    return 错
