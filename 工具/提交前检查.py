#!/usr/bin/env python3
"""提交前检查：提交之前自动查下面这些，有一条不过就不让提交，并说清楚哪个文件、第几行、什么问题、怎么改。

  一、文件行数：改由护栏套件查（scripts/guard/，数字在 scripts/guard/guard.json；提交前由 .githooks/pre-commit 先跑它），这里不再查。
  二、设计令牌：DESIGN.md 的令牌区要照 工具/生成令牌.py 开头说明的写法写，它能读懂才算过；
      正式版网页的 web/src/styles/tokens.css 和单独的颜色卡要和它生成出来的一字不差（改了 DESIGN.md 忘了重新生成就拦下）。
      这条的小测试是 工具/提交前检查的测试.py。
  三、样式里写死的值：新原型/ 下的 .css .js、web/src/ 下的 .css .ts .tsx 不许直接写颜色、字号，间距只能用间距档；
      细线不许用 .5px 的高、宽、边框、背景条画（有的位置画不出来、有的画成两倍粗）。
      web/src/ 里还不许直接写层级、尺寸（宽高、圆角、停的位置）；外框 app/Sources/Shell/ 不许直接写颜色、字号。
      某一行确实要写死，在那一行加注释 /* 样式例外：原因 */（CSS）或 // 样式例外：原因（JS、Swift）。
      怎么查的在 工具/查样式.py，它的小测试是 工具/查样式的测试.py。
  四、豁免名单 工具/样式豁免.txt：还没换装的旧文件先列在里面，第三条不查它们。
  五、文档位置：改由护栏套件查（scripts/guard/，数字在 scripts/guard/guard.json；提交前由 .githooks/pre-commit 先跑它），这里不再查。
  六、快捷键写法：web/src/、app/Sources/ 里写的快捷键，修饰键照 ⌃⌥⇧⌘ 的顺序写（「⇧⌘↩」，不写「⌘⇧↩」；DESIGN.md「字」）。
      某一行确实要写反（比如测试里故意写错的），在那一行写「快捷键例外：原因」。
  七、检查里找菜单项：web/checks/、工具/全链路检查/ 里在菜单里找项（「.menu [role=…]」「.menu .menu-item」）要写成
      「.menu:not([data-leaving]) …」。刚关的菜单要淡出一会儿才拿掉，排在新菜单前面，脚本点中它照样会执行，
      存的是它打开时的旧样子（CI 慢时才撞上：2026-11-20 PR #108）。确实要查淡出中的，在那一行写「菜单例外：原因」。
  八、测试里读地址：app/Tests/ 里不用系统共用的网络会话（URLSession.shared），用 TestHTTP.session（不带缓存）。
      共用的那个照后台回的 Cache-Control 记住整份回话，测试的时钟停住、地址里的版本号各条一样，端口偶尔撞上同一个，
      就读到别的测试那一份（偶发不过：待定第 50 张）。注释行不查；确实要用的，在那一行写「会话例外：原因」。
  九、界面文字不带省略号：web/src/、app/Sources/、浏览器插件/ 的代码里，文字后面不写「…」（2026-12-01 用户定；DESIGN.md「十五」）。
      注释、测试、假数据不查；截断长文的，在那一行写「省略号例外：原因」。
  十、合并冲突没合完：文件里有行首的「<<<<<<< 」「>>>>>>> 」就拦下（冲突没合好就提交，2026-12-02 撞到过）；二进制文件不查。
  十一、版本管理.md 的旧条目不许变短：旧条目一条不少、先后不变、行数不少（改字可以）。
      提交时和上一版比；--all 时和 origin/main 比（分叉点算得出就和分叉点比）。
  十二、行宽：改由护栏套件查（scripts/guard/，数字在 scripts/guard/guard.json；提交前由 .githooks/pre-commit 先跑它），这里不再查。
  十三、插件版本：浏览器插件/ 里（不算 检查/）有文件改了，manifest.json 的 version 要比原来大，不然 Chrome 里的插件不会自己更新。
      怎么查的在 工具/查插件版本.py（比的对象和十一一样），它的小测试是 工具/查插件版本的测试.py。
  十四、作废网络会话：app/ 里不用 invalidateAndCancel，用 finishTasksAndInvalidate（先等任务做完、或自己取消掉）。
      Linux 的 invalidateAndCancel 去数没做完的任务，和正在划掉的撞上，整个检查程序就崩（偶发，待定第 226 张）。
      注释行不查；确实要用的，在那一行写「作废例外：原因」。
  十五、脚本里的 $名字[0]：.sh、.zsh 里不写。zsh 的数组从 1 数起，$名字[0] 永远取不到东西，set -u 下整段脚本当场断掉、连收尾都不做；
      多半是想在引号里写「变量后面跟着 [0]」（页面里的式子），要写成 ${名字}[0]。注释行不查。
  十六、测试里空等：app/Tests/ 里「for _ in Patience()」等一件事时，每一圈都要歇一下（Task.sleep），也不写成「in Patience() where 还没好」。
      不歇的几条一起等，机器的几个核全被占满，后台不着急的活两分钟都轮不上，等的那件事就一直不来（待定第 273 张）。
      每一圈本来就在等一件真的事（等后台回话）的，在那一行写「空等例外：原因」。

用法（在仓库根目录运行）：
  python3 工具/提交前检查.py          查这次要提交的文件（git add 过的），内容也按要提交的版本查
  python3 工具/提交前检查.py --all    手动体检：查仓库里所有受 git 管的文件，连同还没 git add 的新文件

自动运行：仓库里的 .githooks/pre-commit 先跑护栏套件，再经 工具/跑检查.py 快 调用本脚本（scripts/guard/guard.json 的 pre_commit_commands）。
启用一次即可（在仓库根目录运行）：git config core.hooksPath .githooks（开 Claude Code 会话时自动启用）
"""

import importlib.util
import re
import subprocess
import sys
from pathlib import Path

仓库根 = Path(__file__).resolve().parent.parent
源码后缀 = ('.js', '.mjs', '.cjs', '.jsx', '.ts', '.mts', '.tsx', '.css', '.html', '.py', '.swift', '.sh')
默认间距档 = [2, 4, 6, 8, 12, 16, 20, 24, 32, 48]
DESIGN = 'DESIGN.md'


# ———— 读 git 和文件 ————

class 检查出错(Exception):
    """检查脚本自己跑不下去（不是被查文件的问题）。"""


def _git(*args, 允许失败=False):
    r = subprocess.run(('git',) + args, cwd=str(仓库根), stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if r.returncode != 0:
        if 允许失败:
            return None
        raise 检查出错('git %s 出错：%s' % (' '.join(args), r.stderr.decode('utf-8', 'replace').strip()))
    return r.stdout


def _解码(b):
    return None if b is None else b.decode('utf-8', 'replace').replace('\r\n', '\n')


def _读暂存区(path):
    return _解码(_git('cat-file', 'blob', ':' + path, 允许失败=True))


def _读上一版(path):
    return _解码(_git('cat-file', 'blob', 'HEAD:' + path, 允许失败=True))


def _读硬盘(path):
    p = 仓库根 / path
    return p.read_text(encoding='utf-8', errors='replace') if p.is_file() else None


def _这次提交的改动():
    """[(状态字母, 路径, 改名前的路径或 None)]；状态：A 新增 M 修改 D 删除 R 改名 C 复制 T 类型变化。"""
    # 不写 HEAD：仓库里第一次提交（还没有 HEAD）时 git 会自动当成和空仓库比
    raw = _git('diff', '--cached', '--name-status', '-z', '-M')
    parts = raw.decode('utf-8', 'surrogateescape').split('\0')
    out, i = [], 0
    while i < len(parts) and parts[i]:
        状态 = parts[i][0]
        if 状态 in 'RC':
            out.append((状态, parts[i + 2], parts[i + 1]))
            i += 3
        else:
            out.append((状态, parts[i + 1], None))
            i += 2
    return out


def _受管文件():
    # 连同还没 git add 的新文件（本机自测 --all 时才有；被 .gitignore 挡掉的不算）：只列 git 管着的，新文件自测说过了，
    # 提交时才拦下（2026-12-04）
    out = _git('ls-files', '-z', '--cached', '--others', '--exclude-standard')
    return [p for p in out.decode('utf-8', 'surrogateescape').split('\0') if p]


def _载入(名):
    """载入 工具/ 里的另一个脚本，不在 工具/ 里留 __pycache__。"""
    sys.dont_write_bytecode = True
    spec = importlib.util.spec_from_file_location(名, str(Path(__file__).resolve().parent / (名 + '.py')))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


# ———— 二、设计令牌 ————
# 新原型已定稿，它的 设计令牌.css 停在定稿时的样子，不查；正式版网页的令牌文件要和 DESIGN.md 生成的一样。

def 查设计令牌(全量, 改动, 生成令牌, 提醒):
    if not 全量 and not any(p == DESIGN or p.startswith(生成令牌.输出文件夹) for _, p, _o in 改动):
        return []
    读 = _读硬盘 if 全量 else _读暂存区
    return 核对令牌(读(DESIGN), 读, 生成令牌, 提醒)


def 核对令牌(design, 读, 生成令牌, 提醒):
    """design 是 DESIGN.md 的全文（没有就是 None），读(相对路径) 给出令牌文件的全文（没有就是 None）：
    tokens.css 和单独的颜色卡都要和生成的一样。返回问题列表，跳过的原因记进 提醒。小测试在 工具/提交前检查的测试.py。"""
    if design is None:
        提醒.append('DESIGN.md 还没有（或还没 git add），先跳过「设计令牌」这条检查。')
        return []
    try:
        groups = 生成令牌.parse(design)
    except 生成令牌.NoTokenArea:
        提醒.append('DESIGN.md 里还没有令牌区，先跳过「设计令牌」这条检查。')
        return []
    except 生成令牌.TokenError as e:
        return ['DESIGN.md 的令牌区写法有错：%s\n    怎么改：照 工具/生成令牌.py 开头说明的写法改好。' % e]
    if any(读(path) != text for path, text in 生成令牌.render_all(groups).items()):
        return [生成令牌.对不上的提示 + '，和 DESIGN.md 一起提交（git add）。']
    return []


# ———— 三、样式里写死的值（细节在 工具/查样式.py） ————

def _间距档(全量, 生成令牌):
    for 读 in ((_读硬盘,) if 全量 else (_读暂存区, _读硬盘)):
        text = 读(DESIGN)
        if text is None:
            continue
        try:
            档 = 生成令牌.spacing_steps(生成令牌.parse(text))
        except (生成令牌.NoTokenArea, 生成令牌.TokenError):
            档 = []
        return (档, '来自 DESIGN.md 的 sp- 令牌') if 档 else (默认间距档, 'DESIGN.md 还没有 sp- 令牌，先用默认档')
    return 默认间距档, 'DESIGN.md 还没有，先用默认档'


def 查样式(全量, 改动, 生成令牌, 提醒):
    候选 = _受管文件() if 全量 else [p for s, p, _o in 改动 if s != 'D']
    档, 档来源 = _间距档(全量, 生成令牌)
    return _载入('查样式').查(候选, _读硬盘 if 全量 else _读暂存区, 档, 档来源, 提醒)


# ———— 六、快捷键写法 ————

修饰键顺序 = '⌃⌥⇧⌘'
快捷键查的地方 = ('web/src/', 'app/Sources/')


def 查快捷键(全量, 改动):
    候选 = _受管文件() if 全量 else [p for s, p, _o in 改动 if s != 'D']
    读 = _读硬盘 if 全量 else _读暂存区
    问题 = []
    for path in 候选:
        if path.startswith(快捷键查的地方) and path.endswith(源码后缀):
            问题 += 核对快捷键(path, 读(path) or '')
    return 问题


def 核对快捷键(path, text):
    """一个文件里修饰键顺序写反的地方；不读文件，小测试在 工具/提交前检查的测试.py。"""
    问题 = []
    for 行号, 行 in enumerate(text.splitlines(), 1):
        if '快捷键例外：' in 行:
            continue
        for m in re.finditer('[%s]{2,}' % 修饰键顺序, 行):
            键 = m.group()
            对的 = ''.join(sorted(set(键), key=修饰键顺序.index))
            if 键 != 对的:
                问题.append('%s 第 %d 行：「%s」的修饰键顺序不对。\n'
                          '    怎么改：照 ⌃⌥⇧⌘ 的顺序写成「%s」；确实要这样写的，在那一行写「快捷键例外：原因」。' % (path, 行号, 键, 对的))
    return 问题


# ———— 七、检查里找菜单项 ————

菜单查的地方 = ('web/checks/', '工具/全链路检查/')
# 「.menu」后面紧跟空格（往里找项）的；「.menu:not(…)」「.menu[data-leaving]」「'.menu'」「.menu-item」都不算
_没排除淡出 = re.compile(r'\.menu(?![\w-])\s+[\[.a-zA-Z]')


def 查菜单项(全量, 改动):
    候选 = _受管文件() if 全量 else [p for s, p, _o in 改动 if s != 'D']
    读 = _读硬盘 if 全量 else _读暂存区
    问题 = []
    for path in 候选:
        if path.startswith(菜单查的地方) and path.endswith(源码后缀):
            问题 += 核对菜单项(path, 读(path) or '')
    return 问题


def 核对菜单项(path, text):
    """一个文件里在菜单里找项、却没排除淡出中菜单的地方；不读文件，小测试在 工具/提交前检查的测试.py。"""
    问题 = []
    for 行号, 行 in enumerate(text.splitlines(), 1):
        if '菜单例外：' not in 行 and _没排除淡出.search(行):
            问题.append('%s 第 %d 行：在菜单里找项没排除淡出中的菜单。\n'
                      '    怎么改：写成「.menu:not([data-leaving]) …」；确实要查淡出中的，在那一行写「菜单例外：原因」。' % (path, 行号))
    return 问题


# ———— 八、测试里读地址 ————

def 查共用会话(全量, 改动):
    候选 = _受管文件() if 全量 else [p for s, p, _o in 改动 if s != 'D']
    读 = _读硬盘 if 全量 else _读暂存区
    问题 = []
    for path in 候选:
        if path.startswith('app/Tests/') and path.endswith('.swift'):
            问题 += 核对共用会话(path, 读(path) or '')
    return 问题


def 核对共用会话(path, text):
    """一个测试文件里用系统共用网络会话的地方；不读文件，小测试在 工具/提交前检查的测试.py。"""
    问题 = []
    for 行号, 行 in enumerate(text.splitlines(), 1):
        if 'URLSession.shared' in 行 and not 行.lstrip().startswith('//') and '会话例外：' not in 行:
            问题.append('%s 第 %d 行：测试里用了系统共用的网络会话 URLSession.shared。\n'
                      '    怎么改：换成 TestHTTP.session（不带缓存）；确实要用的，在那一行写「会话例外：原因」。' % (path, 行号))
    return 问题


# ———— 十四、作废网络会话 ————

def 查作废会话(全量, 改动):
    候选 = _受管文件() if 全量 else [p for s, p, _o in 改动 if s != 'D']
    读 = _读硬盘 if 全量 else _读暂存区
    问题 = []
    for path in 候选:
        if path.startswith('app/') and path.endswith('.swift'):
            问题 += 核对作废会话(path, 读(path) or '')
    return 问题


def 核对作废会话(path, text):
    """一个 Swift 文件里用 invalidateAndCancel 的地方；不读文件，小测试在 工具/提交前检查的测试.py。"""
    问题 = []
    for 行号, 行 in enumerate(text.splitlines(), 1):
        if 'invalidateAndCancel' in 行 and not 行.lstrip().startswith('//') and '作废例外：' not in 行:
            问题.append('%s 第 %d 行：用 invalidateAndCancel 作废网络会话，Linux 上偶尔把整个检查程序弄崩。\n'
                      '    怎么改：任务都做完了、或自己取消掉了，换成 finishTasksAndInvalidate；确实要用的，在那一行写「作废例外：原因」。' % (path, 行号))
    return 问题


# ———— 十五、脚本里的 $名字[0] ————

_从零数 = re.compile(r'(?<!\\)\$[A-Za-z_]\w*\[0\]')


def 查从零数(全量, 改动):
    候选 = _受管文件() if 全量 else [p for s, p, _o in 改动 if s != 'D']
    读 = _读硬盘 if 全量 else _读暂存区
    问题 = []
    for path in 候选:
        if path.endswith(('.sh', '.zsh')):
            问题 += 核对从零数(path, 读(path) or '')
    return 问题


def 核对从零数(path, text):
    """一个脚本里写了 $名字[0] 的地方；不读文件，小测试在 工具/提交前检查的测试.py。"""
    问题 = []
    for 行号, 行 in enumerate(text.splitlines(), 1):
        for 撞上 in [] if 行.lstrip().startswith('#') else _从零数.findall(行):
            问题.append('%s 第 %d 行：%s 永远取不到东西（zsh 的数组从 1 数起），跑到这里整段脚本当场断掉。\n'
                      '    怎么改：想写「变量后面跟着 [0]」的，写成 ${%s}[0]；取头一个用 [1]。' % (path, 行号, 撞上, 撞上[1:-3]))
    return 问题


# ———— 十六、测试里空等 ————

_等着 = re.compile(r'^[^\n]*\bin Patience\(\)( where\b)?[^\n{]*\{', re.M)


def 查空等(全量, 改动):
    候选 = _受管文件() if 全量 else [p for s, p, _o in 改动 if s != 'D']
    读 = _读硬盘 if 全量 else _读暂存区
    问题 = []
    for path in 候选:
        if path.startswith('app/Tests/') and path.endswith('.swift'):
            问题 += 核对空等(path, 读(path) or '')
    return 问题


def 核对空等(path, text):
    """一个 Swift 测试里等着却不歇的地方；不读文件，小测试在 工具/提交前检查的测试.py。"""
    问题 = []
    for 找 in _等着.finditer(text):
        行 = text[找.start():].split('\n', 1)[0]
        if 行.lstrip().startswith('//') or '空等例外：' in 行:
            continue
        到, 深 = 找.end(), 1
        while 到 < len(text) and 深:
            深 += {'{': 1, '}': -1}.get(text[到], 0)
            到 += 1
        if 找[1] or 'sleep(' not in text[找.end():到]:
            问题.append('%s 第 %d 行：等的时候一圈圈空转，%s。几条一起这么等，机器的核全占满，别的活都轮不上。\n'
                      '    怎么改：写成 for _ in Patience() { guard 还没好 else { break }; try await Task.sleep(for: .milliseconds(10)) }；'
                      '每一圈本来就在等后台回话的，在那一行写「空等例外：原因」。'
                      % (path, text.count('\n', 0, 找.start()) + 1, '好了以后也不停下' if 找[1] else '中间不歇'))
    return 问题


# ———— 九、界面文字不带省略号 ————

省略号查的地方 = ('web/src/', 'app/Sources/', '浏览器插件/')
省略号查的后缀 = ('.ts', '.tsx', '.swift', '.js', '.html')
省略号不查 = re.compile(r'\.test\.|/fake/|/检查/|/design-spec/lib/fake')
# 汉字、字母、数字、右括号、右引号、代入的值后面紧跟一个「…」，再后面是引号、标签或行尾；「……」是「等等」，不算
_文字后的省略号 = re.compile('[\u4e00-\u9fff\\w）」)}]…(?=[\'"`<（]|\\s*$)')


def 查省略号(全量, 改动):
    候选 = _受管文件() if 全量 else [p for s, p, _o in 改动 if s != 'D']
    读 = _读硬盘 if 全量 else _读暂存区
    问题 = []
    for path in 候选:
        if path.startswith(省略号查的地方) and path.endswith(省略号查的后缀) and not 省略号不查.search(path):
            问题 += 核对省略号(path, 读(path) or '')
    return 问题


def 核对省略号(path, text):
    """一个文件里写在界面文字后面的省略号；不读文件，小测试在 工具/提交前检查的测试.py。"""
    问题 = []
    for 行号, 行 in enumerate(text.splitlines(), 1):
        if '省略号例外：' in 行 or re.match(r'\s*(//|/?\*|\{/\*)', 行):
            continue
        if _文字后的省略号.search(re.sub(r'\s//\s.*$', '', 行)):
            问题.append('%s 第 %d 行：界面文字后面带了省略号。\n'
                      '    怎么改：去掉「…」；是截断的长文，在那一行写「省略号例外：原因」。' % (path, 行号))
    return 问题


# ———— 合并冲突留下的标记 ————
# 2026-12-02：分支接上 main 时 版本管理.md 冲突了，没合好就提交，这里没拦，带着「<<<<<<<」进了提交（推之前自己发现的）。
# 只认行首的「<<<<<<< 」「>>>>>>> 」：单独一行「=======」在 Markdown 里是标题下划线，不算
_冲突标记 = re.compile(r'^(<{7}|>{7})( |$)')


def 查冲突标记(全量, 改动):
    候选 = _受管文件() if 全量 else [p for s, p, _o in 改动 if s != 'D']
    读 = _读硬盘 if 全量 else _读暂存区
    问题 = []
    for path in 候选:
        问题 += 核对冲突标记(path, 读(path) or '')
    return 问题


def 核对冲突标记(path, text):
    """一个文件里有没有合并冲突留下的标记；二进制文件不查。不读文件，小测试在 工具/提交前检查的测试.py。"""
    if '\0' in text:
        return []
    for 行号, 行 in enumerate(text.splitlines(), 1):
        if _冲突标记.match(行):
            return ['%s 第 %d 行：合并冲突留下的标记（<<<<<<<、=======、>>>>>>>）。\n'
                    '    怎么改：把两边的内容合好，删掉这几行标记再提交。' % (path, 行号)]
    return []


# ———— 十一、版本管理.md 的旧条目不许变短 ————
# 2026-12-02：几个 PR 轮流接上 main，版本管理.md 两边都往末尾加条目，两条的最后一行一字不差（「- 适合回退到此的情形：
# 不涉及（只改检查）。」），git 把这一行当成两边共有的放到冲突外面，合完前一条就少了这一行，一天丢了五回，检查都没拦。
# 旧条目改字可以（写错了更正），行数只许多不许少。
版本管理 = '版本管理.md'
_条目头 = re.compile(r'^## (v\d+(?:\.\d+)*)｜', re.M)


def 查版本条目(全量, 改动):
    if 全量:
        基 = _git('merge-base', 'HEAD', 'origin/main', 允许失败=True)  # CI 是浅克隆，算不出分叉点就和 origin/main 比
        旧 = _解码(_git('cat-file', 'blob', '%s:%s' % (基.decode().strip() if 基 else 'origin/main', 版本管理), 允许失败=True))
        新 = _读硬盘(版本管理)
    elif any(p == 版本管理 for _s, p, _o in 改动):
        旧, 新 = _读上一版(版本管理), _读暂存区(版本管理)
    else:
        return []
    return 核对版本条目(旧, 新) if 旧 and 新 else []


def _条目(text):
    """[(版本号, 这一条的各行)]，末尾的空行不算。"""
    头 = list(_条目头.finditer(text))
    return [(m.group(1), text[m.start():头[i + 1].start() if i + 1 < len(头) else len(text)].rstrip('\n').split('\n'))
            for i, m in enumerate(头)]


def 核对版本条目(旧, 新):
    """旧条目一条不少、先后不变、行数不少；新条目加在哪都行（PR 先后合，小号可能排在大号前面）。
    不读文件，小测试在 工具/提交前检查的测试.py。"""
    旧条, 新条 = _条目(旧), _条目(新)
    j = 0
    for 版本, 行 in 旧条:
        while j < len(新条) and 新条[j][0] != 版本:
            j += 1
        if j == len(新条):
            return ['%s：%s 这一条不见了，或者和前面的旧条目换了先后。\n'
                    '    怎么改：旧条目一条都不能少、先后不能变，照 main 上的放回去。' % (版本管理, 版本)]
        if len(新条[j][1]) < len(行):
            少了 = [x for x in 行 if x not in 新条[j][1]]
            return ['%s：%s 这一条原来 %d 行，现在只有 %d 行%s。\n'
                    '    怎么改：多半是接上 main 时合冲突，把它的最后一行合到了新条目后面；照 main 上的补回来。'
                    % (版本管理, 版本, len(行), len(新条[j][1]), '，少了「%s」' % 少了[0][:40] if 少了 else '')]
        j += 1
    return []


# ———— 汇总 ————

def main(argv):
    if any(a in ('-h', '--help') for a in argv):
        print(__doc__)
        return 0
    多余 = [a for a in argv if a != '--all']
    if 多余:
        print('看不懂的参数：%s。用法：python3 工具/提交前检查.py [--all]' % ' '.join(多余))
        return 1
    全量 = '--all' in argv
    try:
        生成令牌 = _载入('生成令牌')
        改动 = [] if 全量 else _这次提交的改动()
        提醒 = []
        结果 = [
            ('设计令牌', 查设计令牌(全量, 改动, 生成令牌, 提醒)),
            ('样式里写死的值', 查样式(全量, 改动, 生成令牌, 提醒)),
            ('快捷键写法', 查快捷键(全量, 改动)),
            ('检查里找菜单项', 查菜单项(全量, 改动)),
            ('测试里读地址', 查共用会话(全量, 改动)),
            ('作废网络会话', 查作废会话(全量, 改动)),
            ('脚本里的 $名字[0]', 查从零数(全量, 改动)),
            ('测试里空等', 查空等(全量, 改动)),
            ('界面文字不带省略号', 查省略号(全量, 改动)),
            ('合并冲突没合完', 查冲突标记(全量, 改动)),
            ('版本管理的旧条目', 查版本条目(全量, 改动)),
            ('插件版本', _载入('查插件版本').查(仓库根, 全量)),
        ]
    except Exception as e:  # 脚本自己的毛病：说清楚，照样拦下提交，免得没查就放过去
        import traceback
        print('提交前检查自己出错了，没法检查：%s\n这不是你文件的问题，把下面这段发给 AI 看。\n' % e)
        traceback.print_exc(file=sys.stdout)
        return 1
    for x in 提醒:
        print('提醒：' + x)
    没过 = [(标题, 问题) for 标题, 问题 in 结果 if 问题]
    if not 没过:
        print('提交前检查通过')
        return 0
    print('提交前检查没通过，改好下面这些再提交：')
    for 标题, 问题 in 没过:
        print('\n【%s】' % 标题)
        for x in 问题:
            print('  ' + x)
    return 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
