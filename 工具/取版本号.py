"""打包时写进 himind 的版本号：版本管理.md 里版本号最大的那一条，不管它排在哪。

  python3 工具/取版本号.py 版本管理.md

不取排在最后的那条：条目照理往末尾加，可 v0.4.440～444 被插到了 v0.4.439 前面（旧条目的先后又不许改，见 提交前检查「十一」），
取最后一条时装好的 himind 一直写 0.4.439（2026-12-08 装 v0.4.444 后发现）。
"""
import re
import sys
from pathlib import Path

_条目 = re.compile(r'^## v(\d+(?:\.\d+)*)｜', re.M)


def 最新版本(版本管理):
    版本们 = _条目.findall(版本管理)
    if not 版本们:
        raise ValueError('版本管理.md 里没有「## v版本号｜日期｜标题」这样的条目')
    return max(版本们, key=lambda 版本: tuple(int(段) for 段 in 版本.split('.')))


if __name__ == '__main__':
    print(最新版本(Path(sys.argv[1]).read_text(encoding='utf-8')))
