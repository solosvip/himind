#!/usr/bin/env python3
"""「全部检查」这道闸：主线的保护认的就是它。和别的机器同一刻开工，盯着这一版上别的每一份：
要跑的都过了，它马上过；有一份没过、被取消，它马上报红，不等剩下的。

  python3 工具/CI/闸.py 全部检查          最后那个词是它自己这一份在工作流里的名字
为什么不用 GitHub 的 needs 等：那样要等最后一份跑完才去开一台新机器，光开机、排队就白等十来秒；而且 needs 只管得到同一份工作流里的。
哪几组要跑，它照 工具/按改动挑检查.txt 自己算一遍，不看 GitHub 开了哪几份：该跑却没开出来的（PR 描述里写了「全跑」；
一次改了 300 个以上的文件，GitHub 只看前 300 个）由它补开，补不开就报红，不会悄悄放过去。
过没过之外还印一张表：每一份几点开工、跑了几秒，从慢到快。想再压时间，就看排头的是谁。
苹果机器排队最久：那两组要用的文件没变、上回一次就过的，闸不等它们，还把排着队的那趟停掉（没变.py）。
变了、可是没碰窗口外框的（清单里没写「等苹果机器」），也不等：开出来就行，合了以后接着查，查得怎么样看 苹果机器.py。已经知道没过的照样报红。
别的组没变时自己几秒就绿着退出，闸照样等，表里写明「没变，沿用哪一趟」，不写成跑过。
要的权限：checks: read；补开、停掉要 actions: write。要兼容 Python 3.9。小测试在 工具/CI闸的测试.py。
"""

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
真没过 = ('failure', 'timed_out', 'startup_failure', 'action_required')   # 被停掉的不算
工作流 = Path(__file__).resolve().parent.parent.parent / '.github' / 'workflows'


def 组名(名字):
    return 名字.split(' ')[0]


def 缺哪几份(名字们):
    """「网页 3/14」这样的，14 份里还没见到的。"""
    缺 = []
    for 头, 共 in sorted({(m[1], int(m[2])) for m in (re.match(r'(.+ )\d+/(\d+)$', 名) for 名 in 名字们) if m}):
        缺 += ['%s%d/%d' % (头, i, 共) for i in range(1, 共 + 1) if '%s%d/%d' % (头, i, 共) not in 名字们]
    return 缺


def 没开的(组们, 各份):
    return [组 for 组 in 组们 if 组 not in {组名(份['name']) for 份 in 各份}]


def 判(各份, 要等的组, 过了几秒, 随后的组=()):
    """各份：[{'name', 'status', 'conclusion'}]，不含闸自己。随后的组：开出来就行，不等它跑完。回 ('等'|'过'|'没过', 说明)。"""
    要的 = [份 for 份 in 各份 if 组名(份['name']) in 要等的组]
    随后的 = [份 for 份 in 各份 if 组名(份['name']) in 随后的组]
    坏 = [份['name'] for 份 in 要的 if 份['status'] == 'completed' and 份['conclusion'] != 'success']
    坏 += [份['name'] for 份 in 随后的 if 份['conclusion'] in 真没过]
    if 坏:
        return '没过', '没通过：' + '、'.join(坏)
    没见到 = 没开的([*要等的组, *随后的组], 各份) + 缺哪几份([份['name'] for 份 in 要的 + 随后的])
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


def 提醒(提交, 自己):
    """各份挂出来的：{标题: [(哪一份, 说的话), …]}。只留最新的一份，重跑过的、补开过的不算两回。"""
    出 = {}
    for 份 in 只留最新(问('commits/%s/check-runs?per_page=100' % 提交).get('check_runs', []), 自己):
        if (份.get('output') or {}).get('annotations_count'):
            for 条 in 问('check-runs/%d/annotations' % 份['id']):
                出.setdefault(条.get('title'), []).append((份['name'], 条['message']))
    return 出


def 不用等的(要等的组, 没变):
    """苹果机器上的组，每一份都没变、上回一次就过的：{组: {这一份: 哪一趟}}。哪里说不清就照等。"""
    出 = {}
    来处 = {os.environ.get('GITHUB_REF', ''), 'refs/heads/main'}
    for 组 in [组 for 组 in 没变.要不要跑.苹果机器 if 组 in 要等的组]:
        try:
            if 没变.这回许看():
                return {}
            文字 = (工作流 / 哪份工作流([组])[0]).read_text(encoding='utf-8')
            各份 = {}
            for 名 in 没变.份名(文字, 组):
                条们 = 问('actions/caches?per_page=100&sort=created_at&direction=desc&key=' + urllib.parse.quote('没变-%s-' % 名))['actions_caches']
                各份[名] = 没变.记过的(名, 没变.算(名, 没变.文件们()), 条们, 来处)
        except Exception as 错:  # noqa: BLE001  问不到、算不出都一样：照等，多等几分钟不要紧
            print('      看不出「%s」上回过没过（%s），照等' % (组, 错), flush=True)
            continue
        if 各份 and all(各份.values()):
            出[组] = {名: 没变.哪一趟(钥匙) for 名, 钥匙 in 各份.items()}
    return 出


def 停掉(组们, 提交, 哪些=('queued', 'pending', 'waiting', 'requested')):
    """不用等的那几组还排着队的，停掉，把苹果机器让出来。回还没停妥的：刚推上去那几秒，GitHub 还没列出它来。
    已经开工的先不管，它自己几秒就退；到放行时还没完的一起停：有分到了机器、几分钟一步都没迈出去的（#16 第二回）。"""
    剩 = []
    for 组 in 组们:
        文件 = 哪份工作流([组])[0]
        try:
            趟们 = [趟 for 趟 in 问('actions/runs?per_page=100&head_sha=%s' % 提交)['workflow_runs']
                   if 趟['path'].split('@')[0].endswith('/' + 文件) and 趟['event'] == 'pull_request']
            for 趟 in 趟们:
                if 趟['status'] in 哪些:
                    问('actions/runs/%d/cancel' % 趟['id'], 发={})
                    print('      停掉 %s' % 文件, flush=True)
            if not 趟们:
                剩.append(组)
        except (OSError, ValueError, KeyError) as 错:
            print('      停不掉 %s（%s），由它自己跑完' % (文件, 错), flush=True)
    return 剩


def main(参数):
    自己 = 参数[0]
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    import 没变
    要不要跑 = 没变.要不要跑
    部分, 为什么 = 要不要跑.要跑的部分(os.environ.get('GITHUB_EVENT_NAME', ''), os.environ.get('HIMIND_PR_BODY') or '')
    要等的组 = [组 for 组 in 要不要跑.组 if 要不要跑.这一组(组, 部分)]
    print('━━ 这次跑 %s（%s）' % ('、'.join(部分), 为什么), flush=True)
    提交 = os.environ.get('HIMIND_HEAD_SHA') or os.environ['GITHUB_SHA']
    起, 上回, 补过 = time.monotonic(), '', False
    沿用 = 不用等的(要等的组, 没变)
    要停的 = list(沿用)
    随后的组 = [组 for 组 in 要不要跑.随后查的(部分) if 组 not in 沿用]
    要等的组 = [组 for 组 in 要等的组 if 组 not in 沿用 and 组 not in 随后的组]
    if 沿用:
        print('      没变、上回一次就过，不等：%s' % '、'.join(沿用), flush=True)
    if 随后的组:
        print('      没碰窗口外框，不等：%s' % '、'.join(随后的组), flush=True)
    while True:
        要停的 = 停掉(要停的, 提交) if 要停的 else []
        过了 = time.monotonic() - 起
        try:
            各份 = 只留最新(问('commits/%s/check-runs?per_page=100' % 提交)['check_runs'], 自己)
            结论, 说明 = 判(各份, 要等的组, 过了, 随后的组)
        except (OSError, ValueError, KeyError) as 错:   # 问一回没问到不算什么，下一回再问
            各份, 结论, 说明 = None, '等', '没问到（%s）' % 错
        if 说明 != 上回:
            print('%4d 秒  %s' % (过了, 说明), flush=True)
            上回 = 说明
        if 结论 != '等' or 过了 > 最多等:
            break
        没开 = 没开的(要等的组 + 随后的组, 各份) if 各份 is not None else []
        if 没开 and not 补过 and 过了 > 多久不见就补开:
            补过 = True
            补开(没开)
        time.sleep(还在排队时隔几秒 if any(份['status'] == 'queued' for 份 in 各份) or not 各份 else 隔几秒问)
    if 结论 == '过' and 沿用:
        停掉(list(沿用), 提交, ('queued', 'pending', 'waiting', 'requested', 'in_progress'))
    这回 = 问('actions/runs/%s' % os.environ['GITHUB_RUN_ID'])
    表 = 用时表([份 for 份 in 各份 or [] if 组名(份['name']) in 要等的组], 几点(这回['run_started_at']))
    没跑的 = {名: 趟 for 各台 in 沿用.values() for 名, 趟 in 各台.items()}
    try:
        挂的 = 提醒(提交, 自己)
        没跑的.update(挂的.get('没变', []))
        for _, 一条 in 挂的.get('偶发没过', []):   # 抄到闸这里：合并的脚本只看闸这一份的提醒
            print('::warning title=偶发没过::' + 一条.replace('%', '%25').replace('\n', '%0A'))
    except (OSError, ValueError, KeyError) as 错:
        print('各份的提醒没抄过来（%s），去各份的日志里看' % 错)
    print('\n推上去以后几秒跑完｜这一份｜第几秒开工｜跑了几秒')
    for 完, 名, 开, 跑, 果 in 表:
        if 名 not in 没跑的:
            print('%6d｜%s｜%d｜%d%s' % (完, 名, 开, 跑, '' if 果 == 'success' else '｜✗ ' + str(果)))
    for 名, 趟 in sorted(没跑的.items()):
        print('没跑｜%s｜没变，沿用 %s' % (名, 趟))
    for 组 in 随后的组:
        print('没等｜%s｜没碰窗口外框，合了以后接着查：python3 工具/CI/苹果机器.py' % 组)
    print('━━ ' + 说明)
    return 0 if 结论 == '过' else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
