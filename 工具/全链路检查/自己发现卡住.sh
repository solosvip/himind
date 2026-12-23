# 全链路检查的一段：后台自己发现卡住（待定 33，docs/adr/0013）。跑检查.sh 拼进来跑（source），用它的 free_port、$app、$work、$stall_flags。
# 另开一个后台（自己的临时资料库、空端口），叫它的资料库卡住，后台 3 秒（平时 60 秒）没等到回话就自己记下、退出（退出码 3）。
# 它和窗口不相干，要等二三十秒：这里只开个头，放到后面自己走，别的段照样往下查；过没过由 自己发现卡住了没.sh 在这一串最后看。
# 下面几样 卡住.sh 也用。叫资料库卡住的接口只有后台带 --stall-switch 时才有（$stall_flags），正式版带了就退出。
# 两段都看资料库的 数据库/后台自动重启.jsonl 记了这一笔、缓存/后台卡住/ 里有各条线停在哪的那份。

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
