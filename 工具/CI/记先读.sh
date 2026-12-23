#!/bin/bash
# 记下编 Swift 时用得到编译工具的哪几段，给以后的机器先读（工具/CI/先读.py）。只在合并后备料里、编译工具换了版本时叫一回。
# 用法：记先读.sh <清单写到哪> <这台的名字，比如 后台 2/7>。要在已经编好后台的机器上叫：清掉内存里的，应用和测试各改一处、编一回，编完内存里有的就是用到的。
set -euo pipefail
list=$1; shift
# 应用一个字没改的那回，备机器时没编，别的台的测试文件还在：照那边的几步先摆好，不然这里从头全编
if git diff --quiet -- app; then python3 工具/跑Swift测试.py 只留 "$@"; fi
python3 工具/跑Swift测试.py 还原时间
python3 工具/跑Swift测试.py 备料
source=$(find app/Sources/Agent -name '*.swift' | LC_ALL=C sort | head -1)
suite=$(find app/Tests/AgentTests -name '*Tests.swift' | LC_ALL=C sort | head -1)
printf '\nenum TouchedForReading { static let one = 1 }\n' >>"$source"
printf '\nenum TouchedForReadingTests { static let one = 1 }\n' >>"$suite"
# 开机时那几路「整份读」还没读完的话，清了内存它们又接着往里读，记出来的就不是用到的（多记了一倍）
while pgrep -x cat >/dev/null; do sleep 0.5; done
sync
echo 3 | sudo tee /proc/sys/vm/drop_caches >/dev/null
python3 工具/跑Swift测试.py 编 测试 >"$RUNNER_TEMP/记先读.log" 2>&1 || { tail -30 "$RUNNER_TEMP/记先读.log"; exit 1; }
grep '⏱' "$RUNNER_TEMP/记先读.log"
mkdir -p "$(dirname "$list")"
sudo python3 工具/CI/先读.py 记 "$list"
sudo chown "$(id -u)" "$list"
