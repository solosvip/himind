#!/usr/bin/env python3
"""扫掉编译和检查留在临时文件夹里的旧东西（v0.4.675）。工具/跑检查.sh 每回一开头在旁边跑它（「快」也算），不等它。

为什么：每叫一次 swift build、swift test（什么都不用编的那种也算），系统的个人临时文件夹里就多五个上下的
TemporaryDirectory.XXXXXX，它自己从来不收。
2026-12-23 攒到四万多个：有磁盘一卸载，访达和几个「打开／存储」面板就把那个文件夹从头对一遍，各占满将近一个核、一转半小时，
检查跟着挤得超时。我们自己的检查跑到一半被停掉，也会在 /tmp 里留下现场，三天攒了五百多个。

只扫超过一天的（没过的那回，现场留一天够看），名字对不上的一概不碰：
  个人临时文件夹里的 TemporaryDirectory.XXXXXX：只删空的。刚留下的里面有编译器放的标记文件，过两三天系统把标记清掉才空
  /tmp 里的 himind-…-check.XXXXXX：我们的检查自己建的，整个删

别想着给编译单独一个临时文件夹、跑完一起删：SwiftPM 排队用的锁也放在临时文件夹里，换了地方，
同一份代码有两处同时在编就互相看不见，会踩坏编译目录（2026-12-23 试过：地方一样的排队等，换了的直接进去）。

用法（在哪运行都行）：python3 工具/扫旧临时.py。要兼容 Python 3.9（CI 虚拟机里是 3.9）。
"""
import os
import re
import shutil
import time

一天 = 24 * 60 * 60
编译留下的 = re.compile(r'TemporaryDirectory\.[A-Za-z0-9]{6}')
检查留下的 = re.compile(r'himind-(?:run|web|plugin|e2e)-check\.[A-Za-z0-9]{6}')
# getconf DARWIN_USER_TEMP_DIR 说的那个，$TMPDIR 平时指的就是它；不看 $TMPDIR，它被人换过时也扫得对地方
个人临时文件夹的编号 = 65537


def 扫(文件夹, 名字, 删):
    """文件夹里名字对得上、超过一天的那些文件夹，一个个交给「删」。删不掉的（里面有东西、别的窗口刚删了）跳过"""
    老 = time.time() - 一天
    with os.scandir(文件夹) as 里面:
        for 一个 in 里面:
            if not 名字.fullmatch(一个.name):
                continue
            try:
                if 一个.is_dir(follow_symlinks=False) and 一个.stat(follow_symlinks=False).st_mtime < 老:
                    删(一个.path)
            except OSError:
                pass


def 扫一遍(个人临时, 公用临时):
    扫(个人临时, 编译留下的, os.rmdir)
    扫(公用临时, 检查留下的, shutil.rmtree)


if __name__ == '__main__':
    扫一遍(os.confstr(个人临时文件夹的编号), '/tmp')
