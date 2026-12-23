"""只退出目标应用内部的 Shell、Agent 和备份程序 restic（正在备份的叫它停下、放掉锁），绝不 killall，不碰其他 worktree 的检查进程。"""
from __future__ import annotations

import ctypes
import json
import os
import signal
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path


def 进程路径(编号: int) -> str:
    if sys.platform != 'darwin':   # 只有 GitHub 的 Linux 机器跑小测试时走这里：系统自己记着每个进程开的是哪个文件
        try:
            return os.readlink(f'/proc/{编号}/exe')
        except OSError:
            return ''
    库 = ctypes.CDLL('/usr/lib/libproc.dylib')
    库.proc_pidpath.argtypes = [ctypes.c_int, ctypes.c_void_p, ctypes.c_uint32]
    库.proc_pidpath.restype = ctypes.c_int
    缓冲 = ctypes.create_string_buffer(4096)
    if 库.proc_pidpath(编号, 缓冲, len(缓冲)) <= 0:
        return ''
    return os.fsdecode(缓冲.value)


def 进程们(应用: Path, 程序们=('Shell', 'Agent', 'restic')) -> list[int]:
    路径们 = {str(应用.resolve() / 'Contents/MacOS' / 名字) for 名字 in 程序们}
    编号们 = subprocess.check_output(['/bin/ps', '-axo', 'pid='], text=True).split()
    return [int(编号) for 编号 in 编号们 if 进程路径(int(编号)) in 路径们]


def 退出(应用: Path, 程序们=('Shell', 'Agent', 'restic')):
    for 编号 in 进程们(应用, 程序们):
        try:
            os.kill(编号, signal.SIGTERM)
        except ProcessLookupError:
            pass
    截止 = time.monotonic() + 10
    while 进程们(应用, 程序们):
        if time.monotonic() >= 截止:
            raise RuntimeError('旧的 himind 还没有退出，未替换应用；请关闭后重试')
        time.sleep(.1)


def 状态(端口: int):
    try:
        with urllib.request.urlopen(f'http://127.0.0.1:{端口}/v1/agent/status', timeout=1) as 回话:
            return json.load(回话)
    except (urllib.error.URLError, TimeoutError, ValueError):
        return None


def 等新版(端口: int, 版本: str):
    截止 = time.monotonic() + 10
    while time.monotonic() < 截止:
        回话 = 状态(端口)
        if 回话 and 回话.get('build') == 版本:
            return
        time.sleep(.1)
    raise RuntimeError('新后台未能启动或版本不匹配；安装没有报告成功')


def 停服务(应用: Path):
    # 先关窗口，避免它看见后台断开后又重新登记；CLI 自己不开窗口。
    退出(应用, ('Shell',))
    if (应用 / 'Contents/Library/LaunchAgents/com.suxingxing.himind.agent.plist').is_file():
        subprocess.run([str(应用 / 'Contents/MacOS/Shell'), '--agent-service', 'stop'], check=True, timeout=20)
    # 更早的应用没有随包登录项，也不认 --agent-service；按精确路径退出即可。
    退出(应用)


def 停用(应用: Path, 检查端口: int | None):
    # 正式版先解除 KeepAlive，再等进程退出；升级失败回退时也走这里。
    if 检查端口 is None:
        停服务(应用)
    else:
        退出(应用)


def 启动(应用: Path, 资料库: Path, 检查端口: int | None):
    if 检查端口 is not None:
        日志 = 资料库.parent / '检查后台.log'
        with 日志.open('ab') as 输出:
            subprocess.Popen([str(应用 / 'Contents/MacOS/Agent'), '--library', str(资料库), '--port', str(检查端口), '--offline'],
                             stdout=输出, stderr=输出, start_new_session=True)
        等新版(检查端口, _版本(应用))
        return True
    if not (应用 / 'Contents/Library/LaunchAgents/com.suxingxing.himind.agent.plist').is_file():
        raise RuntimeError('旧应用已保留在原位；它没有自动后台管理入口，请重新打开旧应用恢复后台')
    结果 = subprocess.run([str(应用 / 'Contents/MacOS/Shell'), '--agent-service', 'start'], timeout=20)
    if 结果.returncode not in (0, 3):
        结果.check_returncode()
    打开窗口(应用)
    if 结果.returncode == 3:
        return False  # 已安装，等用户在系统设置里允许；不能声称后台已起来。
    等新版(17861, _版本(应用))
    return True


def 打开窗口(应用: Path):
    # -n：后台开着 NSApplication（不露面，接住「打开 himind」，docs/adr/0013），系统把它也当成 himind；不加 -n，系统以为 himind 已经开着，窗口就不开了（2026-11-19 装 v0.4.102 时撞上）
    subprocess.run(['/usr/bin/open', '-n', '-g', str(应用)], check=True)


def _版本(应用):
    from 应用签名 import 清单
    return 清单(应用)['HimindBuild']
