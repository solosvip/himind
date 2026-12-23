#!/usr/bin/env python3
"""Swift 测试走入口（会话钩子，登记在 docs/agents/钩子登记册.md；2026-12-03 用户定）。

挂在 AI 执行命令之前：Claude Code 的项目配置 .claude/settings.json 里的 PreToolUse 钩子、匹配 Bash，从标准输入拿到这次要执行的命令。
命令里直接跑 Swift 全套测试（`swift test` 没带 --filter，也不是只列测试名、看帮助）时拦下（退出码 2，说明写到 stderr，AI 看得到），
叫它改用检查入口 工具/跑检查.sh 应用；拦下、记触发日志、提醒末尾那句登记战绩的话，都经护栏套件的 scripts/guard/hook_runtime.py
（日志在 docs/agents/钩子触发日志.log，*.log 不进 git）。

为什么要它：直接敲 swift test 不限同时跑几条，几百条一起放出去，各自的假后台抢不到线程，成片「秒没等到回话」，
看着像代码坏了（2026-12-03 撞到过：AI 拿这个结果判断「main 上也坏」，先推了 PR；docs/事故档案.md「Swift 全套直接跑成片超时」）。
检查入口先编好、同时最多 6 条（见 工具/跑检查.sh 的 application_tests）。

只认真正要执行的 swift test：写在引号里的（grep "swift test"）、嵌入文档里的（提交说明）不算。
钩子自己出错不拦：它挂在每一条命令前，拦了就什么都做不了；出错记一行触发日志。
要兼容 Python 3.9（CI 虚拟机里是 3.9）；它的小测试是 工具/Swift测试走入口的测试.py。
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

钩子名 = 'Swift 测试走入口'

说明 = '''【Swift 测试走入口】这条命令直接跑 Swift 全套测试（swift test 没带 --filter），先停一下。
直接敲 swift test 不限同时跑几条，几百条一起放出去，各自的假后台抢不到线程，成片「秒没等到回话」，看着像代码坏了
（2026-12-03 撞到过，docs/事故档案.md「Swift 全套直接跑成片超时」）。
平时只跑改到的那一组：swift test --filter <组名或测试名>；完整的在 CI 虚拟机里跑，本机不先跑一遍（AGENTS.md H 段「检查只跑一遍」）。
真要在本机跑全套（比如 CI 没过要复现），走检查入口：zsh 工具/跑检查.sh 应用（会先编好，同时最多 6 条；只改了外框写「外框」）。'''

# 一段命令前面可以有的：环境变量、这几个只是「再跑后面那条」的词
前缀词 = {'time', 'exec', 'command', 'nohup', 'env', 'caffeinate', 'noglob', 'builtin', '!'}
# 带着这些的不是跑全套：挑了几条、只列名字、看帮助
放行的参数 = re.compile(r'^(--filter(=.*)?|--list-tests|-l|--help|-h)$')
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


def 跑全套(段):
    i = 0
    while i < len(段) and (段[i] in 前缀词 or 环境变量.match(段[i])):
        i += 1
    if len(段) < i + 2 or Path(段[i]).name != 'swift' or 段[i + 1] != 'test':
        return False
    return not any(放行的参数.match(词) for 词 in 段[i + 2:])


def 要拦(command):
    try:
        return any(跑全套(段) for 段 in 一段段(command))
    except ValueError:
        # 引号没配对（多半是写了一半的命令）：看不懂就不拦
        return False


def main():
    hook_runtime.utf8_stdio()
    if os.environ.get('HIMIND_HOOK_LOG'):  # 小测试把日志换成临时文件
        hook_runtime.TRIGGER_LOG = Path(os.environ['HIMIND_HOOK_LOG'])
    try:
        收到 = json.loads(sys.stdin.read() or '{}')
        command = hook_runtime.command_of(收到 if isinstance(收到, dict) else {})
        要 = 要拦(command)
    except Exception as 错:  # noqa: BLE001  挂在每条命令前：自己出错不拦，记下来
        hook_runtime.safe_log(钩子名, '钩子出错', str(错).split('\n')[0])
        return 0
    if 要:
        hook_runtime.block_with(钩子名, '拦下', command.split('\n')[0][:120], 说明)  # 退出码 2
    return 0


if __name__ == '__main__':
    sys.exit(main())
