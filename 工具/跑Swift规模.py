"""规模和量速度那几样怎么分到三台上跑（跑Swift测试.py 的「跑 规模」用）。它们不进普通的一份：有的要造五十万条、有的要机器空着才量得准。

每台先把不怕挤的同时跑完，再把量速度的一样样单独量。加一样、挪一样，改下面的「台们」；每样只能在一台上出现。
"""
import re
import tempfile
import threading
import time
from pathlib import Path

import 起Swift测试 as 起法

开 = {'HIMIND_LIST_SCALE': '1'}
一条一条 = {**开, 'SWT_EXPERIMENTAL_MAXIMUM_PARALLELIZATION_WIDTH': '1'}
# 名字 → (挑哪几条的参数, 环境变量)
活 = {
    '五十万条第一屏': (['--filter', 'SearchScaleTests/firstScreen'], 一条一条),
    '推送': (['--filter', 'WindowRoutesTests.pushesNewItems'], None),
    '一百件排着': (['--filter', 'ExtractTests.staysQuickWithAQueue'], None),
    '五十万条核对': (['--filter', 'SearchScaleTests/matches'], 开),
    # 量的是整个进程占的内存，所以和抽收藏分成两个进程
    '备份内存': (['--filter', 'BackupScaleTests/restoreCheck'], 开),
    '抽收藏': (['--filter', 'BackupScaleTests/sampler'], 开),
    '三千条': (['--no-parallel', '--filter', 'ListPageSpeedTests'], None),
    '知识库三万条': (['--filter', 'KnowledgeScaleTests'], None),
    '知识库三万条里找': (['--filter', 'KnowledgeFindScaleTests'], None),
    '十万条列表': (['--filter', 'ListScaleTests'], 一条一条),
}
# 每台：(不怕挤、同时跑的, 等机器空下来一样样量的)。造好的五十万条由「五十万条核对」留下，存缓存的就是它那台（第 2 台）
台们 = [
    ([], ['五十万条第一屏', '推送', '知识库三万条', '知识库三万条里找']),
    (['五十万条核对', '备份内存', '抽收藏'], ['三千条']),
    ([], ['一百件排着', '十万条列表']),
]


def 用到的组(第几):
    """第几台要用的测试组，只编这几组的文件时用。"""
    return {re.match(r'\w+', 参数[参数.index('--filter') + 1])[0] for 名们 in 台们[第几 - 1] for 名 in 名们 for 参数 in [活[名][0]]}


def 跑(第几=None):
    """跑第几台的（从 1 数）；不写就在这一台上挨着跑完三台的。回（没过的, 偶发的）。"""
    没过, 偶发 = [], []
    # 不写时第 2 台的排最前：它把造好的五十万条留下，第一屏接着用，不用再造一遍
    for 台 in [第几] if 第几 else [2, 1, 3]:
        同时的, 单独的 = 台们[台 - 1]
        没过 += 同时跑(同时的)
        又没过, 又偶发 = 挨个量(单独的)
        没过 += 又没过
        偶发 += 又偶发
    return 没过, 偶发


def 同时跑(名们):
    坏 = []
    with tempfile.TemporaryDirectory() as 夹:
        def 一路(名):
            with open(Path(夹) / 名, 'w') as 写:
                if 起一样(名, 写):
                    坏.append(名)

        线们 = [threading.Thread(target=一路, args=(名,)) for 名 in 名们]
        for 线 in 线们:
            线.start()
        for 线 in 线们:
            线.join()
        for 名 in 名们:
            print((Path(夹) / 名).read_text(encoding='utf-8', errors='replace'), end='', flush=True)
    return [名 for 名 in 名们 if 名 in 坏]


def 挨个量(名们):
    """一样量完再量下一样；没过的紧接着再量一回，过了算偶发。"""
    没过, 偶发 = [], []
    for 名 in 名们:
        if 起一样(名):
            (没过 if 起一样(名) else 偶发).append(名)
    return 没过, 偶发


def 起一样(名, 写=None):
    参数, 环境 = 活[名]
    开始 = time.monotonic()
    码 = 起法.起(参数, 环境, 写到=写)
    print(f'⏱ {名} 用了 {time.monotonic() - 开始:.0f} 秒', file=写, flush=True)
    return 码
