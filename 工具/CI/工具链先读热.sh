#!/bin/bash
# Linux 机器上编 Swift 之前叫：在后台把编译器那几个大文件先读一遍，马上返回。刚开的机器硬盘没有热过，编译器用到哪读到哪，
# 改一处就要多等十几秒；取缓存、装东西那几秒里先读着，等到真编时多半已经在内存里了。
# 读哪几个：编一回时真的打开过的，从大到小（试跑里用 strace 记的，合计 1.3 GB，这几样占九成）。三路同时读，先用到的排前面。
[[ -d /usr/share/swift/usr/bin ]] || exit 0
cd /usr/share/swift/usr || exit 0
read_ahead() { nohup cat "$@" >/dev/null 2>&1 & }
read_ahead bin/swift-package bin/swift-driver lib/libclang.so.*.*.* lib/swift/linux/libFoundation*.so
read_ahead bin/swift-frontend lib/swift/host/compiler/*.so lib/swift/host/*.so lib/swift/linux/lib_FoundationICU.so
read_ahead $(find lib/swift/linux lib/swift/host -name '*.swiftmodule' -type f) lib/swift/linux/libswiftCore.so bin/clang-[0-9]*
exit 0
