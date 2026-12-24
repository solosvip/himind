#!/bin/zsh
# 插件检查一台机器上同时开几个浏览器跑（跑检查.sh 见到 HIMIND_PLUGIN_LANES 大于 1 就转到这里，GitHub 上用）：
#   HIMIND_PLUGIN_SHARE=2/3 HIMIND_PLUGIN_LANES=3 跑检查.sh   三台机器、每台三个浏览器：一共分九份，这台跑第 2、5、8 份
# 各份各用各的浏览器、临时目录、端口，互不相干；记录等跑完再整份印，不搅在一起。单元测试只由第一台的第一个浏览器跑一遍。
# 没过的那份再跑一回：过了的段不重来，这回过了算过、印一行「⚠ 偶发」（HIMIND_PLUGIN_KEEP_GOING 时是在看全有哪些没过，不再跑）。
set -uo pipefail
here=${0:A:h}
lanes=$HIMIND_PLUGIN_LANES
share=${HIMIND_PLUGIN_SHARE:-1/1}
n=${share%%/*} of=${share##*/}
[[ $lanes == <1-> && $share == <1->/<1-> ]] && (( n <= of )) || { print -r -- "✗ 写错了：第几份 $share、几个浏览器 $lanes"; exit 2; }
unset HIMIND_PLUGIN_LANES
work=$(mktemp -d /tmp/himind-plugin-lanes.XXXXXX)

# 跑第几个浏览器的那份：run_lane 第几个 记录文件 要不要跑单元测试
run_lane() {
  local lane=$1 log=$2 units=$3
  HIMIND_PLUGIN_SHARE=$(( n + (lane - 1) * of ))/$(( of * lanes )) \
    HIMIND_PLUGIN_UNITS=$units \
    HIMIND_PLUGIN_PASSED=$work/过了-$lane \
    HIMIND_PLUGIN_PORTS=$(( 21000 + lane * 100 )) \
    AGENT_BROWSER_SESSION=himind-plugin-check-$lane \
    zsh "$here/跑检查.sh" "$@[4,-1]" >$log 2>&1
}

typeset -A pid
trap 'kill ${(v)pid} 2>/dev/null; wait; exit 130' INT TERM
for (( lane = 1; lane <= lanes; lane++ )); do
  units=yes
  (( n == 1 && lane == 1 )) || units=no
  run_lane $lane $work/记录-$lane $units "$@" &
  started=$!  # zsh 里直接写 pid[$lane]=$! 存进去的是「$!」这两个字，要先过一道普通变量
  pid[$lane]=$started
done
missed=0
for (( lane = 1; lane <= lanes; lane++ )); do
  if wait ${pid[$lane]}; then
    print -r -- "━ 第 $lane 个浏览器"
    cat $work/记录-$lane
    continue
  fi
  print -r -- "━ 第 $lane 个浏览器没过"
  cat $work/记录-$lane
  if [[ -z ${HIMIND_PLUGIN_KEEP_GOING-} ]]; then
    print -r -- "━ 第 $lane 个浏览器再跑一回"
    run_lane $lane $work/再跑-$lane no "$@" && again=0 || again=$?
    cat $work/再跑-$lane
    if (( again == 0 )); then
      # 没有 ✗ 的是脚本自己停下的，说停在哪一行（不然这一条写着「插件「」」，看不出是哪段）
      what=$(grep -m1 '✗' $work/记录-$lane || grep -m1 '^停在 ' $work/记录-$lane || print 没说停在哪)
      print -r -- "⚠ 偶发：插件「${what[1,160]}」第一回没过，再跑一回过了"
      continue
    fi
  fi
  missed=1
done
rm -rf -- "$work"
(( missed == 0 )) || { print -r -- "✗ 插件有没过的（往上找 ✗）"; exit 1; }
