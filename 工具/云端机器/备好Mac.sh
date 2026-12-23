#!/bin/zsh
# GitHub 的 Mac 上跑真窗口的检查之前备好的几样，让它像用户的 Mac：系统中文、有苹方、屏幕放得下窗口；再备好后台浏览器和网页的依赖。
# 检查配置先把上回存着的取回来（~/himind-kept、web/node_modules），再跑这个：有的只接上，没有的现下。
# 只在 GitHub 的机器上跑：它改系统语言、装系统字体、改屏幕大小，别处一进来就退。
set -euo pipefail
[[ ${GITHUB_ACTIONS-} == true ]] || { print -r -- "只在 GitHub 的机器上跑：它改系统语言、字体和屏幕大小。"; exit 2; }
zmodload zsh/datetime
here=${0:A:h}
root=${here:h:h}
kept=$HOME/himind-kept
browser_tool=0.39.1  # agent-browser 用哪一版：和 web/checks/linux/setup.sh 写的一样
mkdir -p $kept
logs=$(mktemp -d)

# 语言先改好：之后开的程序才是中文的
defaults write -g AppleLanguages -array zh-Hans-US en-US
defaults write -g AppleLocale zh-Hans_US

fonts() { HIMIND_PINGFANG=$kept/苹方.zip node $here/装苹方.mjs; }
# 现编要十几秒：编好的跟着 $kept 存起来，写法变了（名字里带着它的校验值）才重编
screen() {
  local sum tool
  sum=$(shasum -a 256 $here/调大屏幕.swift)
  tool=$kept/调大屏幕-${sum[1,12]}
  [[ -x $tool ]] || swiftc -module-name Screen -o $tool $here/调大屏幕.swift
  $tool
}
# GitHub 的苹果机器开着「减弱动态效果」「降低透明度」：开着时动图照规矩不自己放、玻璃画成实色，照一般人的 Mac 关掉
looks() {
  defaults write com.apple.universalaccess reduceMotion -bool false
  defaults write com.apple.universalaccess reduceTransparency -bool false
}
# 检查里的小网页服务都是 Python 自带的那种，开起来之前先查一遍 127.0.0.1 叫什么名字。GitHub 的苹果机器上这一查要等 36 秒
# （2026-12-23 量过：全链路开场起三个，75 秒；不查 20 秒）。名字只用来写在回话里，没人看：直接拿地址当名字
names() {
  mkdir -p $kept/python
  print -r -- $'import socket\nsocket.getfqdn = lambda name="": name or "localhost"' >$kept/python/sitecustomize.py
}
# 系统给硬盘编搜索索引（聚焦搜索），一开机就占掉三个核里的一两个（2026-12-23 量过：还没开 himind，它就吃着 174%）。himind 用不到它，关掉。
# 关这一下有时 4 秒、有时 21 秒才回：放后台关，不等它；没关成只是慢一点，不算没备好
index() { nohup sudo mdutil -i off / /System/Volumes/Data >$kept/关索引.log 2>&1 & }
# 后台浏览器：agent-browser 直接链到它的本体（npm 装出来的那个命令每一句都先开一回 Node），Chrome 用机器上自带的那个测试版
browser() {
  local tool=$kept/browser-tool native
  native=$tool/node_modules/agent-browser/bin/agent-browser-darwin-arm64
  if [[ "$($tool/agent-browser --version 2>/dev/null || true)" != "agent-browser $browser_tool" ]]; then
    rm -rf $tool
    mkdir -p $tool
    npm install --silent --no-audit --no-fund --prefix $tool agent-browser@$browser_tool
    [[ -x $native ]] || node $tool/node_modules/agent-browser/scripts/postinstall.js
    ln -s $native $tool/agent-browser
  fi
  $tool/agent-browser --version
}
# 网页的依赖照 package-lock.json 的内容认（取代码时文件时间都是新的，照时间认会每回重装）；打包应用.sh 照时间认，所以最后碰一下
modules() {
  local lock
  lock=$(shasum -a 256 $root/web/package-lock.json)
  if [[ "$(cat $root/web/node_modules/.himind-lock 2>/dev/null || true)" != ${lock%% *} ]]; then
    (cd $root/web && npm ci --silent --no-audit --no-fund)
    print -r -- ${lock%% *} >$root/web/node_modules/.himind-lock
  fi
  touch $root/web/node_modules/.package-lock.json
}

jobs_named=(index fonts screen looks names browser modules)
typeset -A pids
for one in $jobs_named; do
  ( from=$EPOCHREALTIME; $one; printf '⏱ %s 用了 %.1f 秒\n' $one $(( EPOCHREALTIME - from )) ) >$logs/$one 2>&1 &
  pids+=($one $!)  # 写成 pids[$one]=$! 时 zsh 不认 $!，存进去的是这两个字
done
lost=()
for one in $jobs_named; do
  wait $pids[$one] || lost+=$one
  cat $logs/$one
done
(( ! $#lost )) || { print -r -- "✗ 机器没备好：${(j:、:)lost}"; exit 1; }

chrome=("/Applications/Google Chrome for Testing.app/Contents/MacOS/Google Chrome for Testing"(N))
(( $#chrome )) || { print -r -- "✗ 机器上没有 Google Chrome for Testing"; exit 1; }
print -r -- "后台浏览器用 $("$chrome[1]" --version)"
print -r -- "$kept/browser-tool" >>$GITHUB_PATH
print -r -- "AGENT_BROWSER_EXECUTABLE_PATH=$chrome[1]" >>$GITHUB_ENV
print -r -- "PYTHONPATH=$kept/python" >>$GITHUB_ENV
