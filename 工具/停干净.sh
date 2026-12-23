# 停掉几个进程，连同它们起的所有进程（工具/跑检查.sh 被取消时用；小测试：停干净的测试.py）。用法：source 进来，stop_trees 进程号…
#
# 从上往下停：先按住父进程再数它的孩子，数全了一起发停的信号、一起放开。原来从最底下的停起：孩子一没，外面那层脚本当成「这一条跑完了」，
# 接着起下一条；名单早就数完了，新起的这些没人停，接着跑下去，挤着下一次检查。
# 有的脚本收到信号要收拾（全链路要换回默认钥匙串、关掉检查版），给 5 秒；到时还在的（不理会信号的也算）连同后来起的强行停。
# CI 取消时，从头一个信号到强行杀掉一共 10 秒，这里最多用六七秒
zmodload zsh/datetime

# 从上往下一层层数，数到哪层就先按住哪层（按住了就起不了新的），数完的放进 reply
hold_trees() {
  local -a layer=("$@")
  reply=()
  while (( $#layer )); do
    kill -STOP $layer 2>/dev/null
    reply+=($layer)
    layer=($(pgrep -P ${(j:,:)layer}))
  done
}

# 还没退的（退了、只等父进程收走的不算）放进 reply
still_there() { reply=($(ps -o pid=,stat= -p ${(j:,:)@} 2>/dev/null | awk '$2 !~ /^Z/ { print $1 }')) }

stop_trees() {
  local -a reply all
  local -F give_up
  (( $# )) || return 0
  hold_trees "$@"; all=($reply)
  kill -TERM $all 2>/dev/null
  kill -CONT $all 2>/dev/null
  give_up=$((EPOCHREALTIME + 5))
  while still_there $all; (( $#reply )); do
    (( EPOCHREALTIME < give_up )) || break
    sleep 0.2
  done
  (( $#reply )) || return 0
  hold_trees $reply
  kill -KILL $reply 2>/dev/null
  return 0
}
