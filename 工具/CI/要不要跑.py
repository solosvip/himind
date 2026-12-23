#!/usr/bin/env python3
"""推上去的那一刻几十台机器一起开工（.github/workflows/检查.yml），每台先问一句：这次改的，用不用我跑。

  python3 工具/CI/要不要跑.py "网页 3/24" >> "$GITHUB_OUTPUT"      只认头一个词
    写一行 go=yes 或 go=no，再写一行 parts=这一组里要跑的几部分；为什么，写在日志里。
分成几组、每组包着哪几部分见下面的「组」；改了哪些文件要跑哪几部分，照 工具/按改动挑检查.txt。
只在 PR 上挑；推到别的分支（试跑）、手动开的，一律全跑。比不出改了什么也全跑：宁可多跑，不能悄悄少跑。
取代码时要带上一层（fetch-depth: 2）：PR 的那一版是「主线 ＋ 这个 PR」合出来的，和它的上一层比就是这个 PR 改了什么。
要兼容 Python 3.9。小测试在 工具/CI要不要跑的测试.py。
"""

import importlib.util
import os
import sys
from pathlib import Path

# 工作流里每一份的名字，头一个词就是组名（「网页 3/14」是「网页」组的）。那道闸（闸.py）照它认哪几份要等
组 = {
    '规则': ['规则'],
    '写法': ['网页'],
    '网页': ['网页'],
    '网页规模': ['网页'],
    '插件': ['插件'],
    '插件连真后台': ['插件连真后台'],
    '截图': ['网页'],
    '后台': ['应用'],
    '后台规模': ['后台规模'],
    '全链路': ['全链路'],
    # 下面两组在苹果机器上：真的开窗口的，和离不开苹果系统的 Swift 测试（外框的全部、后台里圈着的二十几条）
    '真窗口': ['真窗口'],
    '只在Mac': ['应用', '外框'],
}


def 挑检查():
    位置 = Path(__file__).resolve().parent.parent / '按改动挑检查.py'
    规格 = importlib.util.spec_from_file_location('picker', str(位置))
    模块 = importlib.util.module_from_spec(规格)
    规格.loader.exec_module(模块)
    return 模块


def 要跑的部分(事件, 描述):
    """(要跑的几部分, 为什么)。"""
    挑 = 挑检查()
    if 事件 != 'pull_request':
        return list(挑.全部), '不是 PR，全跑'
    try:
        部分, 为什么 = 挑.挑(挑.读清单(挑.清单.read_text(encoding='utf-8')), 挑.改了哪些('HEAD^1'), 描述)
    except Exception as 错:  # noqa: BLE001  清单写错、git 出错都一样：比不出来就全跑
        return list(挑.全部), '比不出改了什么（%s），全跑' % (getattr(错, 'stderr', '') or 错)
    return 部分, '；'.join(为什么)


def 这一组(名字, 部分):
    """这一组里这次要跑的几部分，照组里写的先后。"""
    return [p for p in 组[名字] if p in 部分]


def main(参数):
    参数 = [' '.join(参数).split(' ')[0]]
    if 参数[0] not in 组:
        sys.exit('用法：python3 工具/CI/要不要跑.py <%s>' % '|'.join(组))
    部分, 为什么 = 要跑的部分(os.environ.get('GITHUB_EVENT_NAME', ''), os.environ.get('HIMIND_PR_BODY') or '')
    我的 = 这一组(参数[0], 部分)
    print('go=%s' % ('yes' if 我的 else 'no'))
    print('parts=%s' % ' '.join(我的))
    print('%s：%s（%s）' % (参数[0], '要跑 ' + '、'.join(我的) if 我的 else '这次用不着', 为什么), file=sys.stderr)


if __name__ == '__main__':
    main(sys.argv[1:])
