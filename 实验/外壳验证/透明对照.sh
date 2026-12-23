#!/bin/zsh
# 透明网页叠在原生玻璃上（推特这条线第 1 张票）：同一组画面，原生窗口（三层系统玻璃）和浏览器里的新原型各截一张，
# 左右拼成一张给人看（并排.py）。原生的玻璃透的是真桌面、新原型透的是它自己编的桌面，只能看样子，不逐像素比。
#   实验/外壳验证/透明对照.sh 后台|前台 [画面名字…，默认全部]
# 先编好、在后台打开（控制口 17863）：
#   实验/外壳验证/拼应用.sh 新原型
#   open -g /tmp/himind-验证/HiMind验证.app --args --background --layers native
# 「前台」会把原生窗口切到最前面，截完切回原来的应用：占前台，先通知别的 AI。截图和拼图在 /tmp/himind-shots/透明/
set -eu
here=${0:A:h}
mode=${1:?写 后台 或 前台}; shift
out=/tmp/himind-shots/透明; mkdir -p $out
macui=${MACUI:?先写 MACUI=切窗口和截图用的命令行工具}
py=$here/资料库/运行环境/venv/bin/python
export AGENT_BROWSER_SESSION=himind-transparent
app() { curl -s -X POST http://127.0.0.1:17863/eval -d "$(python3 -c 'import json, sys; print(json.dumps({"js": sys.argv[1]}))' "$1")"; }
resize() { curl -s -X POST http://127.0.0.1:17863/resize -d "{\"w\": $1, \"h\": $2}" >/dev/null; }
q=$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe="="))' "窗口=$mode")
url="file://$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1]))' "${here:h:h}/新原型")/index.html?$q#/X?d=t01"

# 画面：名字|宽|高|换纸的脚本（两边网页里跑同一段）
states=(
  '米灰|1440|900|PAPER.setAlpha("米灰", 100); PAPER.choose("米灰")'
  '米灰一半|1440|900|PAPER.setAlpha("米灰", 50); PAPER.choose("米灰")'
  '淡蓝|1440|900|PAPER.choose("淡蓝")'
  '透明|1440|900|PAPER.choose("透明")'
  '透明盖详情|1000|800|PAPER.choose("透明")'
  '米灰盖详情|1000|800|PAPER.setAlpha("米灰", 100); PAPER.choose("米灰")'
)

# 两边都回到 X 列表、打开第一条
app "location.hash = '#/X?d=t01'; location.reload(); true" >/dev/null
agent-browser open about:blank >/dev/null 2>&1
agent-browser open "$url" >/dev/null 2>&1
sleep 3

prev=""
if [[ $mode == 前台 ]]; then
  prev=$($macui front | sed 's/  pid=.*//')
  osascript -e 'tell application id "local.himind.shellcheck" to activate'
  sleep 1
fi

for s in $states; do
  parts=("${(@s:|:)s}"); name=$parts[1]; w=$parts[2]; h=$parts[3]; js=$parts[4]
  (( $# )) && (( ! ${@[(Ie)$name]} )) && continue
  resize $w $h
  agent-browser set viewport $w $h 2 >/dev/null 2>&1
  app "$js; true" >/dev/null; agent-browser eval "$js; true" >/dev/null 2>&1
  sleep 1.5
  $macui shot "HiMind验证" $out/原生-$name-$mode.png >/dev/null
  agent-browser screenshot $out/原型-$name-$mode.png >/dev/null
  $py -I $here/并排.py $out/原生-$name-$mode.png $out/原型-$name-$mode.png $out/并排-$name-$mode.png "$name · 窗口在$mode"
done
resize 1440 900

[[ -n $prev ]] && osascript -e "tell application \"$prev\" to activate"
ls $out/并排-*-$mode.png
