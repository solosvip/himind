#!/bin/zsh
# 需要本机已有的 Developer ID；CI 不带用户私钥，日常门禁里的安装事务检查不依赖它。
set -euo pipefail
root=${0:A:h:h}
if [[ -d /opt/homebrew/opt/node@24/bin ]]; then
  export PATH="/opt/homebrew/opt/node@24/bin:$PATH"
fi
temp=$(mktemp -d -t himind-install-signcheck)
trap 'rm -rf -- "$temp"' EXIT
app=$(zsh $root/工具/打包应用.sh 检查版签名 $temp)
python3 $root/工具/签名安装检查.py $app
