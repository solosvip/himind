#!/usr/bin/env python3
"""工具/合并打标签.py 的小测试：检查没过、还没跑完、合并没成、main 上不是这次合并时都要停下、不打标签；都对才放过。

用法（在仓库根目录运行）：python3 工具/合并打标签的测试.py
工具/跑检查.py 的「规则」会跑 工具/ 里所有「…的测试.py」。要兼容 Python 3.9（苹果系统自带的是 3.9）。
"""

import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import 合并打标签 as 工具  # noqa: E402

标题 = 'feat(工具): 合并和打标签改成一条固定的命令（v0.4.69）'
版本管理 = '# 版本管理\n\n## v0.4.68｜2026-11-17｜上一版\n\n## v0.4.69｜2026-11-17｜合并和打标签改成一条固定的命令\n'


def 检查(conclusion='SUCCESS', status='COMPLETED', startedAt='2026-11-17T12:24:24Z'):
    return {'name': '全部检查', 'status': status, 'conclusion': conclusion, 'startedAt': startedAt, 'detailsUrl': 'https://x'}


def 开着的PR(**改):
    pr = {'number': 70, 'state': 'OPEN', 'title': 标题, 'mergeStateStatus': 'CLEAN', 'statusCheckRollup': [检查()]}
    pr.update(改)
    return pr


def 合了的PR(**改):
    pr = {'number': 70, 'state': 'MERGED', 'title': 标题, 'mergeCommit': {'oid': 'abc123'}}
    pr.update(改)
    return pr


class 读标题和条目(unittest.TestCase):
    def test_版本号在标题末尾的括号里(self):
        self.assertEqual(工具.版本号(标题), 'v0.4.69')
        self.assertIsNone(工具.版本号('feat(工具): 没写版本号'))
        self.assertIsNone(工具.版本号('feat: 写在中间（v0.4.69）后面还有字'))

    def test_条目标题(self):
        self.assertEqual(工具.条目标题(版本管理, 'v0.4.69'), '合并和打标签改成一条固定的命令')
        # 防：v0.4.6 撞上 v0.4.69 那一行
        self.assertIsNone(工具.条目标题(版本管理, 'v0.4.6'))


class 合完收分支(unittest.TestCase):
    pr = 合了的PR(headRefName='fix/a', headRefOid='head1')

    def test_没有PR以外的提交也没被占着_删(self):
        self.assertIsNone(工具.留着分支('head1', self.pr, {'main': '/m'}))

    def test_被文件夹占着_留着_那个文件夹不动(self):
        # 防：合一个 PR，正在用的工作文件夹连没提交的东西一起没了
        self.assertEqual(工具.留着分支('head1', self.pr, {'fix/a': '/wt'}), '/wt 正用着它')

    def test_本地有没推上去的提交_留着(self):
        # 防：推完又提交了一次，合并时跟着分支一起删了
        self.assertEqual(工具.留着分支('head2', self.pr, {}), '本地还有没推上去的提交')

    def test_本地没有这条分支_没什么可删(self):
        self.assertIsNone(工具.留着分支('', self.pr, {}))

    def test_读worktree清单(self):
        清单 = 'worktree /m\nHEAD a\nbranch refs/heads/main\n\nworktree /wt 甲\nHEAD b\nbranch refs/heads/fix/a\n\nworktree /d\nHEAD c\ndetached\n'
        self.assertEqual(工具.占着分支的(清单), {'main': '/m', 'fix/a': '/wt 甲'})

    def test_合并时写明标题(self):
        # 防：只有一笔提交的 PR，GitHub 拿那笔提交的标题去用，版本号丢了（2026-12-23 合 #18）
        self.assertIn("'--subject'", Path(工具.__file__).read_text(encoding='utf-8'))

    def test_合并命令不带删分支(self):
        # 防：哪天又加回去，gh 连 worktree 一起删
        源码 = Path(工具.__file__).read_text(encoding='utf-8')
        self.assertNotIn("'--delete-branch'", 源码)


class 偶发提醒(unittest.TestCase):
    def test_只挑偶发没过那几条(self):
        # 防：GitHub 自己挂的提醒（比如 Node 过时）也被当成偶发
        提醒们 = [{'title': '偶发没过', 'message': '应用 第一回没过，单独再跑一回过了'},
                {'title': '', 'message': 'Node.js 20 is deprecated'}]
        self.assertEqual(工具.偶发(提醒们), ['应用 第一回没过，单独再跑一回过了'])
        self.assertEqual(工具.偶发([]), [])

    def test_从检查链接取编号(self):
        self.assertEqual(工具.检查编号({'detailsUrl': 'https://github.com/a/b/actions/runs/46897211385/job/143516762839'}), '143516762839')
        self.assertIsNone(工具.检查编号({'detailsUrl': 'https://x'}))
        self.assertIsNone(工具.检查编号(None))


class 合之前(unittest.TestCase):
    def test_都对放过(self):
        self.assertEqual(工具.合前问题(开着的PR(), {'v0.4.68'}, 版本管理), [])

    def test_最新那次没过拦住_旧的通过不算(self):
        # 防：v0.4.68 那次——前一次跑通过了，推了新提交后最新那次没过，照样合、打标签
        pr = 开着的PR(statusCheckRollup=[检查('SUCCESS', startedAt='2026-11-17T10:00:00Z'), 检查('FAILURE', startedAt='2026-11-17T12:00:00Z')])
        问题 = 工具.合前问题(pr, set(), 版本管理)
        self.assertEqual(len(问题), 1)
        self.assertIn('没通过', 问题[0])

    def test_旧的取消了_最新那次通过放过(self):
        # 防：rollup 第一条是取消掉的旧记录，被当成没过
        pr = 开着的PR(statusCheckRollup=[检查('CANCELLED', startedAt='2026-11-17T12:24:18Z'), 检查('SUCCESS', startedAt='2026-11-17T12:24:24Z')])
        self.assertEqual(工具.合前问题(pr, set(), 版本管理), [])

    def test_还没跑完拦住(self):
        pr = 开着的PR(statusCheckRollup=[检查(None, status='IN_PROGRESS')])
        self.assertIn('还没跑完', 工具.合前问题(pr, set(), 版本管理)[0])

    def test_还没有检查拦住(self):
        self.assertIn('还没有', 工具.合前问题(开着的PR(statusCheckRollup=[]), set(), 版本管理)[0])

    def test_GitHub说还不能合拦住(self):
        self.assertIn('不能合', 工具.合前问题(开着的PR(mergeStateStatus='BLOCKED'), set(), 版本管理)[0])

    def test_只差闸不等的苹果机器_可以合_别的都不行(self):
        """防：苹果机器那组真没过、或者别的组被停掉了，也放过去"""
        def 问题(*别的, 状态='UNSTABLE'):
            各份 = [检查()] + [{'name': 名, 'status': 跑到, 'conclusion': 果, 'startedAt': '2026-12-23T10:00:00Z'} for 名, 跑到, 果 in 别的]
            return 工具.合前问题(开着的PR(mergeStateStatus=状态, statusCheckRollup=各份), set(), 版本管理)
        self.assertEqual(问题(('真窗口 1/1', 'COMPLETED', 'CANCELLED'), ('只在Mac', 'QUEUED', ''), ('规则', 'COMPLETED', 'SUCCESS')), [])
        self.assertTrue(问题(('真窗口 1/1', 'COMPLETED', 'FAILURE')))
        self.assertTrue(问题(('网页 1/8', 'COMPLETED', 'CANCELLED')))
        self.assertTrue(问题(('只在Mac', 'QUEUED', ''), 状态='BEHIND'))

    def test_苹果机器那两组几处写的一样(self):
        """「没变就不等」的那两组，闸、合并、看检查三处要认同样的名字"""
        文字 = (Path(__file__).resolve().parent / 'CI/要不要跑.py').read_text(encoding='utf-8')
        self.assertIn('\n苹果机器 = %s\n' % (工具.苹果机器,), 文字)
        看 = (Path(__file__).resolve().parent / 'CI/看检查.py').read_text(encoding='utf-8')
        self.assertIn('\n苹果机器 = %s ' % (工具.苹果机器,), 看)

    def test_主线上苹果机器没过_先补好再合别的(self):
        """没碰外框的 PR 不等苹果机器就合，后来查出毛病：没人看见，一个接一个合在坏的主线上面"""
        坏的 = {'真窗口': ('没过', 'feat: 甲 (#7)'), '只在Mac': ('在查', 'feat: 乙 (#8)')}
        self.assertEqual(len(工具.主线问题(坏的, False)), 1)
        self.assertIn('#7', 工具.主线问题(坏的, False)[0])
        self.assertEqual(工具.主线问题(坏的, True), [])
        self.assertEqual(工具.主线问题({'真窗口': ('说不准', ''), '只在Mac': ('过', '')}, False), [])

    def test_合的时候还在查的那几份说得出来(self):
        各份 = [{'name': '只在Mac', 'status': 'QUEUED'}, {'name': '真窗口 1/1', 'status': 'COMPLETED'}, {'name': '网页 1/8', 'status': 'QUEUED'}]
        self.assertEqual(工具.还在查的(各份), ['只在Mac'])

    def test_标签已经有了拦住(self):
        self.assertIn('已经有了', 工具.合前问题(开着的PR(), {'v0.4.69'}, 版本管理)[0])

    def test_没写版本号或没有条目拦住(self):
        self.assertIn('没写版本号', 工具.合前问题(开着的PR(title='feat: 没写'), set(), 版本管理)[0])
        self.assertIn('没有「## v0.4.69', 工具.合前问题(开着的PR(), set(), '# 版本管理\n')[0])

    def test_已经合了或关了拦住(self):
        self.assertIn('不是开着的', 工具.合前问题(开着的PR(state='CLOSED'), set(), 版本管理)[0])


class 补标签(unittest.TestCase):
    def test_合了还没打的能补_已经有的说一声_不在主线上的不补(self):
        # 防：合进去了、标签没打成，再跑一次只会说「不是开着的」，只好手敲标签（2026-12-23 合 #10）
        self.assertEqual(工具.补标签问题(合了的PR(), {'v0.4.68'}, True), [])
        self.assertIn('标签也在', 工具.补标签问题(合了的PR(), {'v0.4.69'}, True)[0])
        self.assertIn('不在', 工具.补标签问题(合了的PR(), set(), False)[0])

    def test_别的窗口占着主线的记号_照样取得到最新的(self):
        # 防：几个窗口同一刻取主线，撞锁停在半路，合了没打标签
        def git(在哪, *参数):
            return subprocess.run(['git', '-C', str(在哪), '-c', 'user.name=a', '-c', 'user.email=a@example.com', *参数],
                                  capture_output=True, text=True, check=True).stdout.strip()
        原来在 = os.getcwd()
        with tempfile.TemporaryDirectory() as 临时:
            远, 近 = Path(临时, '远'), Path(临时, '近')
            远.mkdir()
            git(远, 'init', '-q', '-b', 'main')
            git(远, 'commit', '-q', '--allow-empty', '-m', '第一笔')
            git(临时, 'clone', '-q', str(远), str(近))
            git(远, 'commit', '-q', '--allow-empty', '-m', '第二笔')
            锁 = 近 / '.git/refs/remotes/origin/main.lock'
            锁.parent.mkdir(parents=True, exist_ok=True)
            锁.touch()
            os.chdir(近)
            try:
                self.assertEqual(工具.取主线(), git(远, 'rev-parse', 'main'))
                self.assertEqual(git(近, 'log', '-1', '--format=%s', git(远, 'rev-parse', 'main')), '第二笔')
            finally:
                os.chdir(原来在)


class 合之后(unittest.TestCase):
    def test_都对放过(self):
        self.assertEqual(工具.合后问题(合了的PR(), 'abc123', 版本管理), [])

    def test_没合进去拦住(self):
        # 防：合并命令失败了（CI 没过、有冲突），还往下打标签
        问题 = 工具.合后问题(合了的PR(state='OPEN', mergeCommit=None), 'old999', 版本管理)
        self.assertEqual(len(问题), 1)
        self.assertIn('没有合进去', 问题[0])

    def test_main上不是这次合并拦住(self):
        # 防：标签打在了上一版的提交上
        问题 = 工具.合后问题(合了的PR(), 'old999', 版本管理)
        self.assertEqual(len(问题), 1)
        self.assertIn('不是这次合并出来的', 问题[0])

    def test_main上没有条目拦住(self):
        self.assertIn('没有这一版的条目', 工具.合后问题(合了的PR(), 'abc123', '# 版本管理\n')[0])


if __name__ == '__main__':
    unittest.main(verbosity=0)
