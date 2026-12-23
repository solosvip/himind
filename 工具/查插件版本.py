#!/usr/bin/env python3
"""查插件版本：浏览器插件/ 里（不算它的 检查/）有文件改了，manifest.json 的 version 就要比原来大（插件跟着himind走第 02 张）。

为什么要它：himind 每次启动把应用里带的插件放进自己的固定文件夹，插件报到时看到 himind 带的版本比自己新，才自己重新加载（第 03 张）；
插件的文件改了、版本号没变大，Chrome 里的插件就一直跑旧的，设置页也看不出来。
  - 提交时：和上一版比（改了哪些看 git diff --cached；原来的版本读 HEAD 上的，现在的读要提交的）；
  - --all（CI）：和 origin/main 的分叉点比，算不出分叉点就和 origin/main 比，origin/main 也没有就不查；
    还没 git add 的新文件（本机自测时才有）也算改了。
版本按段比数字（0.4.10 比 0.4.9 新），和 Chrome 一样。main 上原来没有插件（manifest.json）的不查。

由 工具/提交前检查.py 调用；它的小测试是 工具/查插件版本的测试.py。要兼容 Python 3.9（CI 虚拟机里是 3.9）。
"""

import json
import subprocess

插件 = '浏览器插件/'
不算 = '浏览器插件/检查/'
清单 = '浏览器插件/manifest.json'
每次最多列 = 3


def 查(仓库根, 全量):
    """[问题说明]；没有问题是空的。"""
    if 全量:
        基 = _git(仓库根, 'merge-base', 'HEAD', 'origin/main') or _git(仓库根, 'rev-parse', '-q', '--verify', 'origin/main')
        if not 基:
            return []
        基 = 基.strip()
        改了 = _列(_git(仓库根, 'diff', '--name-only', '-z', '-M', 基, '--', 插件))
        改了 += _列(_git(仓库根, 'ls-files', '-z', '--others', '--exclude-standard', '--', 插件))
        原来 = _git(仓库根, 'cat-file', 'blob', '%s:%s' % (基, 清单))
        现在 = _读(仓库根 / 清单)
    else:
        改了 = _列(_git(仓库根, 'diff', '--cached', '--name-only', '-z', '-M', '--', 插件))
        原来 = _git(仓库根, 'cat-file', 'blob', 'HEAD:' + 清单)
        现在 = _git(仓库根, 'cat-file', 'blob', ':' + 清单)
    return 核对(改了, 原来, 现在)


def _git(仓库根, *args):
    r = subprocess.run(('git', '-c', 'core.quotepath=false') + args, cwd=str(仓库根), stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    return r.stdout.decode('utf-8', 'replace') if r.returncode == 0 else None


def _列(text):
    return [p for p in (text or '').split('\0') if p]


def _读(p):
    try:
        with open(str(p), encoding='utf-8') as f:
            return f.read()
    except OSError:
        return None


def 版本(text):
    """manifest 里的 version 拆成几段数字；读不出、写法不对的是 None。"""
    try:
        value = json.loads(text).get('version')
    except (ValueError, AttributeError):
        return None
    if not isinstance(value, str) or not value:
        return None
    段 = value.split('.')
    if len(段) > 4 or not all(x.isdigit() for x in 段):
        return None
    return [int(x) for x in 段]


def _比(a, b):
    长 = max(len(a), len(b))
    a, b = a + [0] * (长 - len(a)), b + [0] * (长 - len(b))
    return (a > b) - (a < b)


def 核对(改了, 原来, 现在):
    """不读 git，小测试在 工具/查插件版本的测试.py。改了：改动的路径；原来、现在：manifest.json 的两版全文（没有是 None）。"""
    算的 = [p for p in 改了 if p.startswith(插件) and not p.startswith(不算)]
    if not 算的 or 原来 is None:
        return []
    if 现在 is None:
        return ['%s 不见了：插件改了，清单要留着、version 要变大。' % 清单]
    旧, 新 = 版本(原来), 版本(现在)
    if 新 is None:
        return ['%s 里读不出 version（要写成 1 到 4 段数字，比如 "0.4.5"）。' % 清单]
    if 旧 is None or _比(新, 旧) > 0:
        return []
    写 = '.'.join(str(x) for x in 新)
    列 = '、'.join(算的[:每次最多列]) + ('等 %d 个文件' % len(算的) if len(算的) > 每次最多列 else '')
    return ['浏览器插件改了（%s），%s 的 version 还是 %s，没比原来的 %s 大。' % (列, 清单, 写, '.'.join(str(x) for x in 旧)),
            '怎么改：把 version 往上加一档（比如 0.4.5 → 0.4.6）。不加的话，himind 装了新版，Chrome 里的插件也不会自己更新。']
