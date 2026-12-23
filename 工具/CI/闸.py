#!/usr/bin/env python3
"""「全部检查」这道闸：主线的保护认的就是它。和别的机器同一刻开工，盯着这一版上别的每一份：
要跑的都过了，它马上过；有一份没过、被取消，它马上报红，不等剩下的。

  python3 工具/CI/闸.py 全部检查          最后那个词是它自己这一份在工作流里的名字
为什么不用 GitHub 的 needs 等：那样要等最后一份跑完才去开一台新机器，光开机、排队就白等十来秒；而且 needs 只管得到同一份工作流里的。
哪几组要跑，它照 工具/按改动挑检查.txt 自己算一遍，不看 GitHub 开了哪几份：该跑却没开出来的（PR 描述里写了「全跑」；
一次改了 300 个以上的文件，GitHub 只看前 300 个）由它补开，补不开就报红，不会悄悄放过去。
过没过之外还印一张表：每一份几点开工、跑了几秒，从慢到快。想再压时间，就看排头的是谁。
要的权限：checks: read；补开要 actions: write。要兼容 Python 3.9。小测试在 工具/CI闸的测试.py。
"""

import importlib.util
import json
import os
import re
import sys
import time
import urllib.parse
import urllib.request
from datetime import datetime
from pathlib import Path

隔几秒问 = 3        # 都开工了才问得这么勤，差几秒都算在一轮的时间里
还在排队时隔几秒 = 8   # 一个仓库一小时只许问 1000 回，几个 PR 一起排队时省着点
最多等 = 40 * 60
多久还不见就算没有 = 90   # 开工这么久，还没有该跑的那一份：名字对不上、补开也没开出来，别傻等
多久不见就补开 = 12       # 几份工作流是同一刻开的，差不出几秒；闸开工这么久还不见，就是没开
工作流 = Path(__file__).resolve().parent.parent.parent / '.github' / 'workflows'


def 组名(名字):
    return 名字.split(' ')[0]


def 缺哪几份(名字们):
    """「网页 3/14」这样的，14 份里还没见到的。"""
    缺 = []
    for 头, 共 in sorted({(m[1], int(m[2])) for m in (re.match(r'(.+ )\d+/(\d+)$', 名) for 名 in 名字们) if m}):
        缺 += ['%s%d/%d' % (头, i, 共) for i in range(1, 共 + 1) if '%s%d/%d' % (头, i, 共) not in 名字们]
    return 缺


def 判(各份, 要等的组, 过了几秒):
    """各份：[{'name', 'status', 'conclusion'}]，不含闸自己。回 ('等'|'过'|'没过', 说明)。"""
    要的 = [份 for 份 in 各份 if 组名(份['name']) in 要等的组]
    坏 = [份['name'] for 份 in 要的 if 份['status'] == 'completed' and 份['conclusion'] != 'success']
    if 坏:
        return '没过', '没通过：' + '、'.join(坏)
    没见到 = [组 for 组 in 要等的组 if 组 not in {组名(份['name']) for 份 in 要的}] + 缺哪几份([份['name'] for 份 in 要的])
    if 没见到:
        if 过了几秒 > 多久还不见就算没有:
            return '没过', '该跑却没开出来：' + '、'.join(没见到)
        return '等', '还没开出来：' + '、'.join(没见到)
    剩 = [份['name'] for 份 in 要的 if 份['status'] != 'completed']
    return ('等', '还在跑：' + '、'.join(剩)) if 剩 else ('过', '全部通过')


def 几点(字):
    return datetime.strptime(字, '%Y-%m-%dT%H:%M:%SZ') if 字 else None


def 用时表(各份, 起):
    """每份等了几秒才开工、跑了几秒，跑完得最晚的排最前。"""
    行们 = []
    for 份 in 各份:
        开, 完 = 几点(份.get('started_at')), 几点(份.get('completed_at'))
        if not 开 or not 完 or 份.get('conclusion') == 'skipped':
            continue
        行们.append(((完 - 起).total_seconds(), 份['name'], (开 - 起).total_seconds(), (完 - 开).total_seconds(), 份.get('conclusion')))
    return sorted(行们, reverse=True)


def 问(路径, 发=None):
    请求 = urllib.request.Request('%s/repos/%s/%s' % (os.environ['GITHUB_API_URL'], os.environ['GITHUB_REPOSITORY'], 路径),
                                data=json.dumps(发).encode() if 发 is not None else None, headers={
        'Authorization': 'Bearer ' + os.environ['GITHUB_TOKEN'], 'Accept': 'application/vnd.github+json'})
    with urllib.request.urlopen(请求, timeout=20) as 回:
        return json.loads(回.read() or 'null')


def 只留最新(各份, 自己):
    """同一个名字只算最新的一份：重跑过的、闸补开的，这一版上都会有不止一份。"""
    新 = {份['name']: 份 for 份 in sorted(各份, key=lambda 份: 份['id'])}
    return [份 for 名, 份 in 新.items() if 名 != 自己]


def 哪份工作流(组们, 文件夹=工作流):
    """这几组写在哪几份工作流里。每一份的名字头一个词是组名（「网页 ${{ … }}」是「网页」）。"""
    出 = []
    for 份 in sorted(文件夹.glob('检查*.yml')):
        if set(re.findall(r'^    name: (\S+)', 份.read_text(encoding='utf-8'), re.M)) & set(组们):
            出.append(份.name)
    return 出


def 补开(组们):
    """该跑没开出来的，叫 GitHub 开一回（手动开的那种，不看改了哪些文件）。开在这个 PR 的分支上，记在同一版名下。"""
    for 名 in 哪份工作流(组们):
        try:
            问('actions/workflows/%s/dispatches' % urllib.parse.quote(名),
              发={'ref': os.environ['HIMIND_HEAD_REF'], 'inputs': {'pr': os.environ.get('HIMIND_PR') or ''}})
            print('      补开 %s' % 名, flush=True)
        except (OSError, ValueError, KeyError) as 错:
            print('      补开 %s 没成（%s）：外人的 PR 没这个权限，要维护的人手动开' % (名, 错), flush=True)


def 偶发(提交, 自己):
    """各份里标出来的「第一回没过、单独再跑过了」，抄到闸这里：合并的脚本只看闸这一份的提醒。"""
    出 = []
    for 份 in 问('commits/%s/check-runs?per_page=100' % 提交).get('check_runs', []):
        if 份['name'] != 自己 and (份.get('output') or {}).get('annotations_count'):
            出 += [条['message'] for 条 in 问('check-runs/%d/annotations' % 份['id']) if 条.get('title') == '偶发没过']
    return 出


def main(参数):
    自己 = 参数[0]
    规格 = importlib.util.spec_from_file_location('needed', str(Path(__file__).resolve().parent / '要不要跑.py'))
    要不要跑 = importlib.util.module_from_spec(规格)
    规格.loader.exec_module(要不要跑)
    部分, 为什么 = 要不要跑.要跑的部分(os.environ.get('GITHUB_EVENT_NAME', ''), os.environ.get('HIMIND_PR_BODY') or '')
    要等的组 = [组 for 组 in 要不要跑.组 if 要不要跑.这一组(组, 部分)]
    print('━━ 这次跑 %s（%s）' % ('、'.join(部分), 为什么), flush=True)
    提交 = os.environ.get('HIMIND_HEAD_SHA') or os.environ['GITHUB_SHA']
    起, 上回, 补过 = time.monotonic(), '', False
    while True:
        过了 = time.monotonic() - 起
        try:
            各份 = 只留最新(问('commits/%s/check-runs?per_page=100' % 提交)['check_runs'], 自己)
            结论, 说明 = 判(各份, 要等的组, 过了)
        except (OSError, ValueError, KeyError) as 错:   # 问一回没问到不算什么，下一回再问
            各份, 结论, 说明 = None, '等', '没问到（%s）' % 错
        if 说明 != 上回:
            print('%4d 秒  %s' % (过了, 说明), flush=True)
            上回 = 说明
        if 结论 != '等' or 过了 > 最多等:
            break
        没开 = [组 for 组 in 要等的组 if 组 not in {组名(份['name']) for 份 in 各份}] if 各份 is not None else []
        if 没开 and not 补过 and 过了 > 多久不见就补开:
            补过 = True
            补开(没开)
        time.sleep(还在排队时隔几秒 if any(份['status'] == 'queued' for 份 in 各份) or not 各份 else 隔几秒问)
    这回 = 问('actions/runs/%s' % os.environ['GITHUB_RUN_ID'])
    表 = 用时表([份 for 份 in 各份 or [] if 组名(份['name']) in 要等的组], 几点(这回['run_started_at']))
    print('\n推上去以后几秒跑完｜这一份｜第几秒开工｜跑了几秒')
    for 完, 名, 开, 跑, 果 in 表:
        print('%6d｜%s｜%d｜%d%s' % (完, 名, 开, 跑, '' if 果 == 'success' else '｜✗ ' + str(果)))
    try:
        for 一条 in 偶发(提交, 自己):
            print('::warning title=偶发没过::' + 一条.replace('%', '%25').replace('\n', '%0A'))
    except (OSError, ValueError, KeyError) as 错:
        print('偶发的提醒没抄过来（%s），去各份的日志里看' % 错)
    print('━━ ' + 说明)
    return 0 if 结论 == '过' else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
