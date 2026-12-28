# 全链路检查共用的小工具：跑检查.sh 拼进来（source），每一段都能用。
# 在窗口的网页里算一个式子，打出结果（JSON 文本）；外框没交回、算出错时返回 1
toasts_stay=$(<$here/提示条.js)
zmodload zsh/zselect
# ev 式子 [问哪儿] [最多等几秒]：后两样不写就是算一回（eval）、40 秒，expect 用 until（算到成立为止，检查口.py）
ev() {
  local code said=$1
  [[ $1 == himind:* ]] || said="$toasts_stay"$'\n'"$1"  # himind: 开头的是交给检查口的，不是网页里算的
  : >$work/ev.txt  # 没连上时 curl 不写这个文件：不清掉就把上一回的结果当成这回的印出来
  code=$(curl -s --max-time ${3:-40} -o $work/ev.txt -w '%{http_code}' -X POST --data-binary "$said" "http://127.0.0.1:$control_port/${2:-eval}") || code=000
  print -rn -- "$(<$work/ev.txt)"
  [[ $code == 200 ]] || { ev_failed="回 $code：$(head -c 300 $work/ev.txt 2>/dev/null)"; return 1; }
  ev_failed=""
}
check() {
  local name=$1 expression=$2 output
  output=$(ev "$expression" 2>&1) || { print -r -- "✗ $name：$output"; return 1; }
  [[ $output == true ]] || { print -r -- "✗ $name：实际 $output"; return 1; }
  print -r -- "✓ $name"
}
# 时间花在哪：等窗口变成那样几秒（expect）、等别的几秒（sleep），每段完了印一回（跑检查.sh 的 ⏱），剩下的是真在干活。
# 一步等了半秒以上的写在它后面：想缩短就从这几步看起
e2e_waited=0 e2e_slept=0
# 等用 zsh 自带的，不另开程序：一秒看十回、几串一起等时，开程序比等还费处理器。到点了它回 1，不是出错
nap() { local ticks; printf -v ticks '%.0f' $(( $1 * 100 )); zselect -t $ticks || true; }
sleep() { e2e_slept=$(( e2e_slept + $1 )); nap $1; }
# 等到条件成立（隔 0.1 秒看一回，最多 200 回，检查口.py 数着）；还不成立就和 check 一样报出实际值。检查口刚开、还没听上时再问
expect() {
  local from=$EPOCHREALTIME took note=""
  for _ in {1..50}; do
    ev "($2) === true" "until?times=200" 240 >/dev/null 2>&1 && break
    [[ $ev_failed == "回 000"* ]] || break
    nap 0.1
  done
  took=$(( EPOCHREALTIME - from ))
  e2e_waited=$(( e2e_waited + took ))
  if (( took >= 0.5 )); then printf -v note '（等了 %.1f 秒）' $took; fi
  check "$1$note" "$2"
}
# 窗口开好了没有：网页是从应用里带的那份打开的，接的是真外框（Linux 上换一种问法，Linux上.sh）
window_opened="location.href.startsWith('himind://app/') && !!window.webkit?.messageHandlers?.himind && !window.__fakeShell"
window_photo() { :; }  # 没过时拍网页一张：只有 Linux 上拍（Linux上.sh）
# 给真窗口拍一张照留给人看（看起来怎样自动测不了），检查过了也不删。GitHub 的机器上没人看，不拍；
# 这台机器不让截窗口（没给录屏权限）就说一声跳过，不算没过
keep_photo() {
  [[ ${GITHUB_ACTIONS-} != true ]] || return 0
  local id
  mkdir -p $shots
  id=$(swift $here/窗口编号.swift $shell_pid 2>/dev/null || true)
  sleep 0.6  # 等出场动画走完
  if [[ -n $id ]] && screencapture -x -o -l $id $shots/$1.png 2>/dev/null && [[ -s $shots/$1.png ]]; then
    print -r -- "· 拍照：$shots/$1.png"
  else
    print -r -- "· $1 没拍成照，跳过"
  fi
}
# 窗口里看得见的、高按比例定的块，高都对得上比例（式子和为什么见 比例.js）
ratios_ok=$(<$here/比例.js)

# 要它一启动就照规矩退出（退出码 2、说清楚为什么）；5 秒还开着就是没拦住，关掉它
exits_at_once() {
  local name=$1 reason=$2; shift 2
  "$@" >$work/拒绝.log 2>&1 &
  local pid=$! code=0
  for _ in {1..50}; do kill -0 $pid 2>/dev/null || break; sleep 0.1; done
  if kill -0 $pid 2>/dev/null; then stop $pid; print -r -- "✗ $name：没拦住，开起来了"; return 1; fi
  wait $pid || code=$?
  [[ $code == 2 ]] && grep -q "$reason" $work/拒绝.log || { print -r -- "✗ $name：没照规矩退出（$code）：$(cat $work/拒绝.log)"; return 1; }
}
# 后台的 Telegram 机器人一直连本机的假 Telegram（第 26 张工单），绝不连真的；备份到服务器时不开 ssh，用系统自带的 sftp-server 当服务器（第 28 张）
# 卡住.sh 用的：让资料库卡住的接口；采「各条线停在哪」最多等 60 秒（平时 10 秒，虚拟机里几路一起跑时偶发采不完，待定 130）
stall_flags=(--stall-switch --sample-limit 180)
# 没开起来、日志又是空的时候，说它停在哪；硬盘还有多少没写完，读程序也要等它（Linux 上多说几样，Linux上.sh）
agent_stuck() { ps -o stat=,command= -p $agent_pid || print -r -- "进程已经没了"; }
disk_backlog() { :; }
# 回话的是不是刚开的那个后台：它自己说的进程号对得上才算。光看端口上有人回话不行：别的服务占着这个号时也有人回
agent_answers() { [[ $(curl -s --max-time 1 "http://127.0.0.1:$agent_port/v1/agent/status") == *\"pid\":${agent_pid}[,}]* ]]; }
agent_stranger=""  # 没开起来时，这个端口上回话的是别人的话，它回了什么
start_agent() {
  "$app/Contents/MacOS/Agent" --library $library --port $agent_port --offline $stall_flags \
    --telegram http://127.0.0.1:$tg_port --sftp-command /usr/libexec/sftp-server >>$work/后台.log 2>&1 &
  agent_pid=$! agent_since=$EPOCHREALTIME
  for _ in {1..50}; do agent_answers && return; sleep 0.1; done
  agent_stranger=$(curl -s -i --max-time 1 "http://127.0.0.1:$agent_port/v1/agent/status" | head -c 200) || true
  [[ $agent_stranger != *\"pid\":${agent_pid}[,}]* ]] || agent_stranger=""  # 是它自己，只是起得慢：照样算没起来，不当成别人占着
  print -r -- "✗ 后台 5 秒内没开起来：$(agent_stuck)${agent_stranger:+；$agent_port 这个端口上回话的是：$agent_stranger}"; cat $work/后台.log; return 1
}
# 经本地接口存一条推文（照插件发的第 2 版的样子，内容是编的；转文字.sh 照第 1 版发，旧插件那条路也在真窗口里走）：编号 作者 正文 [配图地址 [动图地址]]
save() {
  local code
  code=$(python3 - "$@" <<'PY' | curl -s -o $work/存.txt -w '%{http_code}' -X POST -H 'Content-Type: application/json' \
      --data-binary @- "http://127.0.0.1:$agent_port/v1/collect"
import json, sys
tid, handle, text = sys.argv[1:4]
media = sys.argv[4:6]
lang = __import__("os").environ.get("TWEET_LANG")
user = {"__typename": "User", "rest_id": "u-" + handle, "core": {"screen_name": handle, "name": handle}}
legacy = {"id_str": tid, "user_id_str": "u-" + handle, "conversation_id_str": tid, "full_text": text,
          "favorite_count": 1, "created_at": "Thu Oct 22 08:00:00 +0000 2026"}
if lang:
    legacy["lang"] = lang
if media:
    photo, *clips = media
    legacy["extended_entities"] = {"media": [
        {"type": "photo", "media_url_https": photo, "original_info": {"width": 600, "height": 400}},
        *({"type": "animated_gif", "original_info": {"width": 64, "height": 48},
           "video_info": {"variants": [{"content_type": "video/mp4", "url": clip}]}} for clip in clips)]}
tweet = {"__typename": "Tweet", "rest_id": tid, "core": {"user_results": {"result": user}}, "legacy": legacy}
print(json.dumps({"version": 2, "source": "x", "action": "save", "page_url": "https://x.com/home",
                  "root": {"kind": "tweet", "id": tid, "url": f"https://x.com/i/status/{tid}"},
                  "raw": {"conversation_id": tid, "tweets": [tweet]}, "captured_at": "2026-11-10T01:00:00Z"}, ensure_ascii=False))
PY
  )
  [[ $code == 200 ]] || { print -r -- "✗ 经本地接口存 $1 没存上（$code）：$(cat $work/存.txt)"; return 1; }
}

# —— 几段都用的式子：列表的行、一行是谁、后台没开的那句话、详情里第几张图、按键、标了星的有几行
rows="[...document.querySelectorAll('.item-row')]"
author="(row) => row?.querySelector('.item-row-name')?.title"
offline="document.querySelector('[role=status]')?.textContent.includes('无法连接后台') === true"
cell="(n) => document.querySelectorAll('.tweet-detail > .tw-media .tw-media-cell')[n]"
# 按键：press 是连着 ⌘ 的，key 是单按的
press="(code, key) => window.dispatchEvent(new KeyboardEvent('keydown', { code, key, metaKey: true, bubbles: true, cancelable: true }))"
key="(code, key) => window.dispatchEvent(new KeyboardEvent('keydown', { code, key, bubbles: true, cancelable: true }))"
starred="$rows.filter((row) => row.querySelector('[data-act=star]')?.getAttribute('aria-pressed') === 'true').length"
# 剪贴板：跑一句 AppKit；详情里的「复制路径给 AI」
pasteboard() { osascript -l JavaScript -e "ObjC.import('AppKit'); $1" 2>/dev/null; }
copy_button="document.querySelector('.detail-pane .detail-body:not(.detail-ghost) [data-act=copy]')"
# 往网页的一个输入框里打字（选择器、字），后面几段共用
type_into='(selector, value) => {
  const box = document.querySelector(selector);
  Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value").set.call(box, value);
  box.dispatchEvent(new Event("input", { bubbles: true }));
}'

# —— 本机的假 AI 服务（假AI服务.py）：用到它的那一串自己开，开过了不再开
fake_ai() {
  [[ -z $ai_pid ]] || return 0
  ai_port=$(free_port)
  python3 $here/假AI服务.py $ai_port $work/AI.log >$work/AI服务.log 2>&1 &
  ai_pid=$!
  for _ in {1..50}; do curl -s --max-time 1 -o /dev/null -X POST "http://127.0.0.1:$ai_port/" && break; sleep 0.1; done
}
# 设置的「模型」页，和那一页「接口模型」一组
open_ai() {
  ev "document.querySelector('[data-foot=settings]').click(); true" >/dev/null
  expect "打开设置" "!!document.querySelector('.sb [data-tab=\"模型\"]')"
  ev "document.querySelector('.sb [data-tab=\"模型\"]').click(); true" >/dev/null
  expect "到「模型」：读到后台记着的，「添加接口模型」能点了" "!!document.querySelector('.settings .set-add:enabled')"
}
ai_group='.settings [data-group="接口模型"]'  # 同一页下面「本地模型」两行也带 data-model，只认这一组的
