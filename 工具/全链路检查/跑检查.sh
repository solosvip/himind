#!/bin/zsh
# 全链路检查（第 1 段第 05 张工单）：打一个检查版 himind，在它真的窗口里看：后台已存的列出来、经本地接口新存一条不刷新就出现、
# 后台没开时窗口有提示、后台起来后自己恢复；打开带图的一条，原图和动图从资料库经 himind:// 读出来、画得出、放得动（第 10 张工单）。
# 废纸篓（第 15 张工单）：⌘⌫ 移到废纸篓、⌘Z 撤回来，关掉后台再开还在废纸篓里；彻底删除了重启以后也没了。
# 多选（第 16 张工单）：⌘A 全选，按 S 几条一起标星落到后台，⌘Z 一下一起撤回。
# 复制路径给 AI（第 17 张工单）：点行上的「复制路径给 AI」，剪贴板里是那一条 内容.md 的完整路径，文件真的在临时资料库里；
# 检查版放进它自己那块剪贴板（名字是它的应用编号），用户的剪贴板不动（只看它变没变过，不读里面的东西）。
# 看大图（第 20 张工单）：点详情里的图放大来看，导出图片选 PNG、WebP，存进外框给的临时文件夹（--save-to，绝不放进用户的「下载」）：
# PNG 真的是 PNG、尺寸和资料库里那张原图一样，WebP 和资料库里那张一个字节不差。
# 导出（媒体下载第 04 张，导出.sh）：在详情的「更多」里导出成 HTML 网页，照设置导进「下载」（检查版是外框给的临时文件夹），图一个字节不差、收藏不变，后台浏览器直接打开排得出来、图片显示。
# 公众号（公众号这条线第 02、03 张，公众号.sh）：经本地接口存一篇公众号文章，侧栏出现「公众号」，列表一行是它，详情是原版，框从 himind://page 读出来、跟着原版一样高；
# 原版里有个样式表一直不回，等一阵照样画出来；换成大图卡片，封面的高正好照比例（苹果的内核里算错过）。
# 网页（网页这条线第 03 张，网页.sh）：存一篇网页再交一份整页打包，详情先是原版：样式、图从 himind://page 读出来，框跟着一样高、比详情宽的整个缩小；切到正文、切回来。
# 后台卡住（待定 33，卡住.sh）：后台自己发现资料库没回话，记下、退出；窗口开着时它先发现，说正在重新启动、叫后台记下再退出，再开起来窗口自己接上。
# 设置「外观」（第 37 张工单）：选米灰、拉到 80%（给真窗口拍一张照，留给人看玻璃透出来的样子，第 38 张工单），后台记下；后台重启、窗口重新载入（网页里记的那份清掉）还是米灰 80%。
# 设置「快捷键」（待定第 40 张）：把标星改成 G，后台记下；后台重启、窗口重新载入还是 G。
# AI 模型（第 22 张工单）：加一个指向本机假 AI 服务（假AI服务.py）的模型，测试通；密钥进了钥匙串（检查版自己那一组）、资料库里搜不到；
# 后台重启以后还在、还能测通（后台从钥匙串拿出密钥带上）；删掉以后钥匙串里那一条也没了。
# 翻译（第 23 张工单）：存一条英文推文，在详情里点「翻译」，后台用分给外文翻译的那个模型（本机的假 AI 服务）翻成中文；
# 内容.md 末尾多了「译文」一节，列表那一行换成译文、标「译」。视频转文字（视频转文字第 01 张，转文字.sh）：设置里填本机假服务，详情里点「转写」，内容.md 多「视频文字」；这一条的视频先在列表里原地放、详情里也是自己的播放器（待定第 26 张）。
# Telegram 机器人（第 26 张工单）：后台连本机的假 Telegram（假Telegram服务.py）；设置里贴口令连上，口令进钥匙串、资料库里搜不到；
# 认下第一个发话的账号，它发的 X 链接（上不了网，拿不全）进收件箱、机器人回「暂时拿不全」，别的账号发的不理；后台重启接着收；断开以后钥匙串里那一条也没了。
# 手机收集（第 25 张工单，手机收件箱.sh）：在设置里打开「从 iPhone 收」，放进 X、公众号、小红书、抖音、Reddit、YouTube、普通网页的链接各一条（检查版不看提醒事项，看临时文件夹）：
# 收下就删掉；X 那条（检查上不了网，拿不全）、公众号的、小红书的、抖音的、Reddit 的、YouTube 的、普通网页的进侧栏的收件箱、不进列表。
# 备份（第 27 张工单，备份.sh）：设密码、加一个临时文件夹、立即备份，用应用里带的 restic 还原出来和资料库一样；密码只在钥匙串里。
# 详情里从备份恢复（备份整理第 10 张，详情恢复.sh）：存一条带图的、立即备份，删了本机那张、原网站也没了，详情里点「从备份恢复」取回来，和删之前一个字节不差。
# 公众号原版里从备份恢复（待定第 154 张，公众号恢复.sh）：存一篇带图的、备份，本机那张没了再备份，打开原版那张盖着「从备份恢复」，点了取回来、框里载入了替换图才没。
# 网页的那几样（网页这条线第 06 张，网页能力.sh）：原版里丢了的图从备份恢复、「正文」里点「翻译」、右键和「更多」菜单、⌘K、快捷键、下载媒体里网页那一行。
# 备份到服务器、对象存储（第 28 张工单，备份到服务器.sh）：连本机的假 S3、假 SFTP 服务器，测试连接说清哪一项错，三个地方都备份、各还原一次一样；钥匙只在钥匙串里。
# 从备份还原（第 30 张工单，还原.sh，放在最后）：换一个空的资料库，在窗口里从备份盘还原，后台拿回数据库退出、再开起来换上，网页整页重开，下完和备份里的一样。
# 不下载（媒体下载第 01 张）：新的资料库默认不下图，开头经本地接口打开；最后在设置里关掉，再存一条带图的：窗口里的图、动图从原网站（本机的小网页服务）拿来，资料库里没有这条的图，内容.md 写原地址。
# 不开语义搜索（第 38 张工单）：上面这些都是不开语义搜索跑的；最后看后台没去加载模型（资料库里没有模型和运行环境的文件，后台没开着别的程序）。应用语言（待定第 43 张）：打出来的 himind 跑起来是中文。每个 ✓ 后面写着它防什么问题。
# 检查版 himind 碰不到用户在用的 himind：单独的应用编号、临时资料库、空着的端口（绝不用 17861）、不登记开机自启；
# 窗口开在别的窗口后面、不出现在程序坞、不抢前台，不记窗口位置，网页数据不落盘。
# 检查看窗口里的网页靠检查版才有的口子：外框连到这里开的检查口（检查口.py）领式子、在网页里算、交回结果。
# 临时文件只在 /tmp，通过了就删；没通过的留着（后台、外框的日志）。玻璃透出来的那张照片放在 /tmp/himind-shots/，过了也留着。
set -euo pipefail
export PYTHONDONTWRITEBYTECODE=1

here=${0:A:h}
root=${here:h:h}
bundle_id=com.suxingxing.himind.check
# 检查版存 AI 模型密钥的那一组（后台 KeychainSecrets.live：应用编号加 .ai-model-keys）
keys_service=$bundle_id.ai-model-keys
# 检查版存 Telegram 机器人口令的那一组（后台 KeychainSecrets.telegram：应用编号加 .telegram-bot）；口令是假Telegram服务.py 认的那一串
tg_service=$bundle_id.telegram-bot
tg_token=123456789:AAEe2ee2ee2ee2ee2ee2ee2ee2ee2ee2ee2
work=$(mktemp -d /tmp/himind-e2e-check.XXXXXX)
library=$work/资料库
# 留给人看的照片（玻璃透出来的样子）放这里，检查过了也不删；和网页的截图对比放在同一处（web/checks/compareMain.sh）
shots=/tmp/himind-shots/${here:h:h:t}/全链路
free_port() { python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])'; }
agent_port=$(free_port)
control_port=$(free_port)
until [[ $control_port != $agent_port ]]; do control_port=$(free_port); done
tg_port=$(free_port)
until [[ $tg_port != $agent_port && $tg_port != $control_port ]]; do tg_port=$(free_port); done

agent_pid=""
shell_pid=""
control_pid=""
media_pid=""
ai_pid=""
tg_pid=""
s3_pid=""
hang_pid=""
stop() {
  local pid=$1
  [[ -n $pid ]] || return 0
  kill $pid 2>/dev/null || true
  wait $pid 2>/dev/null || true
}
cleaned=""
cleanup() {
  local result=$?
  # $(…) 里出错也会叫到这里：现场归外面这层收拾，外面照样停、照样叫到。在里面收拾就把检查版关了，外面看不到窗口（那句出错不往外传的话还会接着跑）
  (( ZSH_SUBSHELL == 0 )) || return 0
  [[ -z $cleaned ]] || return 0  # 出错时 ZERR、EXIT 都会叫到这里，只清理一次
  cleaned=1
  if (( result )); then
    print_where $funcfiletrace  # 出错那句在哪个脚本第几行（停在哪.sh）
    # 网页开了几秒：比这一步该有的小很多，就是网页中途重开过（待定第 144 张；外框重开的回到原来那一页，navReload 落在它要的那页）
    local look="{网页开了几秒: Math.round(performance.now() / 1000), 设置开着: !!document.querySelector('.settings'),
      rows: document.querySelectorAll('.item-row').length, status: document.querySelector('[role=status]')?.textContent ?? null,
      body: document.body?.innerText.slice(0, 200)}"
    [[ -n $shell_pid ]] && print -r -- "没通过时窗口里：$(ev "JSON.stringify($look)" 2>&1)"
    print -r -- "后台的日志：$work/后台.log；外框的日志：$work/外框.log"
    # 收尾时关了后台会连着几行「连不上」，把有用的挤掉，不印；网页重开过的单独挑出来（待定第 144 张）
    grep '网页进程没了' $work/外框.log 2>/dev/null || true
    grep -v '后台连接：' $work/外框.log 2>/dev/null | tail -5 || true
  fi
  stop "$shell_pid"; shell_pid=""
  stop "$agent_pid"; agent_pid=""
  stop "$control_pid"; control_pid=""
  stop "$media_pid"; media_pid=""
  stop "$ai_pid"; ai_pid=""
  stop "$tg_pid"; tg_pid=""
  stop "$s3_pid"; s3_pid=""
  stop "$hang_pid"; hang_pid=""
  # 检查版存进钥匙串的模型密钥（第 22 张工单）：只删检查版自己那一组，用户 himind 的那一组服务名不一样、碰不到
  for _ in {1..20}; do security delete-generic-password -s $keys_service >/dev/null 2>&1 || break; done
  for _ in {1..5}; do security delete-generic-password -s $tg_service >/dev/null 2>&1 || break; done
  for _ in {1..10}; do security delete-generic-password -s $bundle_id.backup >/dev/null 2>&1 || break; done  # 备份密码、服务器和对象存储的账号、还记着的旧密码
  security delete-generic-password -s $bundle_id.transcribe >/dev/null 2>&1 || true  # 语音识别的密钥（视频转文字第 01 张）
  # CI 里另建的钥匙串：换回原来的默认钥匙串和搜索名单，再删掉它（CI钥匙串.sh）
  ci_keychain_close
  # 检查版自己的设置（平时 --background 不写；万一写了也不留）
  defaults read $bundle_id >/dev/null 2>&1 && defaults delete $bundle_id >/dev/null 2>&1 || true
  (( result )) || [[ $work != /tmp/himind-e2e-check.* ]] || rm -rf -- $work
}
# 收尾要用的东西都在挂钩子之前备好：上面这些 *_pid 和 CI钥匙串.sh 里的变量，哪个没设过，set -u 下 cleanup 就在那儿报错停下，
# 后面换回钥匙串、删检查版的密钥都不做了（以前 ai_pid 没先设空，假 AI 服务起来之前出错就是这样，CI 虚拟机的默认钥匙串因此丢过）
source $here/CI钥匙串.sh
source $here/停在哪.sh
# zsh 在 set -e 下因函数出错退出时不跑 EXIT 钩子（插件检查里实测），出错那一刻用 ZERR 也清理一次
# 出错那一刻 ZERR 是在出错的那句里面叫的：那句写着 >/dev/null 时，收拾现场印的截图、页面跟着扔进 /dev/null，一句都看不到
# （待定 83 本机实测：截图拍了，话没印）。先记下本来的输出，收拾现场一律印到那里
exec {scene_out}>&1 {scene_err}>&2
trap 'cleanup >&$scene_out 2>&$scene_err' EXIT INT TERM
trap 'cleanup >&$scene_out 2>&$scene_err' ZERR

# CI 的虚拟机里登录钥匙串锁着：另建一个不上锁的临时钥匙串当默认的，完了换回（为什么、怎么换回见 CI钥匙串.sh）。用户的 Mac 上不走这里
if [[ ${GITHUB_ACTIONS:-} == true ]]; then
  ci_keychain_open $work
  print -r -- "✓ CI 里另建了一个不上锁的临时钥匙串给检查版存密钥（虚拟机的登录钥匙串锁着）"
fi

# 在窗口的网页里算一个式子，打出结果（JSON 文本）；外框没交回、算出错时返回 1
toasts_stay=$(<$here/提示条.js)
ev() {
  local code said=$1
  [[ $1 == himind:* ]] || said="$toasts_stay"$'\n'"$1"  # himind: 开头的是交给检查口的，不是网页里算的
  : >$work/ev.txt  # 没连上时 curl 不写这个文件：不清掉就把上一回的结果当成这回的印出来
  code=$(curl -s --max-time 40 -o $work/ev.txt -w '%{http_code}' -X POST --data-binary "$said" "http://127.0.0.1:$control_port/eval") || code=000
  cat $work/ev.txt 2>/dev/null
  [[ $code == 200 ]] || { ev_failed="回 $code：$(head -c 300 $work/ev.txt 2>/dev/null)"; return 1; }
  ev_failed=""
}
check() {
  local name=$1 expression=$2 output
  output=$(ev "$expression" 2>&1) || { print -r -- "✗ $name：$output"; return 1; }
  [[ $output == true ]] || { print -r -- "✗ $name：实际 $output"; return 1; }
  print -r -- "✓ $name"
}
# 等到条件成立（最多 20 秒）；还不成立就和 check 一样报出实际值
expect() {
  for _ in {1..200}; do [[ $(ev "($2) === true" 2>/dev/null) == true ]] && break; sleep 0.1; done
  check "$1" "$2"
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
start_agent() {
  "$app/Contents/MacOS/Agent" --library $library --port $agent_port --offline $stall_flags \
    --telegram http://127.0.0.1:$tg_port --sftp-command /usr/libexec/sftp-server >>$work/后台.log 2>&1 &
  agent_pid=$!
  for _ in {1..50}; do curl -s --max-time 1 -o /dev/null "http://127.0.0.1:$agent_port/" && return; sleep 0.1; done
  print -r -- "✗ 后台 5 秒内没开起来："; cat $work/后台.log; return 1
}
python3 $here/假Telegram服务.py $tg_port $work/Telegram.log >$work/Telegram服务.log 2>&1 &
tg_pid=$!
for _ in {1..50}; do curl -s --max-time 1 -o /dev/null -X POST "http://127.0.0.1:$tg_port/" && break; sleep 0.1; done
# 经本地接口存一条推文（照插件发的第 2 版的样子，内容是编的；转文字.sh 照第 1 版发，旧插件那条路也在真窗口里走）：编号 作者 正文 [配图地址 动图地址]
save() {
  local code
  code=$(python3 - "$@" <<'PY' | curl -s -o $work/存.txt -w '%{http_code}' -X POST -H 'Content-Type: application/json' --data-binary @- "http://127.0.0.1:$agent_port/v1/collect"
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
    photo, clip = media
    legacy["extended_entities"] = {"media": [
        {"type": "photo", "media_url_https": photo, "original_info": {"width": 600, "height": 400}},
        {"type": "animated_gif", "original_info": {"width": 64, "height": 48},
         "video_info": {"variants": [{"content_type": "video/mp4", "url": clip}]}}]}
tweet = {"__typename": "Tweet", "rest_id": tid, "core": {"user_results": {"result": user}}, "legacy": legacy}
print(json.dumps({"version": 2, "source": "x", "action": "save", "page_url": "https://x.com/home",
                  "root": {"kind": "tweet", "id": tid, "url": f"https://x.com/i/status/{tid}"},
                  "raw": {"conversation_id": tid, "tweets": [tweet]}, "captured_at": "2026-11-10T01:00:00Z"}, ensure_ascii=False))
PY
  )
  [[ $code == 200 ]] || { print -r -- "✗ 经本地接口存 $1 没存上（$code）：$(cat $work/存.txt)"; return 1; }
}

app=$(zsh $root/工具/打包应用.sh 检查版 $work 2>$work/打包.log | tail -1) || { print -r -- "✗ 检查版 himind 没打出来："; tail -30 $work/打包.log; exit 1; }
[[ $(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist") == $bundle_id ]] || { print -r -- "✗ 检查版的应用编号不对"; exit 1; }
print -r -- "✓ 打出检查版 himind：应用编号 $bundle_id，和用户在用的 himind 分开，设置、网页数据、系统权限都不混"
language=$(swift $here/应用语言.swift $app) && [[ $language == zh-Hans ]] || { print -r -- "✗ 检查版 himind 跑起来不是中文：$language"; exit 1; }
print -r -- "✓ himind 跑起来是中文（防：系统画的右键菜单、存文件的面板是英文，待定第 43 张）"

# 防：检查版的口子漏到别的 himind 上（本机别的程序就能遥控用户的窗口）
bare=${HIMIND_SWIFT_BIN:-$(swift build --package-path $root/app --show-bin-path)}/Shell  # 工具/跑检查.sh 编好的在 HIMIND_SWIFT_BIN
exits_at_once "没装进检查版的外框带 --check-control" "只有检查版" "$bare" --web $root/web/dist --background --agent-port $agent_port --check-control $control_port
print -r -- "✓ 没装进检查版的外框不认 --check-control，一启动就退出"

# 防：直接双击留在 /tmp 里的检查版，它连上用户在用的后台（17861）。资料库那一条（不写就开用户的正式资料库）只在小测试里验，
# 这里真跑一遍万一没拦住就会在用户的「文稿」里建资料库
exits_at_once "检查版的外框不写端口" "检查版 himind 不连正式的端口" "$app/Contents/MacOS/Shell" --background
exits_at_once "检查版的后台不写端口" "检查版 himind 不连正式的端口" "$app/Contents/MacOS/Agent" --library $work/不该用的资料库 --offline
[[ ! -e $work/不该用的资料库 ]] || { print -r -- "✗ 检查版的后台不写端口时还是建了资料库"; exit 1; }
print -r -- "✓ 检查版的外框、后台不写端口一启动就退出，碰不到用户在用的后台"


# 后台上回被强行结束时留下的临时文件（待定第 67 张）：进程已经没有了的、还开着的各摆一份
scratch=${TMPDIR:-$(getconf DARWIN_USER_TEMP_DIR)}
mkdir -p $scratch/himind-后台-9999999-画面 $scratch/himind-后台-$$-画面 && touch $scratch/himind-后台-9999999-画面/1.jpg
start_agent
[[ ! -e $scratch/himind-后台-9999999-画面 && -e $scratch/himind-后台-$$-画面 ]] || { print -r -- "✗ 后台启动时没有只删上回留下的临时文件"; exit 1; }
rmdir $scratch/himind-后台-$$-画面
print -r -- "✓ 后台启动时删掉上回没来得及删的临时文件，进程还在的不碰"
# 媒体下载第 01 张：新的资料库默认不下图。下面看详情、动图、看大图的几段要图在资料库里，先经本地接口打开；关着的样子在最后一段看
code=$(curl -s -o $work/设置.json -w '%{http_code}' -X PUT -H 'Content-Type: application/json' --data '{"media_download":{"enabled":true,"images":["x"],"videos":["x"]}}' "http://127.0.0.1:$agent_port/v1/settings")
[[ $code == 200 ]] || { print -r -- "✗ 没能打开「下载媒体」（$code）：$(cat $work/设置.json)"; exit 1; }
save 9001 e2e_first "全链路检查：窗口开之前存的"
python3 $here/检查口.py $control_port >$work/检查口.log 2>&1 &
control_pid=$!
"$app/Contents/MacOS/Shell" --agent-port $agent_port --background --check-control $control_port --save-to $work/存的图 --pick-folder $work/备份盘 --pulse 5 >$work/外框.log 2>&1 &
shell_pid=$!

rows="[...document.querySelectorAll('.item-row')]"
author="(row) => row?.querySelector('.item-row-name')?.title"
offline="document.querySelector('[role=status]')?.textContent.includes('无法连接后台') === true"
expect "检查版 himind 的窗口开好了，网页从应用里带的那份打开，接的是真外框" "location.href.startsWith('himind://app/') && !!window.webkit?.messageHandlers?.himind && !window.__fakeShell"
expect "窗口开之前后台已存的那条列出来了：作者、正文" "$rows.length === 1 && ($author)(${rows}[0]) === '@e2e_first' && ${rows}[0].querySelector('.item-row-lead').textContent === '全链路检查：窗口开之前存的'"
check "后台在的时候没有「后台没开」的提示" "!document.querySelector('[role=status]')"

ev "window.__checkMark = 1" >/dev/null
save 9002 e2e_second "全链路检查：窗口开着时存的"
expect "窗口开着时经本地接口存一条：不刷新就出现在最上面" "$rows.length === 2 && ($author)(${rows}[0]) === '@e2e_second' && window.__checkMark === 1"

stop "$agent_pid"; agent_pid=""
expect "后台没开：窗口里有提示，列表留着" "$offline && $rows.length === 2"

# 后台一起来马上存一条：外框隔一秒才再连，这条多半是在外框连上之前存的，外框不会单独报它
start_agent
save 9003 e2e_third "全链路检查：后台刚起来、外框还没连上时存的"
expect "后台起来后提示自己消失，外框没连上那会儿存的也补上（网页全部重取）" "!document.querySelector('[role=status]') && $rows.length === 3 && ($author)(${rows}[0]) === '@e2e_third' && window.__checkMark === 1"
save 9004 e2e_fourth "全链路检查：后台重启后存的"
expect "后台重启以后再存一条，照样马上出现" "$rows.length === 4 && ($author)(${rows}[0]) === '@e2e_fourth'"

source $here/卡住.sh

# —— 详情（第 10 张工单）：带原图和动图的一条，图由本机的小网页服务给（后台 --offline 只连本机）
swift $here/编图.swift $work/图 >$work/编图.log 2>&1 || { print -r -- "✗ 检查用的图没编出来："; cat $work/编图.log; exit 1; }
media_port=$(free_port)
python3 -m http.server --bind 127.0.0.1 --directory $work/图 $media_port >$work/图.log 2>&1 &
media_pid=$!
for _ in {1..50}; do curl -s --max-time 1 -o /dev/null "http://127.0.0.1:$media_port/photo.jpg" && break; sleep 0.1; done
save 9005 e2e_media "全链路检查：带原图和动图的一条" "http://127.0.0.1:$media_port/photo.jpg" "http://127.0.0.1:$media_port/clip.mp4"
expect "带图的那条出现在最上面" "($author)(${rows}[0]) === '@e2e_media'"
ev "${rows}[0].click(); true" >/dev/null
cell="(n) => document.querySelectorAll('.tweet-detail > .tw-media .tw-media-cell')[n]"
expect "打开它：详情里的原图画出来了，是资料库里那张原尺寸的（防：详情的图读不到、只能看缩略图）" "(() => { const img = ($cell)(0)?.querySelector('img'); return !!img && img.complete && img.naturalWidth === 600 && img.src.startsWith('himind://files/item/'); })()"
# 没过时印出 video 当时的样子（待定第 176 张：只印 false，分不清是载不进来、载进来没放、还是放了时间不走）
expect "动图在真窗口里放得动：经 himind:// 读 MP4、按段要也回得对（防：WKWebView 里动图只剩一块灰）" "(() => { const v = ($cell)(1)?.querySelector('video'); \
const ok = !!v && v.src.startsWith('himind://files/item/') && v.readyState >= 2 && v.videoWidth === 64 && !v.paused && v.currentTime > 0; \
return ok || JSON.stringify(v && { src: v.src.slice(0, 40), ready: v.readyState, net: v.networkState, error: v.error?.code ?? null, \
paused: v.paused, time: v.currentTime, width: v.videoWidth }); })()"
check "详情里图和动图的块，高都对得上各自的比例（防：苹果的内核把按比例定的高算错，图下面多出一截浅灰）" "$ratios_ok"

source $here/废纸篓.sh

# —— 多选（第 16 张工单）：⌘A 全选；按 S 几条一起标星，后台一次记下；⌘Z 一下一起撤回
key="(code, key) => window.dispatchEvent(new KeyboardEvent('keydown', { code, key, bubbles: true, cancelable: true }))"
starred="$rows.filter((row) => row.querySelector('[data-act=star]')?.getAttribute('aria-pressed') === 'true').length"
ev "window.__st0 = $starred; ($press)('KeyA', 'a'); true" >/dev/null
expect "按 ⌘A：4 条都选上，列表工具栏写「已选 4 条」（防：⌘A 被菜单栏接走，选上的是整页的字）" "$rows.filter((row) => row.hasAttribute('data-selected')).length === 4 && document.querySelector('.list-pane .tb-h')?.textContent === '已选 4 条'"
ev "($key)('KeyS', 's'); true" >/dev/null
expect "按 S：4 条一起标上星（防：只标了详情开着的那一条）" "$starred === 4"
ev "($press)('KeyZ', 'z'); true" >/dev/null
expect "按 ⌘Z：4 条一起撤回原来的样子（防：后台一条一条记，一次只撤回一条）" "$starred === window.__st0"
ev "($key)('Escape', 'Escape'); true" >/dev/null
expect "Esc 退出多选" "$rows.filter((row) => row.hasAttribute('data-selected')).length <= 1"

# —— 复制路径给 AI（第 17 张工单）
pasteboard() { osascript -l JavaScript -e "ObjC.import('AppKit'); $1" 2>/dev/null; }
user_changes() { pasteboard "\$.NSPasteboard.generalPasteboard.changeCount"; }
copy_button="document.querySelector('.detail-pane .detail-body:not(.detail-ghost) [data-act=copy]')"
handle=$(ev "($author)(${rows}[0]).slice(1)" | tr -d '"')
ev "${rows}[0].click(); true" >/dev/null
expect "打开最上面那条，详情里有「复制路径给 AI」" "document.querySelector('.tweet-detail-author')?.textContent === '@$handle' && !!$copy_button"
# 点一下「复制路径给 AI」，等检查版自己那块剪贴板里出现路径（先清空，第二回点也看得出写没写）
copy_path() {
  pasteboard "\$.NSPasteboard.pasteboardWithName('$bundle_id').clearContents" >/dev/null
  ev "$copy_button.click(); true" >/dev/null
  copied=""
  for _ in {1..50}; do
    copied=$(pasteboard "const s = ObjC.unwrap(\$.NSPasteboard.pasteboardWithName('$bundle_id').stringForType(\$.NSPasteboardTypeString));
      s === undefined ? '' : s")
    [[ -n $copied ]] && break
    sleep 0.1
  done
}
clip_before=$(user_changes)
copy_path
if [[ $copied == $library/*/内容.md && -f $copied ]] && grep -q -- "$handle" $copied; then
  print -r -- "✓ 点详情里的「复制路径给 AI」：剪贴板里是那一条 内容.md 的完整路径，文件真的在资料库里、写的是那一条（防：路径是编的、相对的，AI 打不开）"
else
  print -r -- "✗ 复制路径给 AI：剪贴板里是「$copied」，要的是 $library 里 @$handle 那一条的 内容.md"; exit 1
fi
# 用户的剪贴板只看它变没变过（改动次数），不读里面的东西。本机跑时用户正好在那一两秒拷了东西也会变（待定第 172 张）：
# 变了就再点一回、再看一回，还变才算检查动的（用户两回都正好赶上那一两秒的可能小到不算）
if [[ $(user_changes) != $clip_before ]]; then
  clip_before=$(user_changes)
  copy_path
  [[ $(user_changes) == $clip_before ]] || { print -r -- "✗ 检查动了用户的剪贴板（点了两回都变了）"; exit 1; }
  print -r -- "  点第一回时用户的剪贴板变过，再点一回没变：是这会儿有人拷了东西，不算检查动的"
fi
print -r -- "✓ 用户的剪贴板没动过（防：跑一遍检查，用户刚拷的东西被冲掉）"
expect "提示条：已复制文件路径" "[...document.querySelectorAll('.toast-message')].some((one) => one.textContent === '已复制文件路径，可粘贴给 AI 读取')"

# —— 看大图（第 20 张工单）：点详情里的图放大，存 PNG、WebP，存出来的和资料库里的原图一样大
save 9006 e2e_viewer "全链路检查：看大图" "http://127.0.0.1:$media_port/photo.jpg" "http://127.0.0.1:$media_port/clip.mp4"
expect "带图的一条又存进来了" "($author)(${rows}[0]) === '@e2e_viewer'"
ev "${rows}[0].click(); true" >/dev/null
expect "打开它：详情里的原图画出来了，盖着一颗「看大图」" "(() => { const img = ($cell)(0)?.querySelector('img'); return !!img && img.complete && img.naturalWidth === 600 && !!($cell)(0).querySelector('.tw-media-zoom'); })()"
ev "($cell)(0).querySelector('.tw-media-zoom').click(); true" >/dev/null
expect "点图：看大图开了，放大的是资料库里那张原图（防：真窗口里点了没反应，或者放大的是缩略图）" "(() => { const img = document.querySelector('.qv:not([data-leaving]) .qv-img'); return !!img && img.complete && img.naturalWidth === 600 && img.src.startsWith('himind://files/item/'); })()"
original=( $library/收藏/X/@e2e_viewer/*/图片/1.webp(N) )
(( ${#original} == 1 )) || { print -r -- "✗ 资料库里找不到看大图那条的原图（$library/收藏/X/@e2e_viewer/*/图片/1.webp）"; exit 1; }
size_of() { sips -g pixelWidth -g pixelHeight "$1" 2>/dev/null | awk '/pixel(Width|Height)/ { printf "%s ", $2 }'; }
want_size=$(size_of $original[1])
# 在看大图里点「导出图片」，选 label 那一项，等外框存出 file
save_as() {
  local label=$1 file=$2
  ev "document.querySelector('.qv [data-act=export]').click(); true" >/dev/null
  expect "点「导出图片」：菜单里有 WebP、PNG" "document.querySelectorAll('.menu:not([data-leaving]) .menu-item').length === 2"
  ev "[...document.querySelectorAll('.menu:not([data-leaving]) .menu-item')].find((one) => one.querySelector('.menu-name')?.textContent === '$label').click(); true" >/dev/null
  for _ in {1..50}; do [[ -f $file ]] && break; sleep 0.1; done
  [[ -f $file ]] || { print -r -- "✗ 存 ${label}：$work/存的图 里没有「${file:t}」：$(ls $work/存的图 2>&1)"; exit 1; }
}
png="$work/存的图/@e2e_viewer 2026-10-22 1.png"
save_as PNG $png
[[ $(head -c 8 $png | xxd -p) == 89504e470d0a1a0a ]] || { print -r -- "✗ 存成的 PNG 不是 PNG"; exit 1; }
[[ $(size_of $png) == $want_size ]] || { print -r -- "✗ 存成的 PNG 是 $(size_of $png)，资料库里的原图是 $want_size"; exit 1; }
print -r -- "✓ 选 PNG：存进外框给的文件夹，名字是「@账号 发布日期 第几张」（这条有图有动图，动图也进看大图那一组），真的是 PNG，尺寸和资料库里的原图一样（防：存成缩略图、存成改了扩展名的 WebP 别的软件打不开）"
expect "提示条：已导出到「下载」和导成的名字" "[...document.querySelectorAll('.toast-message')].some((one) => one.textContent === '已导出到「下载」：@e2e_viewer 2026-10-22 1.png')"
webp="$work/存的图/@e2e_viewer 2026-10-22 1.webp"
save_as WebP $webp
cmp -s $webp $original[1] || { print -r -- "✗ 存成的 WebP 和资料库里的原图不一样"; exit 1; }
print -r -- "✓ 选 WebP：和资料库里那张原图一个字节不差（防：又压了一遍变糊）"
ev "window.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', bubbles: true, cancelable: true })); true" >/dev/null
source $here/导出.sh
expect "按 Esc 关掉看大图" "!document.querySelector('.qv')"
# 往网页的一个输入框里打字（选择器、字），后面几段共用
type_into='(selector, value) => {
  const box = document.querySelector(selector);
  Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value").set.call(box, value);
  box.dispatchEvent(new Event("input", { bubbles: true }));
}'
source $here/公众号.sh
source $here/公众号正文.sh
source $here/小红书.sh
source $here/抖音.sh
source $here/网页.sh
source $here/会动的网页.sh

source $here/外观快捷键.sh
# —— AI 模型（第 22 张工单）：真窗口里加一个指向本机假 AI 服务的模型。密钥真进了钥匙串、资料库里哪个文件都搜不到；
# 后台重启、窗口重新载入以后模型还在，点「测试」后台从钥匙串拿出密钥去问，还是通的；删掉以后钥匙串里那一条也没了
ai_port=$(free_port)
python3 $here/假AI服务.py $ai_port $work/AI.log >$work/AI服务.log 2>&1 &
ai_pid=$!
for _ in {1..50}; do curl -s --max-time 1 -o /dev/null -X POST "http://127.0.0.1:$ai_port/" && break; sleep 0.1; done
open_ai() {
  ev "document.querySelector('[data-foot=settings]').click(); true" >/dev/null
  expect "打开设置" "!!document.querySelector('.sb [data-tab=\"模型\"]')"
  ev "document.querySelector('.sb [data-tab=\"模型\"]').click(); true" >/dev/null
  expect "到「模型」：读到后台记着的，「添加接口模型」能点了" "!!document.querySelector('.settings .set-add:enabled')"
}
ai_group='.settings [data-group="接口模型"]'  # 同一页下面「本地模型」两行也带 data-model，只认这一组的
open_ai
check "资料库是新的：还没有模型" "document.querySelectorAll('$ai_group [data-model]').length === 0"
ev "document.querySelector('.settings .set-add').click(); true" >/dev/null
expect "点「添加接口模型」：滑下添加接口模型的窗口" "document.querySelector('.sheet .sheet-title')?.textContent === '添加接口模型'"
ev "(() => { const type = $type_into; type('.sheet [data-field=url] input', 'http://127.0.0.1:$ai_port/v1'); type('.sheet [data-field=model] input', 'fake-model'); type('.sheet [data-field=key] input', 'sk-e2e-good'); return true; })()" >/dev/null
ev "document.querySelector('.sheet [data-act=test]').click(); true" >/dev/null
expect "填好点「测试」：后台照填的去问本机的假 AI 服务，回「能用」（防：外框不转这条路、后台问不出去）" "/^连接正常 · [0-9.]+ 秒$/.test(document.querySelector('.sheet .set-form-status')?.textContent ?? '')"
ev "[...document.querySelectorAll('.sheet .button')].find((one) => one.textContent === '添加').click(); true" >/dev/null
expect "点「添加」：多了一行，名称空着用的是模型名，第一个模型外文翻译直接用它" \
  "document.querySelector('$ai_group [data-model] .set-label')?.textContent === 'fake-model' && \
  document.querySelector('$ai_group [data-model] .set-desc')?.textContent === '本机服务 · 用于翻译'"
model_id=$(ev "document.querySelector('$ai_group [data-model]').dataset.model" | tr -d '"')
# 只看有没有这一条，不读密码本身（读别的程序存的密码系统会弹窗问）；密码对不对，看重启以后后台带去问的那一回
security find-generic-password -s $keys_service -a $model_id >/dev/null 2>&1 || { print -r -- "✗ 钥匙串里没有 $model_id 的密钥（服务名 $keys_service）"; exit 1; }
print -r -- "✓ 密钥存进了这台 Mac 的钥匙串（检查版自己那一组）"
if grep -rlF sk-e2e-good $library >/dev/null 2>&1; then print -r -- "✗ 资料库里搜得到密钥：$(grep -rlF sk-e2e-good $library)"; exit 1; fi
print -r -- "✓ 资料库里哪个文件都搜不到密钥（防：跟着备份走、拷给别人时漏出去）"
stop "$agent_pid"; agent_pid=""
start_agent
ev "setTimeout(() => location.reload(), 50); true" >/dev/null
sleep 1
open_ai
expect "后台重启、窗口重新载入：模型还在，写着钥匙串里有密钥" "document.querySelector('$ai_group [data-model]')?.dataset.model === '$model_id'"
: >$work/AI.log
ev "document.querySelector('$ai_group [data-model] .set-test').click(); true" >/dev/null
expect "点这一行的「测试」：通了，写多快" "document.querySelector('$ai_group [data-model]')?.dataset.tested === 'ok'"
grep -qF '"authorization": "Bearer sk-e2e-good"' $work/AI.log || { print -r -- "✗ 后台问的时候没带上钥匙串里的密钥：$(cat $work/AI.log)"; exit 1; }
print -r -- "✓ 重启以后后台从钥匙串拿出密钥带上去问（防：重开就要重填密钥）"

# —— 翻译（第 23 张工单）：存一条英文的，到列表里打开它点「翻译」
TWEET_LANG=en save 9007 e2e_english "Translate me in the real window"
ev "document.querySelector('.sb [data-leave]').click(); true" >/dev/null
expect "点「返回」离开设置" "!!document.querySelector('.sb [data-scope=\"\"]')"
ev "document.querySelector('.sb [data-scope=\"\"]').click(); true" >/dev/null
expect "回到全部推文：英文的那条在最上面" "($author)(${rows}[0]) === '@e2e_english'"
ev "${rows}[0].click(); true" >/dev/null
expect "打开它：正文下面一行「翻译」" "document.querySelector('.tweet-detail > .td-translate button')?.textContent === '翻译'"
: >$work/AI.log
ev "document.querySelector('.tweet-detail > .td-translate button').click(); true" >/dev/null
expect "点「翻译」：后台问了分给外文翻译的模型，正文换成中文、标「译」（防：外框不转这条路、后台没去问模型）" "document.querySelector('.tweet-detail-text')?.textContent === '译文：Translate me in the real window' && !!document.querySelector('.tweet-detail > .td-translate .tw-translated')"
grep -qF '"authorization": "Bearer sk-e2e-good"' $work/AI.log || { print -r -- "✗ 翻译时后台没带上钥匙串里的密钥去问：$(cat $work/AI.log)"; exit 1; }
print -r -- "✓ 翻译时后台从钥匙串拿出密钥，去问分给外文翻译的那个模型"
english=$(grep -rlF --include=内容.md 'Translate me in the real window' $library | head -1)
if [[ -n $english ]] && grep -qF '## 译文' $english && grep -qF '译文：Translate me in the real window' $english; then
  print -r -- "✓ 内容.md 末尾多了「译文」一节（防：译文只在窗口里，AI 读 内容.md 读不到）"
else
  print -r -- "✗ 内容.md 里没有译文：${english:-找不到那一条的 内容.md}"; exit 1
fi
expect "列表那一行换成译文（「译」字标记只在详情里，界面整理第 02 张）" "${rows}[0].querySelector('.item-row-lead')?.textContent === '译文：Translate me in the real window'"
open_ai
ev "document.querySelector('$ai_group [data-model] [aria-label^=管理]').click(); true" >/dev/null
expect "点「管理」：菜单里有删除" "[...document.querySelectorAll('.menu:not([data-leaving]) .menu-item')].some((one) => one.textContent.includes('删除'))"
ev "[...document.querySelectorAll('.menu:not([data-leaving]) .menu-item')].find((one) => one.textContent.includes('删除')).click(); true" >/dev/null
expect "点删除：先问一句" "!!document.querySelector('.confirm .confirm-actions')"
ev "document.querySelector('.confirm [data-answer=yes]').click(); true" >/dev/null
# 翻译那一行怎么说看这台 Mac 上有没有能用的本机 AI 工具（检查版也会去找）：有是「未选择模型」，没有是「还没有可用的模型」
expect "确认删除：这一行没了" "document.querySelectorAll('$ai_group [data-model]').length === 0"
ev "document.querySelector('.sb [data-tab=\"AI 功能\"]').click(); true" >/dev/null
expect "「AI 功能」里翻译那一行写着没有模型可用" "/^(未选择模型|还没有可用的模型)/.test(document.querySelector('.settings [data-row=翻译] .set-desc')?.textContent ?? '')"
for _ in {1..30}; do security find-generic-password -s $keys_service -a $model_id >/dev/null 2>&1 || break; sleep 0.1; done
security find-generic-password -s $keys_service -a $model_id >/dev/null 2>&1 && { print -r -- "✗ 删了模型，钥匙串里它的密钥还在"; exit 1; }
print -r -- "✓ 删了模型，钥匙串里它的密钥一起删了（防：钥匙串里越攒越多用不上的密钥）"
source $here/转文字.sh

source $here/手机收件箱.sh
source $here/Telegram机器人.sh
source $here/备份.sh
source $here/详情恢复.sh
source $here/公众号恢复.sh
source $here/网页能力.sh
source $here/备份到服务器.sh

# —— 不下载（媒体下载第 01 张）：在设置「收集」里关掉「下载图片和视频」，再存一条带图的；窗口里的图直接从原网站（本机的小网页服务）拿来显示，
# 资料库里没有这张图，内容.md 写原地址
media_switch="document.querySelector('.settings [data-row=下载媒体] [role=switch]')"
ev "document.querySelector('.sb [data-tab=收集]').click(); true" >/dev/null
expect "到设置的「收集」：「下载图片和视频」开着（开头经本地接口打开的）" "$media_switch?.getAttribute('aria-checked') === 'true'"
ev "$media_switch.click(); true" >/dev/null
expect "关掉「下载媒体」：图片清晰度那一组跟着变淡" "$media_switch.getAttribute('aria-checked') === 'false' && document.querySelector('.settings [data-group=图片]')?.hasAttribute('data-off') === true"
curl -s --max-time 2 "http://127.0.0.1:$agent_port/v1/settings" >$work/设置.json
python3 -c "import json,sys; sys.exit(0 if json.load(open(sys.argv[1]))['media_download'] == {'enabled': False, 'images': ['x'], 'videos': ['x']} else 1)" $work/设置.json \
  || { print -r -- "✗ 关掉「下载媒体」后台没记下：$(cat $work/设置.json)"; exit 1; }
print -r -- "✓ 关掉「下载媒体」：经外框转到后台，后台记下了（防：网页里关了，后台照旧在下）"
ev "document.querySelector('.sb [data-leave]').click(); true" >/dev/null
save 9011 e2e_remote "全链路检查：不下载的一条" "http://127.0.0.1:$media_port/photo.jpg" "http://127.0.0.1:$media_port/clip.mp4"
expect "回到列表，不下载的那条在最上面，列表里的图是原网站的" "($author)(${rows}[0]) === '@e2e_remote' && ${rows}[0].querySelector('.tw-media img')?.src === 'http://127.0.0.1:$media_port/photo.jpg'"
ev "${rows}[0].click(); true" >/dev/null
expect "打开它：详情里的图在真窗口里从原网站拿来显示（防：关着下载，窗口里什么都看不到）" "(() => { const img = ($cell)(0)?.querySelector('img'); return !!img && img.complete && img.naturalWidth === 600 && img.src === 'http://127.0.0.1:$media_port/photo.jpg'; })()"
expect "动图也从原网站放" "(() => { const v = ($cell)(1)?.querySelector('video'); return !!v && v.src === 'http://127.0.0.1:$media_port/clip.mp4' && v.readyState >= 2; })()"
kept=( $library/收藏/X/@e2e_remote/*/图片/*(N) )
(( ${#kept} == 0 )) || { print -r -- "✗ 关着下载还是把图存进了资料库：${kept[1]}"; exit 1; }
remote_md=( $library/收藏/X/@e2e_remote/*/内容.md(N) )
(( ${#remote_md} == 1 )) && grep -qF "](http://127.0.0.1:$media_port/photo.jpg)" ${remote_md[1]} \
  || { print -r -- "✗ 不下载的那条，内容.md 没写原地址：${remote_md[1]:-找不到}"; exit 1; }
print -r -- "✓ 不下载：资料库里没有这条的图，内容.md 写原地址（防：关着也占地方，或者 AI 读到一张不存在的本地图）"
# 还原那一段（还原.sh）接着上面备份那几段，在设置「备份」里开始：回到那里
ev "document.querySelector('[data-foot=settings]').click(); true" >/dev/null
expect "回到设置" "!!document.querySelector('.sb [data-tab=备份]')"
ev "document.querySelector('.sb [data-tab=备份]').click(); true" >/dev/null
expect "回到设置「备份」" "document.querySelector('.list-pane .tb-h')?.textContent === '备份'"

# —— 不开语义搜索（规格「测试决定」几种模式，第 1 段第 38 张工单）：这一段还没有语义搜索，上面的基础功能都是不开它跑的。
# 后台没去加载模型：资料库里「模型」「运行环境」两个文件夹是空的，后台这会儿也没开着别的程序（模型要另起 Python 跑）
leftover=$(find $library/模型 $library/运行环境 -mindepth 1 2>/dev/null | head -3)
[[ -z $leftover ]] || { print -r -- "✗ 没开语义搜索，资料库里却有模型或运行环境的文件：$leftover"; exit 1; }
children=$(pgrep -P $agent_pid 2>/dev/null || true)
[[ -z $children ]] || { print -r -- "✗ 没开语义搜索，后台却开着别的程序：$(ps -o pid=,command= -p ${(j:,:)${(f)children}})"; exit 1; }
print -r -- "✓ 不开语义搜索：上面的基础功能都照常，后台没去加载模型（资料库里没有模型和运行环境的文件，后台没开着别的程序）"

source $here/还原.sh

source $here/本机文件.sh
