#!/bin/bash
# Linux 机器上编 Swift 之前叫：在后台把编译工具先读进内存，马上返回。刚开的机器硬盘没有热过，编译工具用到哪读到哪，
# 改一处就要多等十几秒；取缓存、装东西那几秒里先读着，等到真编时已经在内存里了。
# 用法：工具链先读热.sh <清单>。清单记着编一回真用得到哪几段，只读那几段（工具/CI/先读.py）；没有清单、对不上的，读下面这几样整份的。
# 读了什么写在 $RUNNER_TEMP/先读.log。
[[ -d /usr/share/swift/usr/bin ]] || exit 0
here=$(cd "$(dirname "$0")" && pwd)
whole() {
  echo '改读整份'
  cd /usr/share/swift/usr || return
  # 编一回时真的打开过的，从大到小（试跑里用 strace 记的，合计 1.3 GB，这几样占九成）。三路同时读，先用到的排前面。
  cat bin/swift-package bin/swift-driver lib/libclang.so.*.*.* lib/swift/linux/libFoundation*.so >/dev/null 2>&1 &
  cat bin/swift-frontend lib/swift/host/compiler/*.so lib/swift/host/*.so lib/swift/linux/lib_FoundationICU.so >/dev/null 2>&1 &
  cat $(find lib/swift/linux lib/swift/host -name '*.swiftmodule' -type f) lib/swift/linux/libswiftCore.so bin/clang-[0-9]* >/dev/null 2>&1 &
  wait
}
{ python3 "$here/先读.py" 读 "${1:-没有}" || whole; } >"${RUNNER_TEMP:-/tmp}/先读.log" 2>&1 </dev/null &
disown
exit 0
