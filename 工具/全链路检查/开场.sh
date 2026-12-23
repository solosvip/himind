# 全链路检查每一串的开头：跑检查.sh 拼进来（source）。拿备好的检查版（准备.sh），开后台、先存一条、开窗口；这之后窗口停在 X 列表，只有 @e2e_first 一条。
if [[ -z $ready ]]; then
  ready=$work/备好的
  mkdir $ready
  zsh $here/准备.sh $ready
fi
app="$work/himind 检查版.app"
if [[ $OSTYPE == darwin* ]]; then cp -cR "$ready/${app:t}" $app; else cp -R "$ready/${app:t}" $app; fi  # -c：不真拷一遍，只有苹果的认
cp -R $ready/图 $work/图

# 图、动图、视频由本机的小网页服务给（后台 --offline 只连本机）
media_port=$(free_port)
python3 -m http.server --bind 127.0.0.1 --directory $work/图 $media_port >$work/图.log 2>&1 &
media_pid=$!
for _ in {1..50}; do curl -s --max-time 1 -o /dev/null "http://127.0.0.1:$media_port/photo.jpg" && break; sleep 0.1; done
python3 $here/假Telegram服务.py $tg_port $work/Telegram.log >$work/Telegram服务.log 2>&1 &
tg_pid=$!
for _ in {1..50}; do curl -s --max-time 1 -o /dev/null -X POST "http://127.0.0.1:$tg_port/" && break; sleep 0.1; done
if ! start_agent; then
  [[ -n $agent_stranger ]] || exit 1
  print -r -- "⚠ 挑好的端口被别人占走了，后台换一个再开"
  stop "$agent_pid"
  agent_port=$(free_port)
  start_agent
fi
printf '· 后台头一回起来用了 %.1f 秒%s\n' $(( EPOCHREALTIME - agent_since )) "$(disk_backlog)"
# 媒体下载第 01 张：新的资料库默认不下图。下面看详情、动图、看大图的几段要图在资料库里，先经本地接口打开；关着的样子在最后一段看
code=$(curl -s -o $work/设置.json -w '%{http_code}' -X PUT -H 'Content-Type: application/json' \
  --data '{"media_download":{"enabled":true,"images":["x"],"videos":["x"]}}' "http://127.0.0.1:$agent_port/v1/settings")
[[ $code == 200 ]] || { print -r -- "✗ 没能打开「下载媒体」（$code）：$(cat $work/设置.json)"; exit 1; }
save 9001 e2e_first "全链路检查：窗口开之前存的"
python3 $here/检查口.py $control_port >$work/检查口.log 2>&1 &
control_pid=$!
"$app/Contents/MacOS/Shell" --agent-port $agent_port --background --check-control $control_port \
  --save-to $work/存的图 --pick-folder $work/备份盘 --pulse 5 >$work/外框.log 2>&1 &
shell_pid=$!
expect "检查版 himind 的窗口开好了，网页从应用里带的那份打开，接的是真外框" $window_opened
expect "窗口开之前后台已存的那条列出来了：作者、正文" \
  "$rows.length === 1 && ($author)(${rows}[0]) === '@e2e_first' && ${rows}[0].querySelector('.item-row-lead').textContent === '全链路检查：窗口开之前存的'"
check "后台在的时候没有「后台没开」的提示" "!document.querySelector('[role=status]')"
