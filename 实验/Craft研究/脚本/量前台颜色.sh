#!/bin/zsh
# 推特这条线第 24 张：照 Craft 校 DESIGN.md 的数值，量 Craft 在前台时的样子（单独截窗口拍到的是后台的平灰，所以截屏幕上窗口那一块）。
# 先截平时的样子，再按坐标把鼠标停在几处上截悬停的样子（侧栏的行、按钮和它的悬停说明……），最后切到后台单截一张窗口。
# 不垫背景：Craft 的窗口底只跟着桌面壁纸变色，挡在它后面的窗口透不上来（2026-11-26 后面垫纯黑，底色一点没变），
# 所以量不出透多少；要比的是叠在底上的东西（字、图标、灰块、细线、白按钮），用 读颜色.py 读「压了多深的黑」。
# 只看、只截图、只把鼠标停上去，不点、不打字，不改 Craft 里的东西；截到的是用户自己的文档，留在本机 ../结果/。
# 要占前台（切窗口、挪鼠标）：跑之前先问用户；跑完前台和鼠标还给用户（macui fg restore）。
# Craft 窗口要在主屏上（截图才是 2 倍）：跑之前用 macui move Craft --to 33,38 --size 1661x1060 挪过来，跑完挪回原处。
# 用法：zsh 量前台颜色.sh [名字=x,y …]   x,y 是要悬停的地方离窗口左上角多少点（Craft 读不出可点的元素，只能按坐标）
set -euo pipefail
here=${0:A:h}
exp=${here:h}
paper=${exp:h}/纸调透/脚本
macui=${MACUI:?先写 MACUI=切窗口和截图用的命令行工具}
out=$exp/结果/前台-$(date +%m%d-%H%M)
mkdir -p $out
work=$(mktemp -d /tmp/himind-craft.XXXXXX)
took_front=""
cleanup() {
  [[ -n $took_front ]] && $macui fg restore >/dev/null 2>&1 || true
  rm -rf -- $work
}
trap cleanup EXIT INT TERM

swiftc -O -o $work/窗口位置 $paper/窗口位置.swift
swiftc -O -o $work/鼠标 $here/鼠标.swift
craft=$(pgrep -x Craft | head -1) || { print -r -- "✗ Craft 没开：先打开它再跑"; exit 1; }

took_front=1
$macui fg activate Craft --user-ok >/dev/null
sleep 1.5
# 截屏幕上 Craft 窗口那一块
shot() {
  read wid x y w h <<< "$($work/窗口位置 $craft)"
  screencapture -x -R $x,$y,$w,$h "$out/$1.png"
}
shot 平时
for target in "$@"; do
  read wid x y w h <<< "$($work/窗口位置 $craft)"
  px=${${target#*=}%,*} py=${target##*,}
  $work/鼠标 $((x + px)) $((y + py))
  sleep 1.5   # 悬停说明大约 1 秒出来
  shot "悬停-${target%%=*}"
done
# 后台：把前台还给原来的程序，Craft 退到后面，单截窗口（系统换成不透的平灰）
$macui fg restore >/dev/null
took_front=""
sleep 1.5
read wid x y w h <<< "$($work/窗口位置 $craft)"
screencapture -x -o -l $wid "$out/后台.png"
print -r -- "截图在：$out"
