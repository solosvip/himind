#!/usr/bin/env python3
"""合并一个 PR 并打它的版本标签：检查都过了才合，确认真的合进 main 了才打标签。

用法（在仓库根目录运行）：python3 工具/合并打标签.py <PR 号> [补主线]

为什么要它：AI 两次把「合并」和「打标签」接在一条命令里，合并其实没成（CI 没过），标签照样打在了上一版的提交上、推上了 GitHub
（撞到过两回）。所以把顺序和每一步的核对写死在这里：
  合之前：PR 还开着；标题末尾写着版本号（「（v0.4.69）」）；这个标签本地和 GitHub 上都还没有；PR 里的 版本管理.md 有这一版的条目；
          「全部检查」最新那一次跑完且通过（之前取消、失败的旧记录不算数）；GitHub 说可以合（CLEAN）。
          苹果机器那两组闸不等的（没变的，或者没碰窗口外框的），只剩它们没跑完、被停掉，也算可以合；它们真没过照样不合。
          主线上苹果机器那两组没有没过的（上一个 PR 没等它就合了，后来查出毛病）：有就先补好，来补它的那个 PR 后面加「补主线」。
  合的时候写明提交标题就是 PR 标题：不写的话，只有一笔提交的 PR，GitHub 拿那笔提交的标题去用，版本号就丢了（2026-12-23 合 #18）。
  合之后：PR 变成「已合并」；GitHub 上 main 最新的提交就是这次合并出来的那个；main 上的 版本管理.md 有这一版的条目。
  合完自己收本地那条分支（GitHub 上的由仓库设置合并后自动删）：没有 PR 以外的提交、没被哪个文件夹占着才删。不用 gh 的 --delete-branch：
          它连占着这条分支的 worktree 文件夹一起删，没提交的东西跟着没了（2026-11-30 合 #236）。
  都对了才打带说明的标签（说明写「版本号 + 版本条目标题」，见 AGENTS.md H 段「回退」）并推上去。任何一条不对就停下，说清哪条不对，不打标签。
  合进去了、标签没打成（断网、半路停了）：原样再跑一次，不再合，只核对合出来的那个提交，把标签补上。
  最后印出这次 CI 里的偶发（第一回没过、单独再跑一回过了，工具/跑检查.py 挂在检查页上的提醒），提醒记一张待定。
要兼容 Python 3.9（Mac 自带的那个）。小测试在 工具/合并打标签的测试.py。
"""

import json
import re
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / 'CI'))
import 苹果机器 as 主线上的  # noqa: E402

检查名 = '全部检查'
苹果机器 = ('真窗口', '只在Mac')   # 和 工具/CI/要不要跑.py 里的一样，小测试对着


def 版本号(标题):
    """PR 标题末尾「（v0.4.69）」里的版本号，没写就是 None。"""
    m = re.search(r'（(v\d+\.\d+\.\d+)）\s*$', 标题)
    return m.group(1) if m else None


def 条目标题(版本管理, 版本):
    """版本管理.md 里「## v0.4.69｜日期｜标题」这一行的标题，没有这一条就是 None。"""
    m = re.search(r'^## %s｜[^｜\n]*｜(.+)$' % re.escape(版本), 版本管理, re.M)
    return m.group(1).strip() if m else None


def 最新检查(rollup, 名字=检查名):
    """同名检查可能有好几次（取消了重跑、推了新提交），只看最后开始的那一次。"""
    同名 = [c for c in rollup if c.get('name') == 名字]
    return max(同名, key=lambda c: c.get('startedAt') or '') if 同名 else None


def 只差苹果机器(rollup):
    """没绿的只有闸不等的那两组，而且只是没跑完、被停掉（工具/CI/闸.py），不是没过。"""
    没绿的 = [最新检查(rollup, 名) for 名 in {c.get('name') for c in rollup}]
    没绿的 = [c for c in 没绿的 if c.get('conclusion') not in ('SUCCESS', 'SKIPPED', 'NEUTRAL')]
    return all(str(c.get('name')).split(' ')[0] in 苹果机器 and (c.get('status') != 'COMPLETED' or c.get('conclusion') == 'CANCELLED')
               for c in 没绿的)


def 还在查的(rollup):
    """合的时候苹果机器上还没跑完的那几份。"""
    return sorted({c['name'] for c in rollup if str(c.get('name')).split(' ')[0] in 苹果机器 and c.get('status') != 'COMPLETED'})


def 合前问题(pr, 已有标签, 版本管理):
    """合之前要核对的，返回不对的那几条（空表示可以合）。pr 是 gh pr view --json 的结果，版本管理是 PR 那一版的 版本管理.md。"""
    问题 = []
    if pr.get('state') != 'OPEN':
        问题.append('PR 不是开着的（现在是 %s）' % pr.get('state'))
    版本 = 版本号(pr.get('title', ''))
    if 版本 is None:
        问题.append('PR 标题末尾没写版本号，应该像「…（v0.4.69）」')
    else:
        if 版本 in 已有标签:
            问题.append('标签 %s 已经有了（本地或 GitHub 上），先查清是哪个提交' % 版本)
        if 条目标题(版本管理, 版本) is None:
            问题.append('PR 里的 版本管理.md 没有「## %s｜日期｜标题」这一条' % 版本)
    检查 = 最新检查(pr.get('statusCheckRollup') or [])
    if 检查 is None:
        问题.append('PR 上还没有「%s」' % 检查名)
    elif 检查.get('status') != 'COMPLETED':
        问题.append('「%s」还没跑完（%s），等它跑完：gh pr checks %s --watch' % (检查名, 检查.get('status'), pr.get('number')))
    elif 检查.get('conclusion') != 'SUCCESS':
        问题.append('「%s」最新那次没通过（%s）：%s' % (检查名, 检查.get('conclusion'), 检查.get('detailsUrl', '')))
    elif pr.get('mergeStateStatus') != 'CLEAN' and not (pr.get('mergeStateStatus') == 'UNSTABLE' and 只差苹果机器(pr['statusCheckRollup'])):
        问题.append('GitHub 说现在还不能合（%s）；UNKNOWN 多半是刚推完，过几秒再跑一次' % pr.get('mergeStateStatus'))
    return 问题


def 主线问题(各组, 来补的):
    """主线上苹果机器那两组有没有没过的。各组：{组: (怎么样, 是哪一笔的标题)}。"""
    return [] if 来补的 else ['主线上「%s」没过：%s。先开 PR 补好（偶发的在它的检查页上点重跑），这个 PR 就是来补它的，后面加「补主线」' % (组, 标题)
                          for 组, (怎样, 标题) in 各组.items() if 怎样 == '没过']


def 合后问题(pr, main最新, 版本管理):
    """合之后要核对的：pr 是重新查的 PR，main最新 是 GitHub 上 main 最新的提交号，版本管理是那个提交里的 版本管理.md。"""
    问题 = []
    if pr.get('state') != 'MERGED':
        return ['PR 没有合进去（现在是 %s）' % pr.get('state')]
    合出来的 = (pr.get('mergeCommit') or {}).get('oid')
    if 合出来的 != main最新:
        问题.append('GitHub 上 main 最新的提交（%s）不是这次合并出来的（%s）' % (main最新, 合出来的))
    if 条目标题(版本管理, 版本号(pr.get('title', '')) or '') is None:
        问题.append('main 上的 版本管理.md 没有这一版的条目')
    return 问题


def 补标签问题(pr, 已有标签, 在主线上):
    """上回合进去了、标签没打成，补之前先核对这两条；版本条目照旧由 合后问题 核。"""
    问题 = []
    if 版本号(pr.get('title', '')) in 已有标签:
        问题.append('已经合了，标签也在，没有要补的')
    if not 在主线上:
        问题.append('合出来的提交不在 GitHub 的 main 上')
    return 问题


def 占着分支的(worktree清单):
    """git worktree list --porcelain 的输出：{分支: 文件夹}。"""
    占着 = {}
    文件夹 = ''
    for 行 in worktree清单.splitlines():
        if 行.startswith('worktree '):
            文件夹 = 行[len('worktree '):]
        elif 行.startswith('branch refs/heads/'):
            占着[行[len('branch refs/heads/'):]] = 文件夹
    return 占着


def 留着分支(本地提交, pr, 占着):
    """合完以后本地那条分支为什么留着；能删、本来就没有是 None。本地提交是它现在停在哪（没有这条分支是空）。"""
    分支 = pr.get('headRefName') or ''
    if not 本地提交 or 分支 in ('', 'main'):
        return None
    if 本地提交 != pr.get('headRefOid'):
        return '本地还有没推上去的提交'
    if 分支 in 占着:
        return '%s 正用着它' % 占着[分支]
    return None


def 偶发(提醒们):
    """跑检查时第一回没过、单独再跑一回过了的（工具/跑检查.py 在检查页挂的「偶发没过」提醒）；别的提醒不算。"""
    return [a.get('message', '') for a in 提醒们 if a.get('title') == '偶发没过']


def 检查编号(检查):
    """检查的链接末尾 /job/<编号> 就是 GitHub 上这次检查的编号（查它挂的提醒要用）。"""
    找到 = re.search(r'/job/(\d+)$', (检查 or {}).get('detailsUrl') or '')
    return 找到.group(1) if 找到 else None


def 跑(*命令, 查=True):
    结果 = subprocess.run(命令, capture_output=True, text=True)
    if 查 and 结果.returncode != 0:
        sys.exit('没跑成：%s\n%s' % (' '.join(命令), 结果.stderr.strip()))
    return 结果


def 查PR(号):
    字段 = 'number,state,title,mergeStateStatus,statusCheckRollup,mergeCommit,headRefName,headRefOid'
    return json.loads(跑('gh', 'pr', 'view', 号, '--json', 字段).stdout)


def 已有标签():
    本地 = 跑('git', 'tag', '-l').stdout.split()
    远端 = [行.split('refs/tags/')[-1].removesuffix('^{}') for 行 in 跑('git', 'ls-remote', '--tags', 'origin').stdout.splitlines()]
    return set(本地) | set(远端)


def 取主线():
    """把 GitHub 上的 main 取到本机，回它最新的提交号。

    不更新 origin/main 这个记号（--refmap=）：它是所有工作文件夹共用的，几个窗口同一刻取会撞锁，这里就停在半路，
    合进去了却没打标签（2026-12-23 合 #10）。"""
    最新 = 跑('git', 'ls-remote', 'origin', 'refs/heads/main').stdout.split()[0]
    跑('git', 'fetch', '-q', '--refmap=', 'origin', 最新)
    return 最新


def 打标签(pr, 提交):
    版本 = 版本号(pr['title'])
    说明 = '%s %s' % (版本, 条目标题(跑('git', 'show', 提交 + ':版本管理.md').stdout, 版本))
    跑('git', 'tag', '-a', 版本, 提交, '-m', 说明)
    跑('git', 'push', '-q', 'origin', 'refs/tags/' + 版本)
    print('✓ 已打标签并推上去：%s → %s' % (说明, 提交[:7]))


def 补标签(pr):
    主线, 提交 = 取主线(), pr['mergeCommit']['oid']
    问题 = 补标签问题(pr, 已有标签(), 跑('git', 'merge-base', '--is-ancestor', 提交, 主线, 查=False).returncode == 0)
    if not 问题:
        问题 = 合后问题(pr, 提交, 跑('git', 'show', 提交 + ':版本管理.md').stdout)
    if 问题:
        停('没补标签', 问题)
    print('✓ 上回已经合进 main：%s，标签还没打，补上' % 提交[:7])
    打标签(pr, 提交)


def 停(标题, 问题):
    print('✗ %s：' % 标题)
    for 一条 in 问题:
        print('  - ' + 一条)
    sys.exit(1)


def main(参数):
    if not 参数 or not 参数[0].isdigit() or 参数[1:] not in ([], ['补主线']):
        sys.exit('用法：python3 工具/合并打标签.py <PR 号> [补主线]')
    号 = 参数[0]
    pr = 查PR(号)
    if pr.get('state') == 'MERGED':
        return 补标签(pr)
    跑('git', 'fetch', '-q', 'origin', 'pull/%s/head' % 号)
    问题 = 合前问题(pr, 已有标签(), 跑('git', 'show', 'FETCH_HEAD:版本管理.md').stdout)
    if not 问题:
        try:
            问题 = 主线问题(主线上的.各组怎样(取主线()), 参数[1:] == ['补主线'])
        except (OSError, KeyError, ValueError) as 错:
            问题 = ['没问到主线上苹果机器过没过（%s），过一会儿再跑' % 错]
    if 问题:
        停('没合，也没打标签', 问题)
    版本 = 版本号(pr['title'])
    print('✓ 合前核对都对：%s，「%s」通过' % (版本, 检查名))

    # 合并命令没成功也不马上停：以下面重新查到的为准
    合并 = 跑('gh', 'pr', 'merge', 号, '--squash', '--subject', '%s (#%s)' % (pr['title'], 号), 查=False)
    after = 查PR(号)
    main最新 = 取主线()
    问题 = 合后问题(after, main最新, 跑('git', 'show', main最新 + ':版本管理.md').stdout)
    if 问题:
        if 合并.returncode != 0:
            问题.append('合并命令报的错：' + (合并.stderr.strip() or 合并.stdout.strip()))
        停('没打标签', 问题)
    print('✓ 已合进 main：%s %s' % (main最新[:7], 跑('git', 'log', '-1', '--format=%s', main最新).stdout.strip()))
    if 合并.returncode != 0:
        print('  （合并命令报了错，但已经合进去了：%s）' % 合并.stderr.strip())

    打标签(after, main最新)
    没查完 = 还在查的(pr.get('statusCheckRollup') or [])
    if 没查完:
        print('  苹果机器还在查 %s，没过要马上开 PR 补：git pull 以后跑 python3 工具/CI/苹果机器.py 等' % '、'.join(没查完))

    # 这次 CI 里第一回没过、再跑一回过了的：照规矩记一张待定（AGENTS.md H 段「检查」那一条）
    编号 = 检查编号(最新检查(pr.get('statusCheckRollup') or []))
    if 编号:
        提醒 = 跑('gh', 'api', 'repos/{owner}/{repo}/check-runs/%s/annotations' % 编号, 查=False)
        for 一条 in (偶发(json.loads(提醒.stdout)) if 提醒.returncode == 0 else ['没查成这次检查有没有偶发：' + 提醒.stderr.strip()]):
            print('⚠ 这次 CI 有偶发，在 .scratch/待定/issues/ 记一张：' + 一条)

    分支 = after['headRefName']
    本地提交 = 跑('git', 'rev-parse', '-q', '--verify', 'refs/heads/' + 分支, 查=False).stdout.strip()
    为什么留 = 留着分支(本地提交, after, 占着分支的(跑('git', 'worktree', 'list', '--porcelain').stdout))
    if 为什么留:
        print('  本地分支 %s 没删：%s' % (分支, 为什么留))
    elif 本地提交 and 分支 != 'main':
        跑('git', 'branch', '-q', '-D', 分支)
        print('✓ 已删本地分支 %s' % 分支)


if __name__ == '__main__':
    main(sys.argv[1:])
