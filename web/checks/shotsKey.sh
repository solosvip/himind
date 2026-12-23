#!/bin/zsh
# 主线那一边的截图存着能不能接着用，看这串字变没变：shotsKey.sh [和哪一版比，默认 origin/main]
# 照主线的网页、两边共用的编造数据和单独的检查页、每一页怎么搭（compareMain.sh）、用哪个浏览器算出来，哪样变了都得重拍。
# compareMain.sh 拿它当文件夹名，检查配置拿它当缓存的名字。
set -euo pipefail
repo=${0:A:h:h:h}
{
  git -C $repo rev-parse "${1:-origin/main}:web"
  git -C $repo ls-files -s -- 新原型 web/checks/pages web/checks/compareMain.sh web/checks/linux/setup.sh
  git -C $repo diff -- 新原型 web/checks/pages web/checks/compareMain.sh
  print -r -- $OSTYPE ~/.agent-browser/browsers/chrome-*(N:t)
} | git hash-object --stdin | cut -c1-16
