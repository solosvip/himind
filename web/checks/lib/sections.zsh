# 一个检查脚本分成几段，每一段能放在不同机器上同时跑（最长的一串有多长，再多机器也快不过它）。
#   脚本开头：几段都要的准备（开页、装小工具、定名字），哪一段跑都先走一遍
#   if section 1 卡片墙; then
#   …（里面不缩进：很多行贴着行宽，缩两格就超了）
#   no_page_errors "图文：卡片墙"
#   fi
# 每一段从刚开的页面起：要什么自己备，不靠前一段留下什么；自己末尾查一遍页面没报错。
# 段号从 1 起一个不跳。入口照这些行自动把脚本拆成 脚本名.1、脚本名.2……各成一串，名单里照旧只写脚本名，新加一段不会漏跑。

# 名单里的串拆成段：放进 split_chains。几个脚本连成一串的不拆（后面的用前面留下的）
split_sections() {
  local chain n i
  local -a marks wanted
  split_chains=()
  for chain in "$@"; do
    # 由 zsh 自己读：一个脚本起一回 sed，近百个就要半秒
    marks=(${(M)${(f)"$(<$here/${chain%% *}.sh)"}:#if section <-> *; then})
    marks=(${${marks#if section }%% *})
    n=$#marks
    if (( n == 0 )); then split_chains+="$chain"; continue; fi
    [[ $chain != *" "* ]] || { print -r -- "✗ ${chain%% *}.sh 分了段，就不能再和别的连成一串：$chain"; return 1; }
    wanted=({1..$n})
    [[ "$marks" == "$wanted" ]] || { print -r -- "✗ $chain.sh 的段号要从 1 起一个不跳，现在是：$marks"; return 1; }
    for (( i = 1; i <= n; i++ )); do split_chains+="$chain.$i"; done
  done
}

# 跑名单里的一项：脚本名，或 脚本名.第几段
source_section() {
  section_wanted="" section_ran=""
  [[ $1 != *.<-> ]] || section_wanted=${1##*.}
  source $here/${1%.<->}.sh
  # 分了段的脚本里，函数少给一个参数时 zsh 丢下后半段、带着不是 0 的数回到这里，却不停：
  # 「底下的框」有两段从 v0.4.895 到 v0.4.921 只查了开头几条，一直算过
  local code=$?
  (( code == 0 )) || { print -r -- "✗ $1 停在半路，后面的都没查（为什么见上一行）"; return 1; }
  # 一段都没轮上就是一条没查，不能当成过了
  [[ $section_wanted == $section_ran ]] || { print -r -- "✗ ${1%.<->}.sh 里没有第 $section_wanted 段"; return 1; }
}

# 轮到的是不是这一段
section() {
  [[ -n $section_wanted ]] || { print -r -- "✗ 这个脚本分了段，要写跑第几段：脚本名.$1"; exit 1; }
  [[ $section_wanted == $1 ]] || return 1
  section_ran=$1
  print -r -- "—— 第 $1 段：${*[2,-1]}"
}
