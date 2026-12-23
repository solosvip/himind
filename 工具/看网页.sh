#!/bin/zsh
# 在 Safari 里看正式版的网页（himind 窗口里的网页和 Safari 是同一个内核，看到的最接近）：
#   zsh 工具/看网页.sh            窗口里的界面（index.html）：侧栏、列表、详情，接假外框，数据是新原型里编的那些
#   zsh 工具/看网页.sh 设计规范页  设计规范页（design.html）：公用零件的全貌
#   zsh 工具/看网页.sh 其他来源    窗口里的界面，连同正式版里藏着的来源（公众号、Reddit、网页、小红书、Instagram、抖音、哔哩哔哩、YouTube、视频、文件，docs/adr/0007）和知识库（第 34 张工单）一起露出来；这时还能从访达把视频、PDF、MD 拖进窗口
# 先打包网页，在本机开一个只给自己看的网页服务（127.0.0.1、空着的端口），用 Safari 打开。看完在这个窗口按 Ctrl+C 关掉服务。
# 只读打包好的网页和新原型的编造数据，不碰资料库、不碰正在用的 himind。临时文件夹只放两个链接，关掉时删掉。
set -euo pipefail

case ${1:-窗口} in
  窗口) page=index.html ;;
  设计规范页) page=design.html ;;
  其他来源) page='index.html?sources=all' ;;
  *) print -r -- "用法：zsh 工具/看网页.sh [窗口|设计规范页|其他来源]"; exit 2 ;;
esac
repo=${0:A:h:h}
web=$repo/web
cd $web
{ [[ node_modules/.package-lock.json -nt package-lock.json ]] || npm ci --no-audit --no-fund; }
npm run -s build >/dev/null
# 照假外框认的位置摆：打包好的网页在 /web/，新原型在 /新原型/（web/src/bridge/lib/fake/fakeShell.ts 从 ../新原型/ 读）
site=$(mktemp -d /tmp/himind-look.XXXXXX)
ln -s $web/dist $site/web
ln -s $repo/新原型 $site/新原型
port=$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
python3 -m http.server --bind 127.0.0.1 --directory $site $port >/dev/null 2>&1 &
server=$!
trap 'kill $server 2>/dev/null || true; [[ $site == /tmp/himind-look.* ]] && rm -rf -- $site' EXIT INT TERM
url="http://127.0.0.1:$port/web/$page"
for _ in {1..50}; do curl -s --max-time 1 -o /dev/null "$url" && break; sleep 0.1; done
open -a Safari "$url"
print -r -- "开在 Safari 里了：$url（看完在这里按 Ctrl+C 关掉）"
wait $server
