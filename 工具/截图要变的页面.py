#!/usr/bin/env python3
"""PR 描述里「截图要变的页面：…」那一行写了哪几页（web/checks/compareMain.sh 在 CI 里用它判截图对比）。

页面名之间用顿号、逗号、分号、空格隔开；括号里的是说明，不算页面名。
（2026-11-28 PR #217：写成「窗口-搜索全部来源（详情开着，里面……）」，括号里的逗号把说明也拆成了页面名，认不出这一页，白跑了一轮 CI。）
没写这一行打印「没写」；写「无」打印一个空行。小测试是 工具/截图要变的页面的测试.py。要兼容 Python 3.9（CI 虚拟机里是 3.9）。

用法：HIMIND_PR_BODY="PR 描述" python3 工具/截图要变的页面.py
"""

import os
import re

行头 = re.compile(r"\s*(?:[-*]\s+)?(?:\*\*)?截图要变的页面(?:\*\*)?\s*[:：]\s*(?:\*\*)?(.*)")
括号 = re.compile(r"（[^（）]*）|\([^()]*\)")
隔开 = re.compile(r"[、，,；;\s]+")


def 要变的页面(描述):
    """描述里写了要变的几页；没写这一行是 None"""
    for 行 in 描述.splitlines():
        对上 = 行头.match(行)
        if 对上:
            名字们 = (名.strip("*`") for 名 in 隔开.split(括号.sub(" ", 对上.group(1))))
            return [名 for 名 in 名字们 if 名 and 名 != "无"]
    return None


if __name__ == "__main__":
    页面 = 要变的页面(os.environ.get("HIMIND_PR_BODY", ""))
    print("没写" if 页面 is None else "\n".join(页面))
