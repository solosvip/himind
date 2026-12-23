#!/bin/zsh
# 原型的自测检查：在后台浏览器（agent-browser，不占前台、不动鼠标键盘）里打开原型，逐个跑这个文件夹里的检查，
# 每条打印 ✓ 或 ✗ 和它防的问题；页面报了错也算 ✗。每个检查跑完截一张图放进 截图/（不进仓库）。
#   原型/检查/跑检查.sh              全部跑
#   原型/检查/跑检查.sh 侧栏 搜索     只跑名字里带这些字的
# 检查文件第一行可以写「// 地址：?没收过=文件#/X」指定从哪个地址开始，不写就从 #/X 开始；前三行可以写「// 视口：1280 900」指定真实窗口大小，不写还是 1440×900。有 ✗ 时退出码是 1。
set -u
here=${0:A:h}
url="file://$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1]))' "${here:h}")/index.html"
export AGENT_BROWSER_SESSION=${AGENT_BROWSER_SESSION:-himind-checks-new}
mkdir -p "$here/截图"
# 页面报错的记录只增不减（这一版 agent-browser 的 errors --clear 清不掉）：每个检查前记下已有几条，跑完只看新多出来的。
#   newerrs -1 打印现在有几条；newerrs N 打印第 N 条以后的报错内容（相同的只列一次）
newerrs() { agent-browser errors --json 2>/dev/null | python3 -c '
import json, sys
try: d = json.load(sys.stdin)["data"]["errors"]
except Exception: d = []
n = int(sys.argv[1])
print(len(d) if n < 0 else "；".join(dict.fromkeys(e.get("text", "") for e in d[n:])))' "$1"; }
total=0 fail=0
for f in "$here"/*.js(N); do
  name=${f:t:r}
  [[ $name == 工具 ]] && continue
  if (( $# )); then hit=0; for k in "$@"; do [[ $name == *$k* ]] && hit=1; done; (( hit )) || continue; fi
  start=$(sed -n '1s#^// 地址：##p' "$f")
  view=$(sed -n '1,3s#^// 视口：\([0-9][0-9]*\) \([0-9][0-9]*\)$#\1 \2#p' "$f")
  agent-browser open about:blank >/dev/null 2>&1
  if [[ -n $view ]]; then agent-browser set viewport ${=view} >/dev/null 2>&1
  else agent-browser set viewport 1440 900 >/dev/null 2>&1; fi
  n0=$(newerrs -1)
  agent-browser open "$url${start:-#/X}" >/dev/null 2>&1
  sleep 2
  # 检查在页面里自己跑，跑完把结果放进 window.__检查结果；这边每秒问一次（后台浏览器一次最多等 30 秒，长的检查等不完）
  agent-browser eval "$(cat "$here/工具.js")
window.__检查结果 = undefined;
Promise.resolve(
$(cat "$f")
).then(v => { window.__检查结果 = v; }, e => { window.__检查结果 = '✗ 检查本身没跑完：' + (e && e.stack || e); });
0" >/dev/null 2>&1
  raw=null
  for i in {1..240}; do
    sleep 1
    raw=$(agent-browser eval 'window.__检查结果 === undefined ? null : window.__检查结果' 2>&1)
    [[ $raw != null ]] && break
  done
  text=$(print -r -- "$raw" | python3 -c '
import json, sys
s = sys.stdin.read().strip()
if s == "null": print("✗ 检查本身没跑完：等了 4 分钟还没跑完"); sys.exit()
try: print(json.loads(s))
except Exception: print("✗ 检查本身没跑完：" + s[:400])')
  errs=$(newerrs $n0)
  [[ -n $errs ]] && text+=$'\n'"✗ 页面没有报错（实际：${errs[1,300]}）"
  print -r -- "== $name"; print -r -- "$text"
  agent-browser screenshot "$here/截图/$name.png" >/dev/null 2>&1
  total=$(( total + $(print -r -- "$text" | grep -c '^[✓✗]') ))
  fail=$(( fail + $(print -r -- "$text" | grep -c '^✗') ))
done
print; print "共 $total 条，✗ $fail 条"
(( fail == 0 ))
