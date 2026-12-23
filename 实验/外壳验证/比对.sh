#!/bin/zsh
# 原生外框和原型逐像素比对：两边同时重新打开同一个地址，网络图片都藏起来（加没加载出来看网速，不是排版），
# 核对两边状态一样（地址、条数、第一条、详情开没开），再各截一张、交给 比对.py 分区域算差别、出对比图。
#   实验/外壳验证/比对.sh [地址，默认 #/X] [名字，默认 system]
# 先用 拼应用.sh 编好、在后台打开 /tmp/himind-验证/HiMind验证.app（控制口 17863）；要比原生画的侧栏，打开时加 --sidebar system。截图和对比图放 /tmp/himind-shots/
set -eu
here=${0:A:h}
route=${1:-#/X}; name=${2:-system}
out=/tmp/himind-shots; mkdir -p $out
macui=${MACUI:?先写 MACUI=切窗口和截图用的命令行工具}
export AGENT_BROWSER_SESSION=himind-compare
url="file://$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1]))' "${here:h:h}/原型")/index.html$route"
app() { curl -s -X POST http://127.0.0.1:17863/eval -d "$(python3 -c 'import json, sys; print(json.dumps({"js": sys.argv[1]}))' "$1")"; }
hide='(() => { const s = document.createElement("style"); s.textContent = "img { visibility: hidden !important; }"; document.head.appendChild(s); return true; })()'
state='[location.hash, document.querySelector(".tb-list .tb-count").textContent, (document.querySelector(".list-scroll [data-id]") || {dataset: {}}).dataset.id, document.querySelector(".win").dataset.detail, document.querySelector(".win").dataset.scope].join(" | ")'

# 原型那边换到空白页再打开，保证真的重新加载（同一个地址只改 # 后面不会重新加载）
agent-browser open about:blank >/dev/null 2>&1
agent-browser set viewport 1440 900 2 >/dev/null 2>&1
app "location.hash = '$route'; location.reload(); true" >/dev/null
agent-browser open "$url" >/dev/null 2>&1
sleep 2
app "$hide" >/dev/null; agent-browser eval "$hide" >/dev/null 2>&1
sleep 3
a=$(app "$state" | tr -d '"'); b=$(agent-browser eval "$state" 2>/dev/null | tail -1 | tr -d '"')
print -r -- "原生：$a"; print -r -- "原型：$b"
[[ $a == $b ]] || { print "两边状态不一样，不比"; exit 1; }
$macui shot "HiMind验证" $out/原生-$name.png >/dev/null
agent-browser screenshot $out/原型-$name.png >/dev/null
$here/资料库/运行环境/venv/bin/python -I $here/比对.py $out/原型-$name.png $out/原生-$name.png $out/$name
