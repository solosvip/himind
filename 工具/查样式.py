"""样式里写死的值：提交前检查（工具/提交前检查.py）的第三条，也管第四条豁免名单。

查 新原型/ 下的 .css .js 和正式版网页 web/src/ 下的 .css .ts .tsx：不许直接写颜色、字号，间距只能用间距档；
细线不许用 .5px 的高、宽、边框、背景条画（有的位置画不出来、有的画成两倍粗）。
正式版网页还不许直接写层级、尺寸（宽高、圆角、停的位置，2px 以内的放过）；外框 app/Sources/Shell/ 的 .swift 不许直接写颜色、字号。
开 PR 前拷问因此不再问写死颜色、字号、尺寸（scripts/guard/guard.json 的 script_checked）：这里管松了，就没人管了。
某一行确实要写死，在那一行加注释 /* 样式例外：原因 */（CSS）或 // 样式例外：原因（JS）；
还没换装的旧文件整份列进 工具/样式豁免.txt，第三条不查它们。
令牌文件本身、检查和小测试（*.test.ts）不查。

对外只用 查(候选路径们, 读, 档, 档来源, 提醒)；查css、查js、查swift 只给 工具/查样式的测试.py 单独测用。
"""

import re
from bisect import bisect_right
from pathlib import Path

from 生成令牌 import 文件开头 as _生成的令牌, 输出相对路径 as _网页令牌文件

仓库根 = Path(__file__).resolve().parent.parent
豁免名单路径 = '工具/样式豁免.txt'
令牌文件们 = ('新原型/设计令牌.css', _网页令牌文件)


_十六进制色 = re.compile(r'(?<![\w#-])#(?:[0-9a-fA-F]{8}|[0-9a-fA-F]{6}|[0-9a-fA-F]{3,4})(?![\w-])')
_颜色函数 = re.compile(r'(?<![\w-])(?:rgba?|hsla?|hwb|lab|lch|oklab|oklch)\s*\(', re.IGNORECASE)
_带单位的数 = re.compile(r'(?<![\w.#-])-?(?:\d+(?:\.\d+)?|\.\d+)(?:px|pt|pc|rem|em|ex|ch|vw|vh|vmin|vmax|%)(?![\w-])',
                    re.IGNORECASE)
_px数 = re.compile(r'(?<![\w.#-])-?(\d+(?:\.\d+)?|\.\d+)px(?![\w-])', re.IGNORECASE)
_细线属性 = re.compile(r'^(?:min-|max-)?(?:height|width)$|^border(?:-(?:top|right|bottom|left))?(?:-width)?$|^outline(?:-width)?$|^background(?:-size)?$')
_间距属性 = re.compile(r'^(?:padding|margin)(?:-[a-z-]+)?$|^(?:grid-)?(?:row-|column-)?gap$')
_尺寸属性 = re.compile(r'^(?:min-|max-)?(?:width|height|inline-size|block-size)$|^flex-basis$|radius$'
                   r'|^(?:top|right|bottom|left|inset(?:-[a-z-]+)?)$')
_尺寸放过 = 2   # 画细线、对齐一格用的，不算写死尺寸
_CSS注释 = re.compile(r'/\*.*?\*/', re.DOTALL)
_JS字号 = re.compile(r'\b(font(?:Size|-size)?)\s*[:=]\s*[\'"`]?[^;\'"`\n]*?'
                   r'(?<![\w.#-])(-?(?:\d+(?:\.\d+)?|\.\d+)px)(?![\w-])')
# React 的 style 里的间距：padding: 13、gap: '7px'、marginTop: 8
_JS间距属性 = re.compile(r'\b((?:padding|margin)(?:Top|Right|Bottom|Left|Inline|Block|InlineStart|InlineEnd|BlockStart|BlockEnd)?'
                     r'|gap|rowGap|columnGap)\s*:\s*')
_JS尺寸属性 = re.compile(r'\b(width|height|(?:min|max)(?:Width|Height)|borderRadius|top|right|bottom|left|inset)\s*:\s*')
_JS数 = re.compile(r'-?(\d+(?:\.\d+)?|\.\d+)(?![\w.%])')
# React 的 style 里不带单位的数字字号：fontSize: 13（React 自己补 px）
_JS数字字号 = re.compile(r'\bfontSize\s*:\s*(-?(?:\d+(?:\.\d+)?|\.\d+))(?![\w.%])')
# 外框（Swift）：带数字的颜色、带数字的字号
_Swift写死 = ((re.compile(r'\b(?:NSColor|CGColor|Color)\([^)\n]*\d[^)\n]*\)?'), '颜色'),
            (re.compile(r'\bofSize:\s*[\d.]+|\.system\(\s*size:\s*[\d.]+|\bNSFont\([^)\n]*size:\s*[\d.]+'), '字号'))
_例外_块注释 = re.compile(r'/\*\s*样式例外\s*[：:]?(.*?)\*/')
_例外_行注释 = re.compile(r'//\s*样式例外\s*[：:]?(.*)$')


def _颜色函数全文(text, m, 到=None):
    """从 rgba( 这类开头一直取到配对的右括号，报告里好看清是哪个颜色。"""
    深, 末 = 0, min(len(text), 到 if 到 is not None else len(text), m.start() + 60)
    for k in range(m.end() - 1, 末):
        深 += {'(': 1, ')': -1}.get(text[k], 0)
        if 深 == 0:
            return text[m.start():k + 1]
    return text[m.start():末].rstrip() + '…'


def _例外(行, 是js):
    """这一行有没有「样式例外」注释：'放过' / '缺原因' / None。"""
    if '样式例外' not in 行:
        return None
    原因们 = [m.group(1) for m in _例外_块注释.finditer(行)]
    if 是js:
        m = _例外_行注释.search(行)
        if m:
            原因们.append(m.group(1))
    if any(r.strip(' \t：:') for r in 原因们):
        return '放过'
    return '缺原因'


def _留白(text, a, b):
    """把 text[a:b] 换成空格（换行留着），行号就不会变。"""
    return text[:a] + re.sub(r'[^\n]', ' ', text[a:b]) + text[b:]


def _拆css声明(text):
    """把去掉注释的 CSS 拆成一条条声明：[(属性名, 值, 值在全文里的起点)]。选择器、@media 那些跳过。"""
    out, 起点, 引号, 括号 = [], 0, None, 0
    for i, ch in enumerate(text + ';'):
        if 引号:
            if ch == 引号:
                引号 = None
            continue
        if ch in '"\'':
            引号 = ch
        elif ch == '(':
            括号 += 1
        elif ch == ')':
            括号 = max(0, 括号 - 1)
        elif ch in '{};' and 括号 == 0:
            if ch != '{':
                _读一条声明(text, 起点, i, out)
            起点 = i + 1
    return out


def _读一条声明(text, a, b, out):
    段, 括号 = text[a:b], 0
    for k, ch in enumerate(段):
        if ch == '(':
            括号 += 1
        elif ch == ')':
            括号 -= 1
        elif ch == ':' and 括号 == 0:
            属性 = 段[:k].strip().lower()
            if re.match(r'^-{0,2}[a-z][a-z0-9-]*$', 属性):
                out.append((属性, 段[k + 1:], a + k + 1))
            return


def 查css(text, 间距档, 正式版=False):
    """返回 [(偏移, 问题种类, 说明)]。正式版：层级、尺寸也只许用令牌（定稿的新原型不管这两样）。"""
    干净 = text
    for m in _CSS注释.finditer(text):
        干净 = _留白(干净, m.start(), m.end())
    问题 = []
    for 属性, 值, 起点 in _拆css声明(干净):
        for m in _十六进制色.finditer(值):
            问题.append((起点 + m.start(), '颜色', '写死了颜色 %s' % m.group(0)))
        for m in _颜色函数.finditer(值):
            问题.append((起点 + m.start(), '颜色', '写死了颜色 %s' % _颜色函数全文(值, m)))
        if 属性 == 'font-size':
            m = _带单位的数.search(值) or re.match(r'\s*(-?[\d.]+)', 值)
            if m:
                问题.append((起点 + m.start(), '字号', 'font-size 直接写了字号 %s' % m.group(0).strip()))
        elif 属性 == 'font':
            m = _带单位的数.search(值)
            if m:
                问题.append((起点 + m.start(), '字号', 'font 简写里直接写了字号 %s' % m.group(0)))
        elif 属性 == 'z-index' and 正式版 and 'var(' not in 值:
            问题.append((起点, '层级', 'z-index 直接写了层级数 %s' % 值.strip()))
        elif 正式版 and _尺寸属性.search(属性):
            for m in _px数.finditer(值):
                if float(m.group(1)) > _尺寸放过:
                    问题.append((起点 + m.start(), '尺寸', '%s 直接写了尺寸 %s' % (属性, m.group(0))))
        elif _间距属性.match(属性):
            for m in _px数.finditer(值):
                数 = float(m.group(1))
                if 数 != 0 and 数 not in 间距档:
                    问题.append((起点 + m.start(), '间距', '%s 里的 %s 不在间距档上' % (属性, m.group(0))))
        if _细线属性.match(属性):
            for m in _px数.finditer(值):
                if float(m.group(1)) == .5:
                    问题.append((起点 + m.start(), '细线', '%s 里用 .5px 画细线：有的位置画不出来、有的画成两倍粗' % 属性))
    return 问题


# 前一个记号是这些时，后面才可能是一个值的开头（正则表达式、字符串）；跟在名字、数字、右括号后面的 / 是除号，
# 跟在名字后面的引号是 JSX 文字里的撇号（<p>it's</p>），都不是开头
_可接正则 = set('(,=:[!&|?{}};+-*%<>~^') | {'', 'return', 'typeof', 'case', 'do', 'else', 'in', 'of', 'new',
                                              'delete', 'void', 'throw', 'yield', 'await', 'instanceof',
                                              'import', 'export', 'from', 'default', 'extends', 'as', 'satisfies', 'keyof'}


def _拆js(src):
    """返回（去掉注释的代码, 字符串内容所在的区间列表）。认得 '…' "…" `…${…}…` 和 /正则/。"""
    干净, 区间 = list(src), []
    n, i, 前一个, 括号深, 模板栈, 在模板里 = len(src), 0, '', 0, [], False

    def 留白(a, b):
        for k in range(a, min(b, n)):
            if 干净[k] != '\n':
                干净[k] = ' '

    while i < n:
        if 在模板里:
            起 = i
            while i < n and src[i] != '`' and not (src[i] == '$' and src[i + 1:i + 2] == '{'):
                i += 2 if src[i] == '\\' else 1
            区间.append((起, min(i, n)))
            if i < n and src[i] == '`':
                i, 前一个, 在模板里 = i + 1, '值', False
            elif i < n:
                模板栈.append(括号深)
                i, 括号深, 前一个, 在模板里 = i + 2, 0, '(', False
            continue
        ch, 下 = src[i], src[i + 1:i + 2]
        if ch == '/' and 下 == '/':
            j = src.find('\n', i)
            j = n if j < 0 else j
            留白(i, j)
            i = j
        elif ch == '/' and 下 == '*':
            j = src.find('*/', i + 2)
            j = n if j < 0 else j + 2
            留白(i, j)
            i = j
        elif ch in '\'"' and 前一个 in _可接正则:
            j = i + 1
            while j < n and src[j] != ch and src[j] != '\n':
                j += 2 if src[j] == '\\' else 1
            区间.append((i + 1, min(j, n)))
            i, 前一个 = j + 1, '值'
        elif ch == '`':
            i, 在模板里 = i + 1, True
        elif ch == '<' and 下 == '/':
            # JSX 的结束标签 </p>：斜杠不是正则表达式的开头
            i, 前一个 = i + 2, '值'
        elif ch == '/' and 前一个 in _可接正则:
            j, 方括号 = i + 1, False
            while j < n and src[j] != '\n' and (src[j] != '/' or 方括号):
                if src[j] == '\\':
                    j += 1
                elif src[j] == '[':
                    方括号 = True
                elif src[j] == ']':
                    方括号 = False
                j += 1
            i, 前一个 = j + 1, '值'
        elif ch == '}' and 括号深 == 0 and 模板栈:
            括号深, 在模板里, i = 模板栈.pop(), True, i + 1
        elif ch.isspace():
            i += 1
        elif ch.isalnum() or ch in '_$':
            j = i
            while j < n and (src[j].isalnum() or src[j] in '_$.'):
                j += 1
            前一个 = src[i:j] if src[i:j] in _可接正则 else '值'
            i = j
        else:
            if ch == '{':
                括号深 += 1
            elif ch == '}':
                括号深 -= 1
            前一个 = '值' if ch in ')]' else ch
            i += 1
    return ''.join(干净), 区间


def _值里的数(text, 代码, 区间, 属性式, 起=0, 止=None):
    """这些属性后面直接写的数：[(位置, 属性, 数)]。认得 13、'7px'、'8px 12px'；现算的（half * 2）不算。代码：字符串留白了的。"""
    找到 = []
    for m in 属性式.finditer(代码, 起, len(代码) if 止 is None else 止):
        值的区间 = next(((a, b) for a, b in 区间 if a == m.end() + 1), None)   # 值是字符串
        数们 = _px数.finditer(text, *值的区间) if 值的区间 else filter(None, [_JS数.match(代码, m.end())])
        找到 += [(n.start(), m.group(1), n.group(1)) for n in 数们]
    return 找到


def _style里(代码):
    """组件里每个 style={…} 括住的范围。别处的宽高是数据（图片多大、按什么比例），不归这里管。"""
    for m in re.finditer(r'\bstyle=\{', 代码):
        深, 止 = 1, m.end()
        while 深 and 止 < len(代码):
            深 += {'{': 1, '}': -1}.get(代码[止], 0)
            止 += 1
        yield m.end(), 止


def 查js(text, 间距档, 管尺寸=False):
    """管尺寸：正式版网页的组件（.tsx）里，style 直接写的宽高、圆角、停的位置也拦。"""
    干净, 区间 = _拆js(text)
    代码 = 干净
    for a, b in 区间:
        代码 = 代码[:a] + ' ' * (b - a) + 代码[b:]
    问题 = []
    在字符串里 = lambda k: any(a <= k < b for a, b in 区间)
    for a, b in 区间:
        for m in _十六进制色.finditer(text, a, b):
            问题.append((m.start(), '颜色', '字符串里写死了颜色 %s' % m.group(0)))
        for m in _颜色函数.finditer(text, a, b):
            问题.append((m.start(), '颜色', '字符串里写死了颜色 %s' % _颜色函数全文(text, m, b)))
    for m in _JS字号.finditer(干净):
        末 = m.end() - 1
        if any(a <= 末 < b for a, b in 区间):
            问题.append((m.start(2), '字号', '%s 写死了字号 %s' % (m.group(1), m.group(2))))
    for m in _JS数字字号.finditer(干净):
        if not 在字符串里(m.start(1)):
            问题.append((m.start(1), '字号', 'fontSize 写死了字号 %s' % m.group(1)))
    for 位置, 属性, 数 in _值里的数(text, 代码, 区间, _JS间距属性):
        if float(数) != 0 and float(数) not in 间距档:
            问题.append((位置, '间距', '%s 里的 %s 不在间距档上' % (属性, 数)))
    for 起, 止 in _style里(代码) if 管尺寸 else ():
        for 位置, 属性, 数 in _值里的数(text, 代码, 区间, _JS尺寸属性, 起, 止):
            if float(数) > _尺寸放过:
                问题.append((位置, '尺寸', '%s 直接写了尺寸 %s' % (属性, 数)))
    return 问题


def 查swift(text):
    """外框自己画的东西也只用 DESIGN.md 的颜色、字号。注释行不查。"""
    干净 = re.sub(r'//[^\n]*', lambda m: ' ' * len(m.group(0)), text)
    return [(m.start(), 种类, '写死了%s %s' % (种类, m.group(0))) for 样子, 种类 in _Swift写死 for m in 样子.finditer(干净)]


def _读豁免名单(提醒):
    p = 仓库根 / 豁免名单路径
    text = p.read_text(encoding='utf-8', errors='replace') if p.is_file() else None
    if text is None:
        提醒.append('找不到 %s，当作名单是空的。' % 豁免名单路径)
        return []
    名单 = []
    for 行 in text.splitlines():
        行 = re.sub(r'\s+#.*$', '', 行).strip()
        if not 行 or 行.startswith('#'):
            continue
        行 = 行[2:] if 行.startswith('./') else 行
        名单.append(行)
        if not (仓库根 / 行).exists():
            提醒.append('%s 里的「%s」已经不存在了，可以把这一行删掉。' % (豁免名单路径, 行))
    return 名单


def _要查样式(path, 名单):
    if path in 令牌文件们:
        return False
    if path.startswith('web/src/'):
        if not path.endswith(('.css', '.ts', '.tsx')) or path.endswith(('.test.ts', '.test.tsx')):
            return False
    elif path.startswith('新原型/') and path.endswith(('.css', '.js')):
        名 = path[len('新原型/'):]
        if path == '新原型/图标.js' or 名.startswith('检查/'):
            return False
        if '/' not in 名 and 名.startswith('数据-') and 名.endswith('.js'):
            return False
    elif not (path.startswith('app/Sources/Shell/') and path.endswith('.swift')):
        return False
    return not any(path == x or (x.endswith('/') and path.startswith(x)) for x in 名单)


def 查(候选路径们, 读, 档, 档来源, 提醒):
    """从候选路径里挑出要查的样式文件，用 读(路径) 拿内容（拿不到给 None），返回给人看的问题列表；都没问题返回空列表。
    档是间距档（px 数的列表），档来源是一句话说明它从哪来，写进「怎么改」里。"""
    名单 = _读豁免名单(提醒)
    要查 = [p for p in 候选路径们 if _要查样式(p, 名单)]
    if not 要查:
        return []
    按文件 = []
    for path in sorted(要查):
        text = 读(path)
        # 生成令牌.py 单独生成的颜色卡（DESIGN.md 里写了「→ 文件名」的组）：和 tokens.css 一样是令牌本身，不查
        if text is None or text.startswith(_生成的令牌):
            continue
        是css = path.endswith('.css')
        if 是css:
            找到 = 查css(text, 档, 正式版=path.startswith('web/src/'))
        else:
            找到 = 查swift(text) if path.endswith('.swift') else 查js(text, 档, 管尺寸=path.endswith('.tsx'))
        if not 找到:
            continue
        行首 = [0] + [k + 1 for k, ch in enumerate(text) if ch == '\n']
        行们 = text.split('\n')
        条目 = []
        for 偏移, 种类, 说明 in sorted(找到):
            行号 = bisect_right(行首, 偏移)
            状态 = _例外(行们[行号 - 1], not 是css)
            if 状态 == '放过':
                continue
            if 状态 == '缺原因':
                说明 += '（这行的「样式例外」没写原因，不算数）'
            if (行号, 说明) not in 条目:
                条目.append((行号, 说明))
        if 条目:
            按文件.append((path, 条目))
    if not 按文件:
        return []
    档文字 = ' '.join(('%g' % x) for x in 档)
    问题 = []
    for path, 条目 in 按文件:
        问题.append(path + '\n' + '\n'.join('    第 %d 行：%s' % x for x in 条目))
    问题.append('怎么改：\n'
                '    · 颜色 → 换成令牌里的颜色变量，写 var(--…)（正式版网页的令牌在 web/src/styles/tokens.css，新原型的在 设计令牌.css）\n'
                '    · 字号 → 换成字体令牌，比如 font: var(--type-…)\n'
                '    · 间距 → padding / margin / gap 只用间距档：0 %s（px；%s），最好直接写 var(--sp-…)\n'
                '    · 层级 → 正式版网页的 z-index 只用层级令牌，写 var(--z-…)（谁盖住谁在 DESIGN.md「层级」一组里）\n'
                '    · 尺寸 → 正式版网页的宽高、圆角、停的位置写 var(--…)；没有合适的，在 DESIGN.md「零件尺寸」加一个，'
                '写上是什么的尺寸，再跑 python3 工具/生成令牌.py\n'
                '    · 细线 → 整条边的线用 box-shadow: inset 0 .5px 0 var(--c-hairline)；两头要缩进的分隔线用 1px 高、'
                '上半透明的背景条（照 样式-外壳.css「每条之间的分隔线」）\n'
                '    · 确实要写死的（比如来源原色、看大图的黑底），在那一行加注释 /* 样式例外：原因 */（CSS）'
                '或 // 样式例外：原因（JS、Swift）\n'
                '    · 整个文件还没换装的，先把它加进 %s，换完再删掉那一行' % (档文字, 档来源, 豁免名单路径))
    return 问题
