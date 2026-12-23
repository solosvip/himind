# 全链路检查的一段：后台卡住（待定 33，docs/adr/0013）。跑检查.sh 拼进来跑（source），接在「后台重启以后再存一条」后面，
# 用它的 ev、expect、stop、start_agent（和它记的 $agent_since）、free_port、$app、$work、$library、$agent_port、$agent_pid、$rows、$author、$stall_flags。
# 列表这时是 4 条，最上面 @e2e_fourth。
# 两层：
# - 后台自己盯着自己：另开一个后台（自己的临时资料库、空端口），叫它的资料库卡住，后台 3 秒（平时 60 秒）没等到回话就自己记下、退出（退出码 3）。
# - 窗口盯着：叫正在用的后台卡住，外框隔 5 秒问一回（--pulse 5），没回音就让网页说正在重新启动、给后台发信号；后台记下是窗口发现的再退出。
#   系统照 KeepAlive 再开（检查版没登记自启，这里替系统开），窗口自己接上。
# 叫资料库卡住的接口只有后台带 --stall-switch 时才有（start_agent 都带着），正式版带了就退出。
# 两回都看资料库的 数据库/后台自动重启.jsonl 记了这一笔、缓存/后台卡住/ 里有各条线停在哪的那份。每个 ✓ 后面写着它防什么问题。

# 叫后台的资料库卡住几秒（--stall-switch 才有）：端口 秒
stall() {
  local code
  code=$(curl -s -o $work/卡住.txt -w '%{http_code}' --data '' "http://127.0.0.1:$1/v1/agent/stall?seconds=$2")
  [[ $code == 200 ]] || { print -r -- "✗ 没能叫后台卡住（$code）：$(cat $work/卡住.txt)"; return 1; }
}
# 等后台自己退出（最多 240 秒：采样最多等 180 秒，见 $stall_flags），要它的退出码是 3（卡住了退出）：进程号 名字
exits_stalled() {
  local pid=$1 name=$2 code=0
  for _ in {1..2400}; do kill -0 $pid 2>/dev/null || break; sleep 0.1; done
  if kill -0 $pid 2>/dev/null; then print -r -- "✗ $name：240 秒还没退出"; return 1; fi
  wait $pid || code=$?
  [[ $code == 3 ]] || { print -r -- "✗ $name：退出码是 $code，不是卡住退出的 3"; return 1; }
}
# 资料库里最近一笔自动重启的记录：卡在哪是不是这个、各条线停在哪的那份在不在：资料库 卡在哪
restart_logged() {
  python3 - "$@" <<'PY'
import json, pathlib, sys
root, part = pathlib.Path(sys.argv[1]), sys.argv[2]
entry = json.loads((root / "数据库" / "后台自动重启.jsonl").read_text().splitlines()[-1])
sample = root / "缓存" / "后台卡住" / (entry.get("sample") or "没有")
if entry["part"] != part or not sample.is_file() or "Call graph" not in sample.read_text(errors="replace"):
    sys.exit(f"记录不对：{entry}，那份在不在：{sample.is_file()}")
PY
}

# —— 后台自己盯着自己（待定 33）：资料库 3 秒没回话（平时 60 秒，检查调短），后台自己记下、退出，等系统再开
# 它和下面窗口盯着的那一个不相干（各自的资料库、端口），放到后面自己走，两个一起等：最后再看它过没过
stalls_alone() {
  local port=$(free_port) pid
  "$app/Contents/MacOS/Agent" --library $work/卡住的资料库 --port $port --offline $stall_flags --stall-limit 3 >$work/卡住的后台.log 2>&1 &
  pid=$!
  trap "kill $pid 2>/dev/null; exit 143" TERM  # 别的段没过、收尾关它时，把这个后台一起带走
  for _ in {1..50}; do curl -s --max-time 1 -o /dev/null "http://127.0.0.1:$port/" && break; sleep 0.1; done
  { stall $port 60 && exits_stalled $pid "资料库卡住的后台" && restart_logged $work/卡住的资料库 资料库; } && return
  kill $pid 2>/dev/null
  print -r -- "那个后台的日志："; tail -5 $work/卡住的后台.log
  return 1
}
stalls_alone >$work/自己发现卡住.txt 2>&1 &
alone_pid=$!

# —— 后台卡住（待定 33）：进程还在、资料库占着不回话，推送那条连接照样挂着。窗口隔 5 秒问一回（--pulse 5），5 秒没回音就说正在重新启动、
# 给后台发信号；后台记下卡在哪再退出。系统照 KeepAlive 再开（检查版没登记自启，这里自己再开），窗口自己接上
# 窗口问到了后台才知道它的进程号。刚重开、还没问到就卡住的，信号送给了旧号、谁也收不到，要等后台自己那 60 秒
# （2026-12-23 上面那一层改成同时走以后撞上；himind 自己的这个缺口记在待定第 222 张）。这里查信号送得到的那一种：先等窗口问过一回
until (( EPOCHREALTIME - agent_since > 7 )); do sleep 0.2; done
stall $agent_port 120
expect "后台卡住不回话：窗口说正在重新启动，列表留着（防：2026-11-27 后台卡住时窗口一片空白、什么都不说）" "document.querySelector('.app-offline[data-restarting]')?.textContent.trim() === '后台没有响应，正在重新启动' && $rows.length === 4"
exits_stalled $agent_pid "窗口发了信号的后台" || { tail -5 $work/后台.log; exit 1; }
agent_pid=""
restart_logged $library 窗口发现没有响应 || { print -r -- "后台的日志："; tail -5 $work/后台.log; exit 1; }
print -r -- "✓ 窗口给卡住的后台发了信号：后台记下是窗口发现的、各条线停在哪，自己退出（防：卡住的后台一直占着，系统以为它好好的）"
expect "后台退出到再开起来那几秒：还说正在重新启动，不跳成「后台没开」" "!!document.querySelector('.app-offline[data-restarting]')"
start_agent
expect "后台再开起来：那一行自己消失，列表还是 4 条（防：后台重开了窗口还挂着提示、不再接上）" "!document.querySelector('[role=status]') && $rows.length === 4 && ($author)(${rows}[0]) === '@e2e_fourth'"

wait $alone_pid && code=0 || code=$?
alone_pid=""
(( code == 0 )) || { cat $work/自己发现卡住.txt; exit 1; }
print -r -- "✓ 后台的资料库卡住不回话：后台自己发现，记下卡在资料库、各条线停在哪，退出等系统再开（防：卡住了进程还在，系统不管，窗口一直空白）"
