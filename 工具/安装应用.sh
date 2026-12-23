#!/bin/zsh
# 一条命令编译、签名、升级。真正替换前在终端问用户；不使用 sudo，不抢前台。
#   工具/安装应用.sh
set -euo pipefail
root=${0:A:h:h}
# 复用用户已安装的 Node 24；不安装任何运行时。
if [[ -d /opt/homebrew/opt/node@24/bin ]]; then
  export PATH="/opt/homebrew/opt/node@24/bin:$PATH"
fi
temp=$(mktemp -d -t himind-install)
trap 'rm -rf -- "$temp"' EXIT
app=$(zsh $root/工具/打包应用.sh 正式版 $temp)
python3 $root/工具/安装应用.py $app "$@"
