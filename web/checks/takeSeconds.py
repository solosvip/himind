#!/usr/bin/env python3
"""照 GitHub 上跑过的检查，把每个脚本用了几秒记下来：几台机器分份照它分匀（lib/shares.zsh）。

    python3 web/checks/takeSeconds.py 运行编号 [运行编号…]    从 GitHub 取那几回的记录（要装着 gh）
    python3 web/checks/takeSeconds.py 记录文件 [记录文件…]    已经取下来的记录

网页的写进 web/checks/seconds.txt，插件各段的写进 浏览器插件/检查/各段秒数.txt；几回都有的取中间那个数，这几回没跑到的留着原来的数。
各份的用时差得多了（检查列表里看得出来），拿最近两三回全过的运行编号跑一遍它，提交这两个文件就行。
"""
import re
import statistics
import subprocess
import sys
from pathlib import Path

CHECKS = Path(__file__).resolve().parent
PLUGIN = CHECKS.parents[1] / "浏览器插件" / "检查"
LAP = re.compile(r"⏱ (插件·)?(\S+) 用了 ([\d.]+) 秒")


def log_text(source: str) -> str:
    if source.isdigit():
        done = subprocess.run(["gh", "run", "view", source, "--log"], capture_output=True, text=True)
        if done.returncode:
            sys.exit(f"取不到 {source} 的记录：{done.stderr.strip()}")
        return done.stdout
    return Path(source).read_text(encoding="utf-8", errors="replace")


def read_table(file: Path) -> dict:
    rows = (line.split() for line in file.read_text(encoding="utf-8").splitlines() if line and not line.startswith("#"))
    return {name: float(seconds) for name, seconds in rows}


def web_has(name: str) -> bool:
    """还有没有这个脚本、这一段（lib/sections.zsh）：脚本分了段的，只记 脚本名.第几段，不记整个脚本"""
    script, _, section = name.partition(".")
    file = CHECKS / f"{script}.sh"
    if not file.exists():
        return False
    return section in (re.findall(r"^if section (\d+) ", file.read_text(encoding="utf-8"), re.M) or [""])


def write_table(file: Path, taken: dict, exists) -> int:
    head = [line for line in file.read_text(encoding="utf-8").splitlines() if line.startswith("#")]
    table = {name: seconds for name, seconds in read_table(file).items() if exists(name)}
    fresh = {name: statistics.median(seconds) for name, seconds in taken.items() if exists(name)}
    table.update(fresh)
    file.write_text("\n".join(head + [f"{name} {table[name]:.1f}" for name in sorted(table)]) + "\n", encoding="utf-8")
    return len(fresh)


def main(sources: list) -> None:
    if not sources:
        sys.exit(__doc__)
    web_taken, plugin_taken = {}, {}
    for source in sources:
        for of_plugin, name, seconds in LAP.findall(log_text(source)):
            (plugin_taken if of_plugin else web_taken).setdefault(name, []).append(float(seconds))
    web = write_table(CHECKS / "seconds.txt", web_taken, web_has)
    plugin = write_table(PLUGIN / "各段秒数.txt", plugin_taken, lambda name: (PLUGIN / f"{name}端到端.sh").exists())
    print(f"记下了：网页 {web} 个脚本，插件 {plugin} 段")


main(sys.argv[1:])
