#!/usr/bin/env python3
"""盯着一条检查命令跑（第1段施工第 48 张）。

用法：python3 工具/盯着跑.py <几秒没动静就停> -- 命令 参数…

- 命令在一个假终端里跑：程序以为输出到屏幕，一行一行写出来，不再攒够 16 KB 才吐一块；
  CI 的日志里因此看得到跑到哪一条了。假终端两头都由盯着跑拿着，命令退出以后把剩下的读干净才收尾（见 跑）。
- 记着 Swift 测试哪几条「开始了还没跑完」。超过规定的秒数一行输出都没有，就印出这几条的名字，
  先抓一份命令那几个进程里每条线程停在哪（见 抓现场），再把命令连同它起的进程一起停掉，退出码 124；不再干等整套检查的时限。
- 自己收到取消（CI 取消检查时发的 SIGINT、SIGTERM），先停掉命令再退出，退出码 130。
- 命令崩了（Swift 印的「Program crashed」），把崩的原因和栈最上面几行另写一份到环境变量 HIMIND_CRASH_NOTE 说的文件里。
- 别的时候退出码和命令自己的一样。
"""
import os
import re
import select
import shutil
import signal
import subprocess
import sys
import time
from pathlib import Path

卡住的退出码 = 124
取消的退出码 = 130
# Swift Testing 每条测试开始、结束各印一行（`swift test` 在终端里的写法）
开始 = re.compile(r'Test (.+?) started\.')
结束 = re.compile(r'Test (.+?) (?:passed|failed) after|Test (.+?) skipped')
颜色 = re.compile(r'\x1b\[[0-9;]*m')
# 「💣 Program crashed: Illegal instruction at 0x…」，前面先印过一句「…: Backtracing from 0x…」，那句不算；栈一行一层：「0 0x… 函数 + 510 in 库」
崩 = re.compile(r'Program crashed: (?!.*Backtracing)(.+?)(?: at 0x[0-9a-f]+)?\s*$')
栈 = re.compile(r'^\d+ (?:\[[^\]]+\] )?0x[0-9a-f]+ (.+? in \S+)')
栈记几层 = 6
# 停住时抓的现场放这里：和全链路、截图对比的现场一样放在 /tmp/himind-shots/<仓库文件夹名>/ 下，没过时由工作流传成附件
现场 = os.environ.get('HIMIND_STALL_SCENE') or f'/tmp/himind-shots/{Path(__file__).resolve().parents[1].name}/盯着跑'


def 停掉(进程号):
    """先停命令那一组，再停它起的、自己另开了一组的（待定 162：SwiftPM 起真正跑检查的 swiftpm-testing-helper 就另开一组，
    整组停不到它，swift test 一停它的父进程成了 1、再也找不着，接着挂着）。所以先把子孙记下来，整组停完再一个个看。"""
    try:
        另外的 = 子孙(进程号)[1:]
    except (OSError, subprocess.SubprocessError):
        另外的 = []
    停组(进程号)
    for 信号, 等 in ((signal.SIGTERM, 5.0), (signal.SIGKILL, 0.0)):
        另外的 = [号 for 号 in 另外的 if 发信号(号, 信号)]
        截止 = time.monotonic() + 等
        while 另外的 and time.monotonic() < 截止:
            time.sleep(0.1)
            另外的 = [号 for 号 in 另外的 if 发信号(号, 0)]
        if not 另外的:
            return


def 发信号(号, 信号):
    """发出去了就是还在；已经没了回 False。"""
    try:
        os.kill(号, 信号)
        return True
    except ProcessLookupError:
        return False


def 停组(进程号):
    """先礼后兵：整组先 SIGTERM，等 5 秒还在就 SIGKILL。"""
    for 信号, 等 in ((signal.SIGTERM, 5.0), (signal.SIGKILL, 0.0)):
        try:
            os.killpg(进程号, 信号)
        except (ProcessLookupError, PermissionError):
            # 已经被别人停掉了（检查被取消时外面会把整棵进程树一起停）：macOS 对只剩僵尸的进程组回「不允许」
            try:
                os.waitpid(进程号, os.WNOHANG)
            except ChildProcessError:
                pass
            return
        截止 = time.monotonic() + 等
        while time.monotonic() < 截止:
            if os.waitpid(进程号, os.WNOHANG) != (0, 0):
                return
            time.sleep(0.1)


def 子孙(进程号):
    """这个进程和它起的所有进程（一层一层往下找）。"""
    号们 = [进程号]
    for 号 in subprocess.run(['pgrep', '-P', str(进程号)], capture_output=True, text=True, timeout=5).stdout.split():
        号们 += 子孙(int(号))
    return 号们


def 抓现场(进程号):
    """停掉之前，用 macOS 自带的 sample 把命令那几个进程每条线程停在哪抓 3 秒，一个进程一个文件放进 现场（先清掉上回的）。
    待定 92：「应用」二十几条互不相干的检查一起停住，猜是检查共用的线程被几条干等的占满了，要这份现场才查得清。
    抓不到（没有 sample、进程不让看）只说一声，不挡着停。"""
    try:
        号们 = 子孙(进程号)
        shutil.rmtree(现场, ignore_errors=True)
        os.makedirs(现场)
        抓 = []
        # Linux 上没有 sample：各线程的那份抓不了，各任务在等什么照抓
        for 号 in 号们 if shutil.which('sample') else []:
            名字 = subprocess.run(['ps', '-o', 'comm=', '-p', str(号)], capture_output=True, text=True, timeout=5).stdout.strip()
            文件 = os.path.join(现场, f'{os.path.basename(名字) or "进程"}-{号}.txt')
            抓.append(subprocess.Popen(['sample', str(号), '3', '-file', 文件], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL))
        for 一个 in 抓:
            一个.wait(timeout=60)
        抓到 = sorted(os.listdir(现场))
        任务 = 抓任务(号们)
    except (OSError, subprocess.SubprocessError) as 错:
        print(f'━━ 盯着跑：没抓到各线程停在哪：{错}', flush=True)
        return
    几样 = ([f'各线程停在哪（sample，{len(抓到)} 个进程）'] if 抓到 else []) + ([f'各任务在等什么（swift-inspect，{任务} 个进程）'] if 任务 else [])
    if 几样:
        print(f'━━ 盯着跑：停掉之前抓了一份{"、".join(几样)}：{现场}', flush=True)
    else:
        print(f'━━ 盯着跑：没抓到各线程停在哪（sample 一个都没抓成，{len(号们)} 个进程）', flush=True)


def 抓任务(号们):
    """只在 CI 里：sample 抓完以后，再用 swift-inspect 把每个进程里 Swift 的任务等在哪、actor 什么状态印下来，一个进程一个「-任务.txt」。
    待定 155：停住时测试进程里一条干活的线程都没有，二十几条互不相干的检查一起不动，sample 看不出它们卡在哪个 await；
    这份能看出每条用例是在 Swift Testing 的排队里等位置（resume function 是 _runTestCases）还是在检查里等一个回话，排队那个 actor 有没有活压着。
    swift-inspect 要管理员身份才读得了别的进程：GitHub 的机器上 sudo 免密；用户自己的 Mac 上不叫（不悄悄用管理员身份跑东西）。
    回抓成了几个；抓不成的写进文件里，不挡着停。"""
    if not os.environ.get('GITHUB_ACTIONS'):
        return 0
    成了 = 0
    for 号 in 号们:
        名字 = subprocess.run(['ps', '-o', 'comm=', '-p', str(号)], capture_output=True, text=True, timeout=5).stdout.strip()
        文件 = os.path.join(现场, f'{os.path.basename(名字) or "进程"}-{号}-任务.txt')
        with open(文件, 'w') as 写:
            try:
                结果 = subprocess.run(['sudo', '-n', 'swift-inspect', 'dump-concurrency', str(号)], stdout=写, stderr=subprocess.STDOUT, timeout=60)
            except subprocess.TimeoutExpired:
                print('━━ 盯着跑：swift-inspect 60 秒没抓完，停掉了', file=写)
                continue
        成了 += 结果.returncode == 0
    return 成了


def 认崩(行, 崩了):
    """崩了：头一样是原因，后面是栈最上面几层。"""
    if 找到 := 崩.search(行):
        崩了[:] = [找到[1]]
    elif 崩了 and len(崩了) <= 栈记几层 and (找到 := 栈.match(行)):
        崩了.append(找到[1])


def 记下崩的(崩了):
    if 崩了 and (记到 := os.environ.get('HIMIND_CRASH_NOTE')):
        Path(记到).write_text('\n'.join(崩了), encoding='utf-8')


def 跑(限时, 命令):
    # 假终端的两头都由这边拿着：命令往「那头」写，这边从「终端」读。一直拿着那头、看命令退没退，退了把剩下的读干净才关（待定第 118 张）：
    # 最后一个拿着那头的进程关掉它时，系统把还没读走的输出整个丢掉。系统本来会让退出的命令等这边读完，可这一等会被跳过，
    # 原来用 pty.fork，命令自己是最后一个，CI 里机器挤时碰到两回一个字没读到、退出码照样对。
    # 命令因此没有「控制终端」（pty.fork 给的那种），只是输出是个终端，照样一行一行写
    终端, 那头 = os.openpty()
    try:
        # 自成一组（start_new_session），停的时候整组一起停
        命令进程 = subprocess.Popen(命令, stdin=那头, stdout=那头, stderr=那头, env={**os.environ, 'NO_COLOR': '1'}, start_new_session=True)
    except OSError as 错:
        print(f'盯着跑：起不来 {命令[0]}：{错}', file=sys.stderr)
        return 127
    进程号 = 命令进程.pid

    def 取消(信号, _):
        停掉(进程号)
        # 直接写到底下的输出口，不经 print：取消常常正赶上下面把命令的输出往外写（还没从 flush 里返回），
        # 这时再用 print 写同一个口，Python 报「reentrant call」崩掉，退出码成了 1（待定 91，CI 里碰到过）
        os.write(sys.stdout.fileno(), f'\n━━ 盯着跑：收到取消，已停下 {" ".join(命令)}\n'.encode())
        os._exit(取消的退出码)

    signal.signal(signal.SIGINT, 取消)
    signal.signal(signal.SIGTERM, 取消)

    在跑 = {}  # 名字 → 开始的时刻；dict 记得先后
    半行 = ''
    崩了 = []

    def 收下(块):
        nonlocal 半行
        sys.stdout.buffer.write(块.replace(b'\r\n', b'\n'))
        sys.stdout.buffer.flush()
        行们 = (半行 + 块.decode('utf-8', 'replace')).replace('\r', '').split('\n')
        半行 = 行们.pop()
        for 行 in 行们:
            行 = 颜色.sub('', 行)
            认崩(行, 崩了)
            if 找到 := 结束.search(行):
                在跑.pop(找到.group(1) or 找到.group(2), None)
            elif 找到 := 开始.search(行):
                在跑[找到.group(1)] = time.monotonic()

    上次 = time.monotonic()
    while (退出码 := 命令进程.poll()) is None:
        剩下 = 限时 - (time.monotonic() - 上次)
        if 剩下 <= 0:
            名单 = '、'.join(在跑) or '（没认出是哪条测试，看上面最后几行）'
            print(f'\n━━ 盯着跑：{限时:g} 秒一行输出都没有，停下。还没跑完的：{名单}', flush=True)
            抓现场(进程号)
            停掉(进程号)
            记下崩的(崩了)
            return 卡住的退出码
        # 那头一直拿着，读不到头：隔一会儿看一眼命令退没退
        就绪, _, _ = select.select([终端], [], [], min(剩下, 0.1))
        if 就绪:
            收下(os.read(终端, 65536))
            上次 = time.monotonic()
    # 命令退了：它退出前写的都在假终端里等着，读到没有为止（它起的进程还开着假终端、还在写的，不等）
    os.set_blocking(终端, False)
    while True:
        try:
            块 = os.read(终端, 65536)
        except BlockingIOError:
            break
        if not 块:
            break
        收下(块)
    os.close(终端)
    os.close(那头)
    记下崩的(崩了)
    return 退出码 if 退出码 >= 0 else 1


def main(参数):
    if len(参数) < 3 or 参数[1] != '--':
        print('用法：python3 工具/盯着跑.py <几秒没动静就停> -- 命令 参数…', file=sys.stderr)
        return 2
    return 跑(float(参数[0]), 参数[2:])


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
