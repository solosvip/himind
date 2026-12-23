#!/usr/bin/env python3
"""本机不跑测试（会话钩子，登记在 docs/agents/钩子登记册.md；2026-12-23 用户定：测试全放 GitHub 的机器上跑）。

挂在 AI 执行命令之前：Claude Code 的项目配置 .claude/settings.json 里的 PreToolUse 钩子、匹配 Bash，从标准输入拿到这次要执行的命令。
命令里真的要在这台电脑上跑测试（swift test、vitest、网页和插件的浏览器检查、全链路、检查入口）时拦下（退出码 2，说明写到 stderr，
AI 看得到），叫它推到 GitHub 上跑；拦下、记触发日志、提醒末尾那句登记战绩的话，都经护栏套件的 scripts/guard/hook_runtime.py
（日志在 docs/agents/钩子触发日志.log，*.log 不进 git）。

为什么要它：完整查一遍要开几十个浏览器、编一遍 Swift，在本机或本机的虚拟机里跑，用户的电脑卡到没法用；
GitHub 上几十台机器分着跑，一分钟左右就出结果。只查写法、不真跑的（tsc、zsh -n、提交前检查）不拦；编应用装新版也不拦。
用户当面同意在本机跑这一回的（GitHub 坏了、要在真窗口里复现），命令前面写 HIMIND_LOCAL_TEST=yes，放行，记进触发日志。

只认真正要执行的命令：写在引号里的（grep "swift test"）、嵌入文档里的（提交说明）不算。
钩子自己出错不拦：它挂在每一条命令前，拦了就什么都做不了；出错记一行触发日志。
要兼容 Python 3.9；它的小测试是 工具/本机不跑测试的测试.py。
"""

import json
import os
import re
import shlex
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / 'scripts' / 'guard'))
import hook_runtime  # noqa: E402  拦下、记触发日志，和护栏套件的钩子一个写法

钩子名 = '本机不跑测试'

说明 = '''【本机不跑测试】这条命令要在这台电脑上跑测试，先停一下。
测试全在 GitHub 的机器上跑（2026-12-23 用户定：不占这台电脑，几十台分着跑，一分钟左右出结果）。
想看刚写的对不对：提交以后推成一条试跑分支，再看结果——
  git push origin HEAD:refs/heads/try/全套-<简称>
  python3 工具/CI/看检查.py try/全套-<简称> 等
只想试几份、只查写法，写在 README「跑检查」。
用户当面同意在本机跑这一回的（GitHub 坏了、要在真窗口里复现），命令前面写 HIMIND_LOCAL_TEST=yes。'''

# 一段命令前面可以有的：环境变量、这几个只是「再跑后面那条」的词
前缀词 = {'time', 'exec', 'command', 'nohup', 'env', 'caffeinate', 'noglob', 'builtin', '!'}
环境变量 = re.compile(r'^[A-Za-z_][A-Za-z0-9_]*=')


def 去掉嵌入文档(command):
    """<<EOF … EOF 里的字是写给命令的内容（常见的是提交说明），不是命令，先拿掉。"""
    行们, 等着 = [], []
    for 行 in command.split('\n'):
        if 等着:
            if 行.strip() == 等着[0]:
                等着.pop(0)
            continue
        行们.append(行)
        等着 += [m.group(2) for m in re.finditer(r'<<-?\s*([\'"]?)([A-Za-z_][A-Za-z0-9_]*)\1', 行)]
    return '\n'.join(行们)


def 一段段(command):
    """把命令切成一段段（; && || | ( ) 换行隔开），每段是它的词；引号里的算一个词，重定向不算隔开。"""
    文字 = 去掉嵌入文档(command).replace('\\\n', ' ')
    lex = shlex.shlex(文字, posix=True, punctuation_chars='();<>|&\n')
    lex.whitespace = ' \t\r'
    lex.whitespace_split = True
    段, 这段 = [], []
    for 词 in lex:
        if 词 and set(词) <= set(';|&()\n'):
            段.append(这段)
            这段 = []
        else:
            这段.append(词)
    段.append(这段)
    return 段


def 一个词以后(段, i, 带值的=()):
    """从第 i 个词起，跳过选项（带值的连值一起跳），回剩下的。"""
    while i < len(段) and 段[i].startswith('-'):
        i += 2 if 段[i] in 带值的 else 1
    return 段[i:]


def 跑测试的脚本(脚本, 后面):
    """这个脚本是不是真跑测试的。只看名字和放在哪，不看内容。"""
    名 = Path(脚本).name
    if 名 in ('跑检查.py', '跑检查.sh', 'browserCheck.sh', 'compareMain.sh') or 名.endswith('端到端.sh'):
        return True
    if 名 == '跑Swift测试.py':
        return 后面[:1] == ['跑']
    # 网页检查一串一个脚本（web/checks/notes.sh），单独跑也要开浏览器
    return 名.endswith('.sh') and Path(脚本).parent.name == 'checks'


def 跑测试(段):
    """这一段命令是不是在本机跑测试。"""
    i = 0
    while i < len(段) and (段[i] in 前缀词 or 环境变量.match(段[i])):
        i += 1
    if i >= len(段):
        return False
    程序, 后面 = Path(段[i]).name, 段[i + 1:]
    if 程序 == 'swift':
        return 后面[:1] == ['test'] and not any(词 in ('--list-tests', '-l', '--help', '-h') for 词 in 后面)
    if 程序 in ('npx', 'pnpx'):
        后面 = 一个词以后(后面, 0, ('-p', '--package'))
        程序, 后面 = (Path(后面[0]).name, 后面[1:]) if 后面 else ('', [])
    if 程序 == 'vitest':
        return not any(词 in ('list', '--help', '-h', '--version', '-v') for 词 in 后面[:1])
    if 程序 in ('npm', 'pnpm', 'yarn'):
        后面 = 一个词以后(后面, 0, ('--prefix', '-C', '--dir', '-w', '--workspace'))
        if 后面[:1] in (['run'], ['run-script']):
            后面 = 一个词以后(后面, 1)
        return bool(后面) and re.match(r'^(t|test|check)(:.*)?$', 后面[0]) is not None
    if 程序 in ('zsh', 'bash', 'sh') or 程序.startswith('python'):
        # zsh -n 只查写法；-c、-m 后面跟的不是脚本
        if any(词 in ('-n', '-c', '-m') for 词 in 后面[:1]):
            return False
        后面 = 一个词以后(后面, 0)
        return bool(后面) and 跑测试的脚本(后面[0], 后面[1:])
    return 跑测试的脚本(段[i], 后面)


def 要拦(command):
    """('拦下'|'用户同意'|'', 是哪一段)。"""
    try:
        for 段 in 一段段(command):
            if 跑测试(段):
                return ('用户同意' if 'HIMIND_LOCAL_TEST=yes' in 段 else '拦下'), ' '.join(段)
    except ValueError:
        pass   # 引号没配对（多半是写了一半的命令）：看不懂就不拦
    return '', ''


def main():
    hook_runtime.utf8_stdio()
    if os.environ.get('HIMIND_HOOK_LOG'):  # 小测试把日志换成临时文件
        hook_runtime.TRIGGER_LOG = Path(os.environ['HIMIND_HOOK_LOG'])
    try:
        收到 = json.loads(sys.stdin.read() or '{}')
        command = hook_runtime.command_of(收到 if isinstance(收到, dict) else {})
        结果, 哪一段 = 要拦(command)
    except Exception as 错:  # noqa: BLE001  挂在每条命令前：自己出错不拦，记下来
        hook_runtime.safe_log(钩子名, '钩子出错', str(错).split('\n')[0])
        return 0
    if 结果 == '用户同意':
        hook_runtime.safe_log(钩子名, '用户同意，放行', 哪一段[:120])
    elif 结果:
        hook_runtime.block_with(钩子名, '拦下', 哪一段[:120], 说明)  # 退出码 2
    return 0


if __name__ == '__main__':
    sys.exit(main())
