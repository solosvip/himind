"""SQLite 的一致快照；安装命令在停旧后台后、启动新后台前调用。"""
from __future__ import annotations

import sqlite3
import re
from datetime import datetime, timezone
from pathlib import Path
from uuid import uuid4
from contextlib import closing


def 备份(资料库: Path) -> Path | None:
    源文件 = 资料库 / '数据库' / '核心库.sqlite'
    if not 源文件.exists():
        return None
    目录 = 源文件.parent / '升级前备份'
    目录.mkdir(exist_ok=True)
    时间 = datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%S%fZ')
    目标 = 目录 / f'升级前-{时间}-{uuid4().hex[:8]}.sqlite'
    临时 = 目标.with_suffix('.writing')
    try:
        # 不直接拷主文件：刚提交的内容可能还在 WAL；SQLite backup 会一起合进快照。
        with closing(sqlite3.connect(源文件.as_uri() + '?mode=ro', uri=True)) as 源:
            with closing(sqlite3.connect(临时)) as 副本:
                源.backup(副本)
                if 副本.execute('PRAGMA integrity_check').fetchone() != ('ok',):
                    raise RuntimeError('升级前数据库备份核对失败，停止安装')
        临时.replace(目标)
    finally:
        临时.unlink(missing_ok=True)
    # 只清理本命令创建的完整快照，不碰用户放在这个文件夹里的其他文件。
    自动快照 = [文件 for 文件 in 目录.iterdir()
            if re.fullmatch(r'升级前-\d{8}T\d{12}Z-[a-f0-9]{8}\.sqlite', 文件.name) and 文件.is_file()]
    for 旧 in sorted(自动快照, reverse=True)[3:]:
        旧.unlink()
    return 目标
