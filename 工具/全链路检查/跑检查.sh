#!/bin/zsh
# 全链路检查（第 1 段第 05 张工单起）：打一个检查版 himind，在它真的窗口里把用户会做的事走一遍，看后台真的存了、窗口真的变了。
#   工具/全链路检查/跑检查.sh            几串挨个都跑
#   工具/全链路检查/跑检查.sh 窗口 备份   只跑写了名字的几串
# 一段一个文件，查什么写在各自的文件头；一串是要连着跑的几段（下面 chains）。串和串互不相干：各开各的 himind、各用各的临时资料库和空着的端口，
# 所以分得到几台机器上，一台机器上也能同时跑几串（同时跑.sh）。新加一段：写成单独的文件，放进合适的那一串。
# 检查版 himind 碰不到用户在用的 himind：单独的应用编号、临时资料库、空着的端口（绝不用 17861）、不登记开机自启；
# 窗口开在别的窗口后面、不出现在程序坞、不抢前台，不记窗口位置，网页数据不落盘。
# 检查看窗口里的网页靠检查版才有的口子：外框连到这里开的检查口（检查口.py）领式子、在网页里算、交回结果。
# 临时文件只在 /tmp，通过了就删；没通过的留着（后台、外框的日志）。玻璃透出来的那张照片放在 /tmp/himind-shots/，过了也留着。
set -euo pipefail
export PYTHONDONTWRITEBYTECODE=1
zmodload zsh/datetime

here=${0:A:h}
root=${here:h:h}
bundle_id=com.suxingxing.himind.check
# 检查版存 AI 模型密钥的那一组（后台 KeychainSecrets.live：应用编号加 .ai-model-keys）
keys_service=$bundle_id.ai-model-keys
# 检查版存 Telegram 机器人口令的那一组（后台 KeychainSecrets.telegram：应用编号加 .telegram-bot）；口令是假Telegram服务.py 认的那一串
tg_service=$bundle_id.telegram-bot
tg_token=123456789:AAEe2ee2ee2ee2ee2ee2ee2ee2ee2ee2ee2

# 苹果机器上：在 himind 真的窗口里走。只放非真窗口不可的段：苹果的网页内核画的、外框自己干的、系统的剪贴板和钥匙串。
# 别的段（废纸篓、多选、小红书、收件箱、备份……）只在下面 Linux 那张表里：查的是网页和后台对不对得上，那边两样都是真的，不用再走一遍
typeset -A window_chains=(
  窗口      "不该开的 自己发现卡住 后台关了再开 卡住 详情 复制路径 不下载 不开语义搜索 本机文件 自己发现卡住了没"
  原版      "看大图 导出 公众号 网页 会动的网页 外观快捷键 不开语义搜索"
  收藏      "AI模型 翻译 转文字 公众号带图 备份准备 公众号恢复 不开语义搜索"
)
# Linux 机器上：网页、后台都是真的，外框由 桥.mjs 替（Linux上.sh）。非得真窗口才查得出的几段不放这里
typeset -A linux_chains=(
  资料      "后台关了再开 详情 废纸篓 多选 公众号 公众号正文 小红书 抖音 网页 GitHub项目 HiGitHub导入 不开语义搜索"
  AI和手机  "AI模型 翻译 转文字 手机收件箱 Telegram机器人 不开语义搜索"
  备份恢复  "备份 备份管理 详情恢复 不下载 不开语义搜索 还原"
  备份网页  "备份 网页能力"
  备份到服务器 "备份 备份到服务器"
  备份文件  "备份准备 本机文件恢复 导出打得开"
  知识库    "AI模型 知识库 给其他AI用 项目介绍 提示词 重做封面 不开语义搜索"
  自动读    "AI模型 自动读 不开语义搜索"
)
typeset -A chains
if [[ $OSTYPE == darwin* ]]; then
  chains=("${(@kv)window_chains}") chain_order=(窗口 原版 收藏)
else
  chains=("${(@kv)linux_chains}") chain_order=(资料 AI和手机 备份恢复 备份网页 备份到服务器 备份文件 知识库 自动读)
fi
# 苹果机器上存钥匙的那一串：密钥、备份密码进真的钥匙串。检查版只有一个应用编号、一个默认钥匙串、一块剪贴板：
# 要存钥匙的段都放进这一串，要用剪贴板的段都放进「窗口」那一串，几串才能同时在一台上跑（Linux 上各用各的文件，没有这两条）
keyed=(收藏)

# 这个文件夹里的每一段都得在上面哪一串里：新加的忘了写进去，就一直不跑、也没人发现
e2e_listed=(跑检查 同时跑 准备 开场 小工具 知识库小工具 挑端口 停在哪 等备份 CI钥匙串 Linux上 ${=${(v)window_chains}} ${=${(v)linux_chains}})
for e2e_file in $here/*.sh; do
  (( ${e2e_listed[(Ie)${e2e_file:t:r}]} )) || { print -r -- "✗ ${e2e_file:t} 不在 跑检查.sh 的哪一串里：新加的一段要写进合适的那一串"; exit 1; }
done
# 同时跑.sh 核对有没有哪一串没摆到机器上时问这一句
if [[ ${1-} == 有哪几串 ]]; then print -rl -- ${(k)chains}; exit 0; fi
wanted=("$@")
(( $#wanted )) || wanted=($chain_order)
for e2e_chain in $wanted; do
  [[ -n ${chains[$e2e_chain]-} ]] || { print -r -- "没有「$e2e_chain」这一串（有：${(j:、:)chain_order}）"; exit 2; }
done
# 几串：打包一次，再一串一串各自跑（每串是另起的一个自己）；没过的不挡后面的
if (( $#wanted > 1 )); then
  ready=${HIMIND_E2E_READY-}
  if [[ -z $ready ]]; then ready=$(mktemp -d /tmp/himind-e2e-ready.XXXXXX); zsh $here/准备.sh $ready; fi
  lost=()
  for e2e_chain in $wanted; do HIMIND_E2E_READY=$ready zsh ${0:A} $e2e_chain || lost+=$e2e_chain; done
  [[ -n ${HIMIND_E2E_READY-} ]] || rm -rf -- $ready
  (( $#lost == 0 )) || { print -r -- "✗ 全链路这几串没过：${(j:、:)lost}"; exit 1; }
  exit 0
fi

e2e_chain=$wanted[1]
ready=${HIMIND_E2E_READY-}  # 备好的检查版和图在哪（准备.sh 放的）；空的就在 开场.sh 里自己备
work=$(mktemp -d /tmp/himind-e2e-check.XXXXXX)
library=$work/资料库
# 留给人看的照片（玻璃透出来的样子）放这里，检查过了也不删；和网页的截图对比放在同一处（web/checks/compareMain.sh）
shots=/tmp/himind-shots/${here:h:h:t}/全链路
source $here/挑端口.sh
agent_port=$(free_port)
control_port=$(free_port)
tg_port=$(free_port)

agent_pid=""
shell_pid=""
control_pid=""
media_pid=""
ai_pid=""
tg_pid=""
s3_pid=""
hang_pid=""
alone_pid=""
export_pid=""
stop() {
  local pid=$1 from=$EPOCHREALTIME what
  [[ -n $pid ]] || return 0
  what=$(ps -o command= -p $pid 2>/dev/null) || true
  kill $pid 2>/dev/null || true
  wait $pid 2>/dev/null || true
  # 关一个要等好几秒的说出来是谁：这几秒不在哪一段里，不说就不知道花在哪
  (( EPOCHREALTIME - from < 3 )) || printf '⏱ 收尾 等了 %.1f 秒才关掉：%s\n' $(( EPOCHREALTIME - from )) ${what[1,160]}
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
      看得见: document.visibilityState, 减弱动态效果: matchMedia('(prefers-reduced-motion: reduce)').matches,
      视频: [...document.querySelectorAll('video')].map((v) => [v.src.slice(-40), v.readyState, v.paused, v.muted, v.currentTime, v.error?.message]),
      rows: document.querySelectorAll('.item-row').length, status: document.querySelector('[role=status]')?.textContent ?? null,
      body: document.body?.innerText.slice(0, 200)}"
    [[ -n $shell_pid ]] && print -r -- "没通过时窗口里：$(ev "JSON.stringify($look)" 2>&1)" && window_photo
    print -r -- "后台的日志：$work/后台.log；外框的日志：$work/外框.log"
    # 收尾时关了后台会连着几行「连不上」，把有用的挤掉，不印；网页重开过的单独挑出来（待定第 144 张）
    grep '网页进程没了' $work/外框.log 2>/dev/null || true
    # 问了后台好几秒没回的那几句（Linux 上，没回的问话.mjs）：窗口一直转圈时，看得出是哪一句、卡在哪头
    grep '后台还没回：\|后台回了：' $work/外框.log 2>/dev/null | tail -8 || true
    grep -v '后台连接：\|后台还没回：\|后台回了：' $work/外框.log 2>/dev/null | tail -5 || true
  fi
  stop "$shell_pid"; shell_pid=""
  stop "$agent_pid"; agent_pid=""
  stop "$control_pid"; control_pid=""
  stop "$media_pid"; media_pid=""
  stop "$ai_pid"; ai_pid=""
  stop "$tg_pid"; tg_pid=""
  stop "$s3_pid"; s3_pid=""
  stop "$hang_pid"; hang_pid=""
  stop "$alone_pid"; alone_pid=""
  stop "$export_pid"; export_pid=""
  # 存钥匙的那两串：检查版存进钥匙串的都删掉（只删检查版自己那几组，用户 himind 的服务名不一样、碰不到），再收起 CI 另建的钥匙串
  if (( ${keyed[(Ie)$e2e_chain]} )); then
    # 检查版存进钥匙串的模型密钥（第 22 张工单）：只删检查版自己那一组，用户 himind 的那一组服务名不一样、碰不到
    for _ in {1..20}; do security delete-generic-password -s $keys_service >/dev/null 2>&1 || break; done
    for _ in {1..5}; do security delete-generic-password -s $tg_service >/dev/null 2>&1 || break; done
    for _ in {1..10}; do security delete-generic-password -s $bundle_id.backup >/dev/null 2>&1 || break; done  # 备份密码、服务器和对象存储的账号、还记着的旧密码
    security delete-generic-password -s $bundle_id.transcribe >/dev/null 2>&1 || true  # 语音识别的密钥（视频转文字第 01 张）
    # CI 里另建的钥匙串：换回原来的默认钥匙串和搜索名单，再删掉它（CI钥匙串.sh）
    ci_keychain_close
  fi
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

# CI 里存钥匙的那两串另建一个不上锁的临时钥匙串当默认的，完了换回（为什么、怎么换回见 CI钥匙串.sh）。用户的 Mac 上不走这里
if [[ ${GITHUB_ACTIONS:-} == true && $OSTYPE == darwin* ]] && (( ${keyed[(Ie)$e2e_chain]} )); then
  ci_keychain_open $work
  print -r -- "✓ CI 里另建了一个不上锁的临时钥匙串给检查版存密钥"
fi

source $here/小工具.sh
[[ $OSTYPE == darwin* ]] || source $here/Linux上.sh
e2e_from=$EPOCHREALTIME
source $here/开场.sh
printf '⏱ 开场 用了 %.1f 秒：等窗口 %.1f，等别的 %.1f\n' $(( EPOCHREALTIME - e2e_from )) $e2e_waited $e2e_slept
# 循环用的名字起得生僻，免得和各段里的撞上
for e2e_segment in ${=chains[$e2e_chain]}; do
  e2e_from=$EPOCHREALTIME e2e_waited=0 e2e_slept=0
  source $here/$e2e_segment.sh
  printf '⏱ %s 用了 %.1f 秒：等窗口 %.1f，等别的 %.1f\n' $e2e_segment $(( EPOCHREALTIME - e2e_from )) $e2e_waited $e2e_slept
done
print -r -- "✓ 全链路「$e2e_chain」这一串都过了（$SECONDS 秒）"
