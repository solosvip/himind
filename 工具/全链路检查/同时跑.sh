#!/bin/zsh
# GitHub 的机器上跑全链路的几串：苹果机器上在真窗口里走，Linux 上由桥替外框（跑检查.sh）。一台机器上几路同时跑，一路里的几串挨个跑。插件连真后台在 Linux 上跑，不在这里。
#   工具/全链路检查/同时跑.sh 1/2          两台里的第一台：跑下面 machines 第一行写的
#   工具/全链路检查/同时跑.sh 窗口 备份     调的时候用：自己写这台跑哪几路（写法同 machines）
# 编 Swift、打包检查版、编检查用的图，一台只做一回（编好的外框、后台在哪可以由 HIMIND_SWIFT_BIN 给）。
# 哪一份先跑完，先把它的记录整段印出来，不和别的混在一起。
# 没过的等各路都跑完、机器空下来再单独跑一回：过了算过，但大声标出来（⚠）；两回都没过才算没过。
set -u
export PYTHONDONTWRITEBYTECODE=1
zmodload zsh/datetime
here=${0:A:h}
root=${here:h:h}
cd $root

# —— 几台机器怎么分：一行一台，一路一路用空格隔开，一路里挨个跑的几份用 + 连着。照量的用时摆（⏱ 那几行），让两台差不多同时完。
# 一份是全链路的一串（跑检查.sh 的 chains）。
# 每一份在哪台只写在这里，工作流只说「第几台」；下面 whole 核对一份不多一份不少，新加了一串忘了摆进来，每台都停下来说。
machines=(
  "窗口 AI和手机"
  "备份 各来源"
)
# Linux 上一台四个核，几串多半在等，能同时跑三四路；三串备份各自先备一回份，是为了能同时跑
[[ $OSTYPE == darwin* ]] || machines=("资料 AI和手机" "备份恢复 备份网页 备份到服务器")

whole() {
  local all=(${(s:+:)${(j:+:)${=machines}}}) want=() one
  want=(${(f)"$(zsh $here/跑检查.sh 有哪几串)"})
  (( $#want )) || { print -r -- "✗ 跑检查.sh 没说出有哪几串"; return 1; }
  # 不靠排序比：Mac 上中文排起来不分先后，同一批名字两回排出来能不一样
  local wrong=() mine
  for one in $want; do mine=(${(M)all:#$one}); (( $#mine == 1 )) || wrong+="$one 摆了 $#mine 回"; done
  for one in $all; do (( ${want[(Ie)$one]} )) || wrong+="没有「$one」这一份"; done
  (( ! $#wrong )) || { print -r -- "✗ 工具/全链路检查/同时跑.sh 的 machines 摆得不对（每一份要正好摆一回）：${(j:；:)wrong}"; return 1; }
}
(( $# )) || { print -r -- "用法：工具/全链路检查/同时跑.sh 1/2，或者自己写几路：窗口 AI和手机"; exit 2; }
if [[ $# == 1 && $1 == <1->/<1-> ]]; then
  whole || exit 1
  [[ ${1#*/} == $#machines ]] || { print -r -- "✗ 工作流开了 ${1#*/} 台，machines 里摆的是 $#machines 台：两边要一样，不然有几份没人跑"; exit 1; }
  (( ${1%/*} <= $#machines )) || { print -r -- "✗ 没有第 ${1%/*} 台"; exit 1; }
  set -- ${=machines[${1%/*}]}
fi
# 苹果机器上这两对都不能分在同时跑的两路里（为什么见 跑检查.sh「存钥匙的」）
apart=("AI和手机 备份" "窗口 各来源")
[[ $OSTYPE == darwin* ]] || apart=()
for pair in $apart; do
  holders=()
  for lane in "$@"; do
    for part in ${(s:+:)lane}; do (( ${${=pair}[(Ie)$part]} )) && { holders+=$lane; break; }; done
  done
  (( $#holders < 2 )) || { print -r -- "✗ 「${pair/ /」和「}」不能同时在一台机器上跑：放进同一路，或者分到两台"; exit 2; }
done

work=$(mktemp -d /tmp/himind-e2e-machine.XXXXXX)
export HIMIND_E2E_READY=$work/备好的
mkdir $HIMIND_E2E_READY $work/记录 $work/结果
from=$EPOCHREALTIME
took() { printf '%.0f' $(( EPOCHREALTIME - $1 )); }

if [[ -z ${HIMIND_SWIFT_BIN-} ]]; then
  for product in Shell Agent; do
    swift build --package-path app --product $product || { print -r -- "✗ Swift 没编成（$product）"; exit 1; }
  done
  export HIMIND_SWIFT_BIN=$(swift build --package-path app --show-bin-path)
  print -r -- "⏱ 编 Swift 用了 $(took $from) 秒"
fi
zsh $here/准备.sh $HIMIND_E2E_READY || exit 1

# 一路：挨个跑，每份的记录、退出码和用时各写一份
run_lane() {
  local part start code
  for part in ${(s:+:)1}; do
    start=$EPOCHREALTIME
    zsh $here/跑检查.sh $part >$work/记录/$part 2>&1 && code=0 || code=$?
    print -r -- "$code $(took $start)" >$work/结果/$part.写着
    mv $work/结果/$part.写着 $work/结果/$part
  done
}
# 处理器忙不忙，一秒记一行：满着的秒数多，就是同时跑的太多了；闲着多，还能再多跑几路
iostat -n 0 -C -w 1 >$work/处理器.log 2>/dev/null &  # 只有苹果机器上有这一种
busy_pid=$!
lane_pids=()
for lane in "$@"; do run_lane $lane & lane_pids+=$!; done
trap 'kill $lane_pids $busy_pid 2>/dev/null; exit 143' INT TERM

parts=(${(s:+:)${(j:+:)@}})
shown=() lost=() said=()
while :; do
  alive=0
  for pid in $lane_pids; do kill -0 $pid 2>/dev/null && alive=1; done
  for part in $parts; do
    [[ -e $work/结果/$part ]] && (( ! ${shown[(Ie)$part]} )) || continue
    shown+=$part
    read code secs <$work/结果/$part
    print -r -- "━━ $part：$secs 秒（开跑后第 $(took $from) 秒跑完）"
    cat $work/记录/$part
    said+="$part $secs 秒"
    (( code == 0 )) || lost+=$part
  done
  (( alive )) || break
  sleep 0.5
done
kill $busy_pid 2>/dev/null
# 头一行是开机以来的平均，不算
awk '$1 ~ /^[0-9]+$/ && ++n > 1 { idle += $3; if ($3 < 10) full++; m++ }
  END { if (m) printf "━━ 处理器：平均忙 %d%%，%d 秒里有 %d 秒是满的\n", 100 - idle / m, m, full }' $work/处理器.log
for part in $parts; do
  (( ${shown[(Ie)$part]} )) || { print -r -- "✗ $part 没跑完：管它的那一路半路没了"; lost+=$part; }
done

still=()
for part in $lost; do
  print -r -- "━━ $part 第一回没过，单独再跑一回"
  start=$EPOCHREALTIME
  if zsh $here/跑检查.sh $part; then
    print -r -- "⚠ 偶发：全链路「$part」第一回没过，单独再跑一回过了（$(took $start) 秒）"  # 工具/跑检查.py 照这行挂到检查页上
  else
    still+=$part
  fi
  said+="$part 再跑一回 $(took $start) 秒"
done
print -r -- "━━ 用时：${(j:；:)said}；连同编 Swift 和打包一共 $(took $from) 秒"
if (( $#still )); then print -r -- "━━ 没通过：${(j:、:)still}"; exit 1; fi
rm -rf -- $work
print -r -- "━━ 全部通过"
