#!/usr/bin/env python3
"""对着真后台跑插件检查时用：把真资料库里收到的东西，整理成和假后台的 collected.json 一样的样子，
跑检查.sh 里那些「后台收到了什么」的核对就能两边通用。只读检查自己建的临时资料库，不碰用户的资料库。

用法：python3 浏览器插件/检查/真后台收到的.py <临时资料库>   结果打印出来：{第一条推文编号: {source, action, root, raw: {tweets}}}
（公众号文章、小红书笔记、抖音视频：{编号: {…, raw: 插件交的那一包}}，和假后台记的一样）
action：重新抓取过的是 refresh，否则是 save（真后台不记最近一次是什么动作，按核心库里的更新时间是否晚于保存时间算，
时间记到毫秒，同一秒里先存后重新抓取也分得出来）。
"""

import json
import sqlite3
import sys
from pathlib import Path

library = Path(sys.argv[1])
database = sqlite3.connect(str(library / "数据库" / "核心库.sqlite"))
received = {}
for source, source_id, folder, saved_at, updated_at, trashed in database.execute(
    "SELECT source, source_id, folder, saved_at, updated_at, trashed_at IS NOT NULL FROM items ORDER BY id"
):
    raw = json.loads((library / folder / ".原始数据.json").read_text(encoding="utf-8"))
    received[source_id] = {
        "source": source,
        "action": "refresh" if updated_at > saved_at else "save",
        "root": {"id": raw["id"]},
        # 公众号文章：后台把插件交的那一包原样存在 article 底下，小红书笔记、抖音视频存在 raw 底下，拿出来和假后台记的一个样子
        "raw": {"tweets": raw["tweets"]} if "tweets" in raw else raw.get("article", raw.get("raw")),
        # 在不在废纸篓（自动保存提示上「撤销」了的，假后台记的一样）；不在的不写，和假后台一样
        **({"trashed": True} if trashed else {}),
    }
print(json.dumps(received, ensure_ascii=False))
