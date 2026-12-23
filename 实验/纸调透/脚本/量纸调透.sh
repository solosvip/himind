#!/bin/zsh
# 推特这条线第 23 张：纸调透以后，纸上的灰色小字、选中的灰块在真窗口里还看不看得清。
# 打一个检查版 himind（临时资料库、编的推文、空着的端口，碰不到用户的 himind），每种纸调到最透（2026-11-24 第一回量时是 30%，量完改成 75%），
# 窗口在前台时后面垫白、黑、彩色块、系统壁纸四种背景各截一张（截屏幕上窗口那一块，透出来的就是真样子）；
# 窗口在后台时玻璃换成不透的灰，单截窗口一张。每张同时记下窗口里每段灰字的位置，交给 算对比度.py 算。
# 要占前台（切窗口、垫背景）：跑之前先问用户；跑完前台和鼠标还给用户（macui fg restore）。
# 用法：zsh 量纸调透.sh   （截图和数写进 ../结果/<时间>/）
set -euo pipefail
here=${0:A:h}
exp=${here:h}
root=${exp:h:h}
macui=${MACUI:?先写 MACUI=切窗口和截图用的命令行工具}
out=$exp/结果/$(date +%m%d-%H%M)
mkdir -p $out
work=$(mktemp -d /tmp/himind-paper.XXXXXX)
library=$work/资料库
free_port() { python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])'; }
agent_port=$(free_port)
control_port=$(free_port)
until [[ $control_port != $agent_port ]]; do control_port=$(free_port); done
name="himind 检查版"

agent_pid="" shell_pid="" control_pid="" backdrop_pid="" took_front=""
cleanup() {
  exec 3>&- 2>/dev/null || true
  for pid in $backdrop_pid $shell_pid $agent_pid $control_pid; do kill $pid 2>/dev/null || true; done
  [[ -n $took_front ]] && $macui fg restore >/dev/null 2>&1 || true
  defaults delete com.suxingxing.himind.check >/dev/null 2>&1 || true
  rm -rf -- $work
}
trap cleanup EXIT INT TERM

ev() {
  local code
  code=$(curl -s --max-time 40 -o $work/ev.txt -w '%{http_code}' -X POST --data-binary "$1" "http://127.0.0.1:$control_port/eval") || code=000
  cat $work/ev.txt 2>/dev/null
  [[ $code == 200 ]]
}
wait_for() {
  for _ in {1..200}; do [[ $(ev "($2) === true" 2>/dev/null) == true ]] && { print -r -- "· $1"; return 0; }; sleep 0.1; done
  print -r -- "✗ 等不到：$1（$(ev "$2" 2>&1)）"; return 1
}
# 经本地接口存一条编的推文：编号 作者 正文
save() {
  python3 - "$@" <<'PY' | curl -s -o /dev/null -X POST -H 'Content-Type: application/json' --data-binary @- "http://127.0.0.1:$agent_port/v1/collect"
import json, sys
tid, handle, text = sys.argv[1:4]
user = {"__typename": "User", "rest_id": "u-" + handle, "core": {"screen_name": handle, "name": handle}}
legacy = {"id_str": tid, "user_id_str": "u-" + handle, "conversation_id_str": tid, "full_text": text,
          "favorite_count": 12, "retweet_count": 3, "reply_count": 2, "created_at": "Thu Oct 22 08:00:00 +0000 2026"}
tweet = {"__typename": "Tweet", "rest_id": tid, "core": {"user_results": {"result": user}}, "legacy": legacy}
print(json.dumps({"version": 1, "source": "x", "action": "save", "page_url": "https://x.com/home",
                  "root": {"kind": "tweet", "id": tid, "url": f"https://x.com/i/status/{tid}"}, "conversation_id": tid,
                  "tweets": [tweet], "captured_at": "2026-11-10T01:00:00Z"}, ensure_ascii=False))
PY
}

app=$(zsh $root/工具/打包应用.sh 检查版 $work 2>$work/打包.log | tail -1) || { print -r -- "✗ 检查版没打出来"; tail -20 $work/打包.log; exit 1; }
print -r -- "· 打出检查版：$app"
swiftc -O -o $work/背景 $here/背景窗口.swift
# 彩色块：ffmpeg 自带的测试图，铺满一屏那么大
ffmpeg -y -loglevel error -f lavfi -i testsrc2=size=1728x1117 -frames:v 1 $work/彩色块.png
swiftc -O -o $work/窗口位置 $here/窗口位置.swift

"$app/Contents/MacOS/Agent" --library $library --port $agent_port --offline >$work/后台.log 2>&1 &
agent_pid=$!
for _ in {1..50}; do curl -s --max-time 1 -o /dev/null "http://127.0.0.1:$agent_port/" && break; sleep 0.1; done
for i in {1..14}; do
  save 80$i "writer_$i" "第 $i 条编的推文：早上起来先看一眼收藏，又多了几条没来得及看的内容。存下来的东西多了，找的时候只记得大概说过什么。"
done
python3 $root/工具/全链路检查/检查口.py $control_port >$work/检查口.log 2>&1 &
control_pid=$!
"$app/Contents/MacOS/Shell" --agent-port $agent_port --background --check-control $control_port >$work/外框.log 2>&1 &
shell_pid=$!
wait_for "窗口里列出了编的推文" "document.querySelectorAll('.item-row').length >= 10"
$macui move "$name" --to 140,90 --size 1280x800 >/dev/null

# 换纸：设置 → 外观 → 点这种纸、拉到这个不透明度 → 返回；再点开第 2 条看详情（详情里也有灰字）
set_paper() {
  local paper=$1 alpha=$2
  ev "document.querySelector('[data-foot=settings]').click(); true" >/dev/null
  wait_for "打开设置" "!!document.querySelector('.sb [data-tab=\"外观\"]')"
  ev "document.querySelector('.sb [data-tab=\"外观\"]').click(); true" >/dev/null
  wait_for "到外观" "!!document.querySelector('.set-paper[data-paper=$paper]:enabled')"
  ev "document.querySelector('.set-paper[data-paper=$paper]').click(); true" >/dev/null
  wait_for "选上 $paper" "document.querySelector('.set-paper[data-paper=$paper]')?.getAttribute('aria-checked') === 'true'"
  ev "(() => { const s = document.querySelector('[data-group=\"不透明度\"] .slider-input'); Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(s, '$alpha'); s.dispatchEvent(new Event('input', { bubbles: true })); s.dispatchEvent(new Event('change', { bubbles: true })); return true; })()" >/dev/null
  wait_for "拉到 $alpha%" "document.querySelector('[data-row=\"不透明度\"] .set-num')?.textContent === '$alpha%'"
  ev "document.querySelector('[data-leave]').click(); true" >/dev/null
  wait_for "回到列表" "document.querySelectorAll('.item-row').length >= 10"
  ev "document.querySelectorAll('.item-row')[1].click(); true" >/dev/null
  wait_for "详情打开" "!!document.querySelector('.tweet-detail-author')"
  sleep 1
}
# 窗口里每段灰字的位置、字号，选中那一行和它下面一行的位置。灰字的颜色在 .stage 里取：窗口里纸上的字都用 c-text-2-glass，
# .stage 把 c-text-2 也换成了它；在 .win 上取到的是窗口外面那一档（第一回量时在这里取错，纸拉满那组一段灰字都没找到）
measure() {
  ev "(() => {
    const win = document.querySelector('.win');
    const probe = document.createElement('span'); probe.style.color = 'var(--c-text-2)'; (document.querySelector('.stage') ?? win).appendChild(probe);
    const gray = getComputedStyle(probe).color; probe.remove();
    const box = (el) => { const r = el.getBoundingClientRect(); return { x: r.left, y: r.top, w: r.width, h: r.height }; };
    const texts = [];
    for (const el of win.querySelectorAll('*')) {
      if (getComputedStyle(el).color !== gray) continue;
      if (![...el.childNodes].some((n) => n.nodeType === 3 && n.textContent.trim())) continue;
      const r = el.getBoundingClientRect();
      if (r.width < 4 || r.height < 6 || r.top < 0 || r.left < 0 || r.bottom > innerHeight || r.right > innerWidth) continue;
      const hit = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2);
      if (!hit || !(el === hit || el.contains(hit))) continue;
      texts.push({ text: el.textContent.trim().slice(0, 24), size: getComputedStyle(el).fontSize, ...box(el) });
    }
    const sel = document.querySelector('.item-row[aria-selected=true]') ?? document.querySelector('.item-row');
    const rows = [...document.querySelectorAll('.item-row')];
    const next = rows[rows.indexOf(sel) + 1];
    return JSON.stringify({ gray, w: innerWidth, h: innerHeight, see: win.hasAttribute('data-paper-see'), texts, selected: sel && box(sel), unselected: next && box(next) });
  })()" > $out/$1.json
}

# —— 下面占前台：垫背景、切窗口
mkfifo $work/背景.in
$work/背景 < $work/背景.in > $work/背景.log 2>&1 &
backdrop_pid=$!
exec 3>$work/背景.in
sleep 1
took_front=1
backdrop() { print -u3 -r -- "$1"; sleep 1.5; }
front_shot() {
  $macui fg activate 背景 --user-ok >/dev/null
  $macui fg activate "$name" --user-ok >/dev/null
  sleep 1
  read wid x y w h <<< "$($work/窗口位置 $shell_pid)"
  for bg in "白:color 1 1 1" "黑:color 0 0 0" "彩色块:image $work/彩色块.png" "壁纸:image /System/Library/Desktop Pictures/iMac Blue.heic"; do
    backdrop "${bg#*:}"
    screencapture -x -R $x,$y,$w,$h "$out/$1-前台-${bg%%:*}.png"
  done
}
back_shot() {
  $macui fg activate 背景 --user-ok >/dev/null
  sleep 1.5
  read wid x y w h <<< "$($work/窗口位置 $shell_pid)"
  screencapture -x -o -l $wid "$out/$1-后台.png"
}
for spec in white:100 white:75 mi:75; do
  paper=${spec%%:*} alpha=${spec#*:}
  set_paper $paper $alpha
  measure "$paper-$alpha"
  front_shot "$paper-$alpha"
  back_shot "$paper-$alpha"
  print -r -- "✓ $paper $alpha%：前台四种背景、后台各截好"
done
$macui fg restore >/dev/null
took_front=""
print -r -- "截图和数在：$out"
