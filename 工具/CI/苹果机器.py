#!/usr/bin/env python3
"""主线上苹果机器那两组（真窗口、只在Mac）查到哪了。

改到窗口外框的 PR，合之前就等它们查过；别的不等，合了以后接着查（2026-12-23 用户定）。查得怎么样看这里：
  python3 工具/CI/苹果机器.py          看一眼：每一组现在过没过
  python3 工具/CI/苹果机器.py 等       等到有结果，没过退出码 1。装新版（工具/安装应用.sh）先跑它，没查过的不装
合并（工具/合并打标签.py）之前也看一眼：主线上有没过的，先补好再合别的。

怎么认：从主线最新一笔往回找，头一笔开过这一组的，它的结果就是主线现在的结果；比它新的那几笔没开这一组，说明改的东西和它不搭界。
被停掉的说不准（多半是「没变就不再跑」停的），「等」的时候碰上了，就在主线上真跑一回。
要兼容 Python 3.9。小测试在 工具/CI苹果机器的测试.py。
"""

import json
import re
import subprocess
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import 要不要跑  # noqa: E402
import 闸  # noqa: E402

往回找几笔 = 40
隔几秒问 = 15
最多等 = 40 * 60


def 判(各份, 组):
    """这一笔上这一组怎么样：None 没开过，「过」「没过」「在查」，「说不准」是被停掉了。各份是 GitHub 给的 check_runs。"""
    这组 = [份 for 份 in 闸.只留最新(各份, '全部检查') if 闸.组名(份['name']) == 组]
    if not 这组:
        return None
    if any(份['conclusion'] in 闸.真没过 for 份 in 这组):
        return '没过'
    if any(份['status'] != 'completed' for 份 in 这组) or 闸.缺哪几份([份['name'] for 份 in 这组]):
        return '在查'
    return '过' if all(份['conclusion'] == 'success' for 份 in 这组) else '说不准'


def 查到哪(组, 笔们, 看):
    """笔们：从新到旧的 [(提交, 标题)]。看(提交, 标题) 给那一笔上开过的各份。回 (怎么样, 是哪一笔的标题)，没过的后面带上那台的网址。"""
    for 提交, 标题 in 笔们:
        各份 = 看(提交, 标题)
        怎样 = 判(各份, 组)
        if 怎样 == '没过':
            return 怎样, ' '.join([标题] + [份['html_url'] for 份 in 各份 if 闸.组名(份['name']) == 组 and 份['conclusion'] in 闸.真没过])
        if 怎样:
            return 怎样, 标题
    return '说不准', '最近 %d 笔都没开过' % len(笔们)


def git(*参数):
    return subprocess.run(('git',) + 参数, capture_output=True, text=True, check=True).stdout.strip()


def 问(路径):
    回 = subprocess.run(('gh', 'api', 'repos/{owner}/{repo}/' + 路径), capture_output=True, text=True)
    if 回.returncode:
        raise OSError(回.stderr.strip()[-200:])
    return json.loads(回.stdout)


def 开过的(提交, 标题):
    """这一笔上开过的检查：它那个 PR 合之前最后一版的，加上合了以后在主线上开的。"""
    各份 = 问('commits/%s/check-runs?per_page=100' % 提交)['check_runs']
    号 = re.search(r'\(#(\d+)\)$', 标题)
    if 号:
        最后一版 = 问('pulls/%s' % 号[1])['head']['sha']
        各份 += 问('commits/%s/check-runs?per_page=100' % 最后一版)['check_runs']
    return 各份


def 各组怎样(提交):
    """{组: (怎么样, 是哪一笔的标题)}，从这个提交往回看。"""
    笔们 = [tuple(行.split('\t', 1)) for 行 in git('log', '--first-parent', '-%d' % 往回找几笔, '--format=%H%x09%s', 提交).splitlines()]
    记着 = {}

    def 看(哪笔, 标题):
        if 哪笔 not in 记着:
            记着[哪笔] = 开过的(哪笔, 标题)
        return 记着[哪笔]
    return {组: 查到哪(组, 笔们, 看) for 组 in 要不要跑.苹果机器}


def 真跑一回(组):
    文件 = 闸.哪份工作流([组])[0]
    回 = subprocess.run(('gh', 'workflow', 'run', 文件, '--ref', 'main'), capture_output=True, text=True)
    print('  「%s」说不准，在主线上真跑一回%s' % (组, '' if 回.returncode == 0 else '：没开成，' + 回.stderr.strip()), flush=True)


def 能不能查(提交):
    """要装的这一版在不在 GitHub 的主线上、有没有没提交的改动。没毛病回空。"""
    主线 = git('ls-remote', 'origin', 'refs/heads/main').split()[0]
    if 提交 != 主线:
        return '这里停在 %s，主线最新的是 %s：先切到 main、git pull 再装' % (提交[:8], 主线[:8])
    改了 = git('-c', 'core.quotepath=off', 'status', '--porcelain', '-uno', '--', 'app', 'web', '工具')
    return '有没提交的改动，装上的就不是查过的那一版：\n%s' % 改了 if 改了 else ''


def 等(提交):
    起, 开过, 上回 = time.monotonic(), set(), ''
    while time.monotonic() - 起 < 最多等:
        try:
            各组 = 各组怎样(提交)
        except (OSError, KeyError, ValueError) as 错:   # 问一回没问到不算什么，下一回再问
            各组 = {'没问到（%s）' % 错: ('在查', '')}
        for 组, (怎样, 标题) in 各组.items():
            if 怎样 == '没过':
                return 印(各组) or 1
            if 怎样 == '说不准' and 组 not in 开过:
                开过.add(组)
                真跑一回(组)
        没完 = [组 for 组, (怎样, _) in 各组.items() if 怎样 != '过']
        if not 没完:
            return 印(各组) or 0
        if '、'.join(没完) != 上回:
            上回 = '、'.join(没完)
            print('  等苹果机器：%s' % 上回, flush=True)
        time.sleep(隔几秒问)
    print('✗ 等了 %d 分钟还没查完' % (最多等 // 60))
    return 1


def 印(各组):
    for 组, (怎样, 标题) in 各组.items():
        print('%s %s：%s｜%s' % ({'过': '✓', '没过': '✗'}.get(怎样, '…'), 组, 怎样, 标题), flush=True)


def main(参数):
    if 参数 not in ([], ['等']):
        sys.exit('用法：python3 工具/CI/苹果机器.py [等]')
    提交 = git('rev-parse', 'HEAD')
    if not 参数:
        return 印(各组怎样(提交)) or 0
    毛病 = 能不能查(提交)
    if 毛病:
        print('✗ ' + 毛病)
        return 1
    return 等(提交)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
