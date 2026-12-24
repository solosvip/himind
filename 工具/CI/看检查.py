#!/usr/bin/env python3
"""看 GitHub 上一回检查跑到哪了：每台排了几秒队、跑了几秒，没过的是哪几条。

  python3 工具/CI/看检查.py <分支或提交号>            看一眼
  python3 工具/CI/看检查.py <分支或提交号> 等         跑完再印，等的时候不刷屏
  python3 工具/CI/看检查.py <分支或提交号> 每步       连每台的每一步几秒一起印（想再压时间时看）
没过的那几条已经挂在检查页上，这里一起印出来，多半用不着翻日志。真要整份日志：
  gh api --allow-escape-sequences repos/{owner}/{repo}/actions/jobs/<编号>/logs > 日志.txt
问 GitHub 有两条路，各有一份一小时 5000 点的额度，几个项目、所有窗口合用。先走 GraphQL，一眼 3 点上下；用光了换 REST。
问法别随手加：GraphQL 照「最多会取多少样」算钱，一层套一层地写，一眼就要 40 点（2026-12-23 这样把一小时的额度看光了）。
要兼容 Python 3.9。小测试在 工具/CI看检查的测试.py。
"""

import json
import re
import subprocess
import sys
import time
from datetime import datetime

隔几秒问 = 15
有哪几回 = '''query($owner:String!,$name:String!,$e:String!){repository(owner:$owner,name:$name){object(expression:$e){... on Commit{
  checkSuites(first:20){nodes{id createdAt status conclusion workflowRun{databaseId workflow{name}}}}}}}}'''
每份怎样 = '''query($ids:[ID!]!){nodes(ids:$ids){... on CheckSuite{id
  checkRuns(first:100,filterBy:{checkType:LATEST}){nodes{databaseId name status conclusion startedAt completedAt
    steps(first:30){nodes{name conclusion startedAt completedAt}}
    annotations(first:20){nodes{annotationLevel title message}}}}}}}'''

苹果机器 = ('真窗口', '只在Mac')   # 和 工具/CI/要不要跑.py 里的一样，小测试对着


class 问不到(Exception):
    pass


def 时刻(文字):
    return datetime.strptime(文字, '%Y-%m-%dT%H:%M:%SZ') if 文字 else None


def 几秒(从, 到):
    从, 到 = 时刻(从), 时刻(到)
    return (到 - 从).total_seconds() if 从 and 到 else None


def 要紧的(话):
    """一条提醒里挑出要看的：带 ✗、报错的那几行；一行都没有就给最后几行。"""
    行们 = [行.rstrip() for 行 in 话.split('\n') if 行.strip()]
    红 = list(dict.fromkeys(行 for 行 in 行们 if '✗' in 行 or '✘' in 行 or 'Error' in 行 or 'FAIL' in 行))
    return [行[:300] for 行 in (红[:14] or 行们[-6:])]


def 并成一回(套们):
    """检查分在几份工作流里（检查*.yml），看的时候并成一回；同一份跑过不止一次的（重跑过、闸补开的）只留最新一次。别的工作流照旧各是一回。"""
    检查的 = [套 for 套 in 套们 if re.match(r'检查(-|$)', 套['workflowRun']['workflow']['name'])]
    别的 = [套 for 套 in 套们 if 套 not in 检查的]
    if not 检查的:
        return 别的
    头 = ([套 for 套 in 检查的 if 套['workflowRun']['workflow']['name'] == '检查'] or 检查的)[-1]
    份们 = {份['name']: 份 for 份 in sorted((份 for 套 in 检查的 for 份 in 套['checkRuns']['nodes']), key=lambda 份: 份['databaseId'])}
    # 苹果机器那两组要用的文件没变时，闸不等它们，还把没完的停掉（见 没变.py）：停掉的不印，也不算没过。闸红了的照印
    if '全部检查' in 份们 and 份们['全部检查']['conclusion'] in ('SUCCESS', None):
        份们 = {名: 份 for 名, 份 in 份们.items() if not (名.split(' ')[0] in 苹果机器 and 份['conclusion'] == 'CANCELLED')}
    结论 = [份['conclusion'] for 份 in 份们.values()]
    return [{
        'createdAt': min(套['createdAt'] for 套 in 检查的), 'workflowRun': 头['workflowRun'],
        'status': 'COMPLETED' if all(份['status'] == 'COMPLETED' for 份 in 份们.values()) else 'IN_PROGRESS',
        'conclusion': None if None in 结论 else 'SUCCESS' if set(结论) <= {'SUCCESS', 'SKIPPED', 'NEUTRAL'} else 'FAILURE',
        'checkRuns': {'nodes': list(份们.values())}}] + 别的


def 印一回(套, 每步=False):
    """一回检查的几行字。"""
    份们 = 套['checkRuns']['nodes']
    坏的 = ('FAILURE', 'CANCELLED', 'TIMED_OUT', 'STARTUP_FAILURE', 'ACTION_REQUIRED')
    坏 = [份 for 份 in 份们 if 份['conclusion'] in 坏的]
    没完 = [份 for 份 in 份们 if 份['status'] != 'COMPLETED']
    完 = [几秒(套['createdAt'], 份['completedAt']) for 份 in 份们 if 份['completedAt']]
    出 = ['━━ %s（%s）%s：%d 份，没跑完 %d，没过 %d，最晚的在第 %d 秒跑完' % (
        套['workflowRun']['workflow']['name'], 套['workflowRun']['databaseId'], 套['conclusion'] or 套['status'],
        len(份们), len(没完), len(坏), max(完 or [0]))]
    for 份 in sorted(份们, key=lambda x: -(几秒(套['createdAt'], x['completedAt']) or 1e9)):
        记号 = '✗' if 份 in 坏 else '…' if 份 in 没完 else '✓'
        排, 跑 = 几秒(套['createdAt'], 份['startedAt']), 几秒(份['startedAt'], 份['completedAt'])
        出.append('   %s %s｜排队 %s｜跑 %s｜%s｜%s' % (
            记号, 份['name'], '…' if 排 is None else '%d' % 排, '…' if 跑 is None else '%d' % 跑, 份['conclusion'] or 份['status'], 份['databaseId']))
        if 每步:
            步 = [(几秒(步['startedAt'], 步['completedAt']) or 0, 步['name']) for 步 in 份['steps']['nodes']]
            出.append('       ' + '、'.join('%s %d' % (名[:24], 秒) for 秒, 名 in 步 if 秒 >= 1))
        for 提醒 in 份['annotations']['nodes']:
            if 提醒['annotationLevel'] == 'NOTICE' and not 每步 or (提醒['message'] or '').startswith('Process completed with exit code'):
                continue
            出.append('       〔%s〕' % (提醒['title'] or '说明'))
            出 += ['         ' + 行 for 行 in 要紧的(提醒['message'] or '')]
    return 出


def gh(*参数):
    回 = subprocess.run(['gh', 'api', *参数], capture_output=True, text=True)
    if 回.returncode:
        raise 问不到(回.stderr.strip()[:300])
    return json.loads(回.stdout)


def 仓库():
    """从本机的 git 认，不去问 GitHub。"""
    地址 = subprocess.run(['git', 'config', '--get', 'remote.origin.url'], capture_output=True, text=True).stdout.strip()
    认 = re.search(r'github\.com[:/]([^/]+)/(.+?)(?:\.git)?$', 地址)
    if not 认:
        sys.exit('认不出这个文件夹是 GitHub 上的哪个仓库')
    return 认[1], 认[2]


def 停在哪(分支):
    """这条分支在 GitHub 上停在哪个提交；真没有这条分支回空。没连上（网络闪断）是没问到，别当成没有（2026-12-24 等着的那一回因此早早收了工）。"""
    回 = subprocess.run(['git', 'ls-remote', 'origin', 'refs/heads/' + 分支], capture_output=True, text=True)
    if 回.returncode:
        raise 问不到(回.stderr.strip()[:300])
    return (回.stdout.split() or [''])[0]


def 走GraphQL(哪个, 要细的):
    主人, 名 = 仓库()
    提交 = gh('graphql', '-f', 'query=' + 有哪几回, '-F', 'owner=' + 主人, '-F', 'name=' + 名, '-F', 'e=' + 哪个)['data']['repository']['object']
    if not 提交:   # 刚推上去的那几秒它还不知道，换另一条路问准
        raise 问不到('GraphQL 说没有 ' + 哪个)
    套们 = [套 for 套 in 提交['checkSuites']['nodes'] if 套['workflowRun']]
    if 套们 and 要细的(套们):
        细 = gh('graphql', '-f', 'query=' + 每份怎样, *[x for 套 in 套们 for x in ('-F', 'ids[]=' + 套['id'])])['data']['nodes']
        各份 = {一['id']: 一['checkRuns'] for 一 in 细}
        for 套 in 套们:
            套['checkRuns'] = 各份[套['id']]
    return 套们


def 走REST(哪个, 要细的):
    主人, 名 = 仓库()
    前 = 'repos/%s/%s/' % (主人, 名)
    号 = 哪个
    if not re.fullmatch(r'[0-9a-f]{40}', 哪个):
        号 = 停在哪(哪个)
        if not 号:
            sys.exit('GitHub 上没有 ' + 哪个)
    大写 = lambda 字: 字.upper() if 字 else None  # noqa: E731  两条路的写法统一成 GraphQL 那样
    套们 = [{'id': 回['id'], 'createdAt': 回['run_started_at'], 'status': 大写(回['status']), 'conclusion': 大写(回['conclusion']),
            'workflowRun': {'databaseId': 回['id'], 'workflow': {'name': 回['name']}}}
           for 回 in gh(前 + 'actions/runs?per_page=20&head_sha=' + 号)['workflow_runs']]
    if 套们 and 要细的(套们):
        for 套 in 套们:
            各份 = gh(前 + 'actions/runs/%d/jobs?per_page=100' % 套['id'])['jobs']
            套['checkRuns'] = {'nodes': [{
                'databaseId': 份['id'], 'name': 份['name'], 'status': 大写(份['status']), 'conclusion': 大写(份['conclusion']),
                'startedAt': 份['started_at'], 'completedAt': 份['completed_at'],
                'steps': {'nodes': [{'name': 步['name'], 'conclusion': 大写(步['conclusion']), 'startedAt': 步['started_at'],
                                     'completedAt': 步['completed_at']} for 步 in 份.get('steps') or []]},
                # 提醒一份要问一次：没过的才问，外加闸（「偶发没过」都抄在它那儿）
                'annotations': {'nodes': [{'annotationLevel': 大写(条['annotation_level']), 'title': 条['title'], 'message': 条['message']}
                                          for 条 in gh(前 + 'check-runs/%d/annotations' % 份['id'])]
                                if 份['conclusion'] == 'failure' or 份['name'] == '全部检查' and 份['conclusion'] else []},
            } for 份 in 各份]}
    return 套们


def 问(哪个, 要细的):
    try:
        return 走GraphQL(哪个, 要细的)
    except 问不到:
        return 走REST(哪个, 要细的)


def main(参数):
    if not 参数 or any(词 not in ('等', '每步') for 词 in 参数[1:]):
        sys.exit('用法：python3 工具/CI/看检查.py <分支或提交号> [等] [每步]')
    等着 = '等' in 参数

    def 都完了(套们):
        return all(套['status'] == 'COMPLETED' for 套 in 套们)
    while True:
        try:
            # 等的时候只问「完了没有」，完了才问每一份
            套们 = 问(参数[0], 都完了 if 等着 else lambda _: True)
        except 问不到 as 错:
            if not 等着:
                sys.exit('没问到：%s' % 错)
            套们 = []
        if not 等着 or (套们 and 都完了(套们)):
            break
        time.sleep(隔几秒问)
    if not 套们:
        sys.exit('这一版还没有检查在跑')
    套们 = 并成一回(套们)
    for 套 in 套们:
        print('\n'.join(印一回(套, '每步' in 参数)))
    sys.exit(0 if all(套['conclusion'] == 'SUCCESS' for 套 in 套们) else 1)


if __name__ == '__main__':
    main(sys.argv[1:])
