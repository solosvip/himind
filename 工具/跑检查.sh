#!/bin/zsh
# 全部检查的统一入口。提交前钩子跑「快」，CI 跑不写名字时的全部部分（见 .github/workflows/检查.yml）。
#   工具/跑检查.sh                 规则、插件、网页、应用、后台规模、插件连真后台、全链路（网页带着网页规模）
#   工具/跑检查.sh 新原型 原型      只跑列出的部分；两版原型已定稿不再改，要看它们还好不好时写名字跑
#   工具/跑检查.sh 快               提交前用：查这次要提交的文件，再跑检查脚本和插件的小测试（几秒钟）
#   工具/跑检查.sh 按改动 [版本]     CI 用：和那个版本（默认 origin/main）比改了哪些文件，照 工具/按改动挑检查.txt 只跑涉及的部分
# 各部分：
#   规则    工具/提交前检查.py --all：DESIGN.md 令牌区的写法、新原型样式里写死的值、快捷键写法这些 himind 自己的规矩；
#           再跑 工具/ 里所有「…的测试.py」（查样式、提交前检查这些检查脚本自己对不对）
#           最后跑护栏套件 scripts/check.py --base origin/main：从分叉起逐个提交查行数、行宽、密钥，文档登记、规则文件、
#           会话钩子登记、锁约定，再跑套件自己的测试（tests/guard/）
#   插件    浏览器插件/检查/跑检查.sh：单元测试，加后台浏览器里对着仿推特页面点完整流程（插件对着假后台）
#   网页    web/ 的 npm run check（web/checks/check.sh）：先打包，再让类型检查、模块边界、小测试和后台浏览器里接假外框点一遍同时跑（依赖没装或 package-lock.json 变了先 npm ci）
#   网页规模  跟着「网页」走：X 列表接十万条，快速滚动每帧多快、不露白，时间轴跳到深处多快（web/checks/listScale.sh），量速度的，等机器空下来再跑
#   应用    app/ 的 swift test：外框、后台、共用三块的检查；只许引用 Package.swift 里写明依赖的模块
#           包含列表消息样例、旧收藏补齐、图片通知与路径边界，以及 3000 条回话、40 张并发取图的速度
#           普通用例同时跑、最多 6 条（各组要依次的自己标 .serialized）；推送、3000 条计时在它们跑完以后各起一个进程依次跑，机器空着时量才准
#   外框    只跑「应用」里外框那块的检查（ShellTests）：按改动挑时只改了外框才挑它，这时后台、共用的检查用不着跑（外框的检查只依赖外框）；
#           和「应用」一起写时只跑「应用」
#   链接补全  只跑后台收链接的本地假接口回归（已包含在「应用」和全部检查里）
#   后台规模  十万条编造收藏，真实本地接口的中位数、P90 和回话大小；索引后的 P90 必须在审定门槛内；
#           五十万条编造的中英文混排搜关键词：搜到的和原文逐条一致，第一屏多在 0.1 秒内（SearchScaleTests）
#           备份碰到大资料库（BackupScaleTests，第 1 段第 44 张，本来就是一百万；单独一个进程，量内存时不和别的挤）：还原核对一百万行清单边读边比、内存涨不过 48 MB，演练抽收藏 0.05 秒内
#           不怕挤的一半（造五十万条、逐条核对，备份的这项）在同时跑的那段先跑，检查结果里叫「规模准备」；量速度的等机器空下来再跑
#   百万条  按需跑、发布前必跑，不在不写名字的全部检查里（第 1 段第 38 张工单）：「后台规模」两项都换成一百万条，
#           再打包网页、在后台浏览器里只跑 web/checks/listScale.sh，假外框接一百万条
#   插件连真后台  同「插件」那套流程，插件对着真的 himind 后台（临时资料库、空端口），看收下的东西对不对
#   全链路  工具/全链路检查/跑检查.sh：打一个检查版 himind，在它真的窗口里看存一条出现、后台没开有提示、起来后恢复、详情里的原图和动图放得出
#   新原型  新原型/检查/跑检查.sh
#   原型    原型/检查/跑检查.sh
#   安装签名  本机有 Developer ID 时额外跑：签名检查版，在临时位置安装升级，不登记登录项
# 任何一部分没过，退出码是 1，但会把列出的部分都跑完，最后汇总。
set -u
root=${0:A:h:h}
cd "$root"
# 编译和检查留在临时文件夹里的旧东西，在旁边扫一遍，不等它
nice -n 20 python3 工具/扫旧临时.py >/dev/null 2>&1 &!

# 工具/ 里所有「…的测试.py」，写了名字的只跑那几个：通过时安静，没过的把结果打出来、记一笔
tool_tests() {
  local t failed=0 names=() out all=(工具/*的测试.py)
  for t in ${@:-$all}; do
    names+=${t:t:r}
    # 没过就印这一回的输出，不再跑第二回：原来静悄悄重跑一回给人看，偶发的第二回过了，印出来的是过了的那回，
    # 看不出第一回为什么没过（待定第 85 张，2026-12-02 #280）
    # 先清掉 GIT_ 开头的环境变量再跑：git 提交时跑提交前检查，会带上「仓库在哪、暂存区在哪」（GIT_DIR、GIT_INDEX_FILE），
    # 小测试在临时目录里造仓库时被它带偏，git 命令落到真仓库上（2026-12-03 改了主仓库的配置、挪了分支，见 v0.4.322）
    out=$(unset -m 'GIT_*'; python3 $t 2>&1) || { print -r -- "✗ ${t:t} 没过："; print -r -- $out; rule_failed $t; failed=1; }
  done
  (( failed == 0 )) && print -r -- "检查脚本的小测试通过：${(j:、:)names}"
  return failed
}

# 「规则」：三样都跑完再说哪样没过；没过的记进 $work/规则没过，单独再跑一回时只跑记着的（retry_part）。
# 原来前面一样没过，后面的就不跑了，重跑又从头来：一条掐时间的小测试没过，要陪着跑两遍全部小测试
rule_failed() { [[ -z ${work-} ]] || print -r -- $1 >>$work/规则没过; }
rules() {
  local failed=0 tests=(${@:#(提交前检查|护栏)})
  if (( $# == 0 || ${@[(Ie)提交前检查]} )); then python3 工具/提交前检查.py --all || { rule_failed 提交前检查; failed=1; }; fi
  if (( $# == 0 || $#tests )); then tool_tests $tests || failed=1; fi
  if (( $# == 0 || ${@[(Ie)护栏]} )); then python3 -B scripts/check.py --base origin/main || { rule_failed 护栏; failed=1; }; fi
  return failed
}

# 跑 Swift 检查一律只跑不编（编在最前面统一做完，见下面「编Swift」），也不抢编译目录的锁：
# SwiftPM 的 swift test 跑多久就锁多久，即便 --skip-build，同时跑的另一个 swift test 得干等前一个全跑完
# （2026-12-02 本机量：前一个跑三分钟时，后一个不带 --ignore-lock 等了 177 秒，带上 5 秒跑完；CI 里规模准备因此从 100 秒拖到 424 秒）。
# --ignore-lock 是 SwiftPM 没写进帮助的选项；哪天换的 Xcode 不认了，swift test 会直接报不认识的选项、这一段没过，不会悄悄变慢——到时去掉它，接受排队
swift_run=(swift test --skip-build --ignore-lock)

# 网页规模（2026-12-02 用户要求极致优化 CI）：量网页这一边的速度，等机器空下来单独跑 listScale.sh。原来放在网页第 3 路里和别的几路同时跑，
# 机器挤时快速滚动每帧 92 毫秒、超了 40 毫秒的门槛，整路从头重跑多花两分多钟（#289 的 CI）。打包好的网页用「网页」那一段打的；单独跑它时自己先打包
web_scale() (
  cd web || exit 1
  (( ${parts[(Ie)网页]} )) || npm run -s build || exit 1
  HIMIND_SCALE=100000 zsh checks/browserCheck.sh
)

# 一百万条：后台两项、网页一项都跑完再说哪项没过（搜索的先逐条核对、留下造好的，量第一屏的接着用）
million() {
  local failed=0
  (cd app && HIMIND_LIST_SCALE=1 HIMIND_SCALE_COUNT=1000000 HIMIND_SCALE_KEEP=$work/规模 "${swift_run[@]}" --filter 'SearchScaleTests/matches') || failed=1
  (cd app && HIMIND_LIST_SCALE=1 HIMIND_SCALE_COUNT=1000000 HIMIND_SCALE_KEEP=$work/规模 SWT_EXPERIMENTAL_MAXIMUM_PARALLELIZATION_WIDTH=1 "${swift_run[@]}" --filter 'ListScaleTests|SearchScaleTests/firstScreen') || failed=1
  (cd web && { [[ node_modules/.package-lock.json -nt package-lock.json ]] || npm ci --no-audit --no-fund; } && npm run -s build &&
    HIMIND_SCALE=1000000 zsh checks/browserCheck.sh) || failed=1
  return failed
}

# 后台规模分两段（2026-12-02 用户要求极致优化 CI）：原来整段放在最后机器空着时跑，两分多钟里大半只用一个核在造五十万条、建索引。
# 规模准备：不怕挤的放到同时跑的那段——搜索的逐条核对（连造数据、建索引，造好的留在 $work/规模 给量第一屏的用），
#   备份的单独一个进程（它量整个进程占的内存，和别的一起跑会把别人造数据的内存算进来；另外那项抽收藏量到 1 毫秒，门槛 50 毫秒，不怕挤）。
# 后台规模：量速度的等机器空下来再跑——列表十万条的 P90、搜索第一屏，一个进程，一条量完再量下一条（SWT_…WIDTH=1）：
#   两条同时跑时，列表量 P90 正赶上搜索在造五十万条，量四回都超、白等两分多钟后没过（2026-12-02 #287 的 CI）。
scale_prepare() {
  local failed=0
  (cd app && HIMIND_LIST_SCALE=1 HIMIND_SCALE_KEEP=$work/规模 "${swift_run[@]}" --filter 'SearchScaleTests/matches') || failed=1
  (cd app && HIMIND_LIST_SCALE=1 "${swift_run[@]}" --filter BackupScaleTests) || failed=1
  return $failed
}
backend_scale() {
  (cd app && HIMIND_LIST_SCALE=1 HIMIND_SCALE_KEEP=$work/规模 SWT_EXPERIMENTAL_MAXIMUM_PARALLELIZATION_WIDTH=1 "${swift_run[@]}" --filter 'ListScaleTests|SearchScaleTests/firstScreen')
}

# 系统临时文件夹里 himind 的检查留下的（待定第 68 张）：正开着的后台、别处正在跑的检查的不算
temporary_names() {
  local name
  for name in ${TMPDIR:-$(getconf DARWIN_USER_TEMP_DIR)}/(himind|semantic)-*(N:t); do
    [[ $name == himind-后台-* || $name == himind-检查版* ]] && continue
    [[ $name == himind-tests-<-> ]] && kill -0 ${name##*-} 2>/dev/null && continue
    print -r -- $name
  done
}

# Swift 在分路以后由「后台」那一路先统一编好（编Swift，见下面），这里只跑不编
swift_checks=(python3 ../工具/盯着跑.py 180 -- "${swift_run[@]}")

application_tests() (
  cd app || exit 1
  # 经「盯着跑」跑（第1段施工第 48 张）：一行一行写进日志；3 分钟一行输出都没有，印出卡在哪条测试、停掉这一段
  # 普通用例同时跑：一条一条排队时 551 条要 15 分钟，大半时间在等 restic、等超时，机器闲着（2026-12-01 用户要求优化 CI）。
  # 同一时间最多 6 条：不限的话几百条一起放出去，各自的假后台抢不到线程，10 秒等不到回话；
  # CI 虚拟机（4 核）量过：一条一条 886 秒，最多 4 条 274 秒、6 条 208 秒、8 条 188 秒，都全过；6 条给机器留点余量。
  # 别往上加：10 条时有的检查 5 秒都轮不上线程（内存统筹「叫转文字让路」那条），机器扛不住，不是检查写得紧。
  # 这个开关 Swift 写着「试验中」：哪天换的 Xcode 不认了，会变回不限，表现是一大片「秒没等到回话」，到时换成新的写法。
  # 同一组里真要依次跑的（共用一个假后台、改全局设置的）在组上标 .serialized；量速度的两样不在这里，见 application_speed。
  # 写「外框」（application_tests 外框）时只跑外框那块（ShellTests）：它只依赖外框，只改了外框时后台、共用的检查用不着跑
  # 每条的结果写进 应用-swift-testing.xml、外框-swift-testing.xml（--xunit-output 自己在名字后面加 -swift-testing）：第一回没过的，照它只重跑没过的那几条（retry_part）
  local name=应用 only=(--skip 'WindowRoutesTests.pushesNewItems|ListPageSpeedTests') report=()
  [[ ${1-} == 外框 ]] && { name=外框; only=(--filter '^ShellTests\.'); }
  [[ -n ${work-} ]] && report=(--xunit-output $work/$name.xml)
  SWT_EXPERIMENTAL_MAXIMUM_PARALLELIZATION_WIDTH=6 "${swift_checks[@]}" $only $report
)

# 从测试结果里找出没过的那几条，拼成 swift test --filter 认的式子（「组名/函数名()」，几条用 | 连）；一条都找不出印空的
failed_tests_filter() {
  [[ -s $1 ]] || return 0
  python3 - $1 <<'EOF'
import re, sys, xml.etree.ElementTree as ET
names = sorted({re.escape(c.get('classname', '').split('.')[-1] + '/' + c.get('name', ''))
                for c in ET.parse(sys.argv[1]).iter('testcase') if c.find('failure') is not None or c.find('error') is not None})
print('|'.join(names))
EOF
}

# 「应用」里量时间的两样（推送、3000 条计时）：机器空着时量才准，等别的几路都跑完再各起一个进程依次跑（安静的那一段）
application_speed() (
  cd app || exit 1
  "${swift_checks[@]}" --filter WindowRoutesTests.pushesNewItems &&
    "${swift_checks[@]}" --no-parallel --filter ListPageSpeedTests
)

# 后台检查在系统临时文件夹里留下的（待定第 68 张）：开跑前记一份，全部跑完再比
temporary_left() {
  local after=(${(f)"$(temporary_names)"})
  local left=(${after:|temporary_before})
  (( $#left == 0 )) || { print -r -- "✗ 检查跑完在系统临时文件夹里留下了 $#left 个：${(j:、:)left[1,5]}。建临时文件一律用 TestTemp.root（app/Tests/AgentTests/Support）"; return 1; }
}

if [[ ${1-} == 快 ]]; then
  python3 工具/提交前检查.py || exit 1
  tool_tests || exit 1
  node --test 浏览器插件/检查/单元测试.mjs 浏览器插件/检查/公众号单元测试.mjs >/dev/null 2>&1 || { node --test 浏览器插件/检查/单元测试.mjs 浏览器插件/检查/公众号单元测试.mjs; exit 1; }
  print -r -- "插件的小测试通过"
  exit 0
fi

typeset -A command=(
  规则   "rules"
  插件   "HIMIND_PLUGIN_PASSED=\$work/插件过了 zsh 浏览器插件/检查/跑检查.sh"
  网页   "(cd web && { [[ node_modules/.package-lock.json -nt package-lock.json ]] || npm ci --no-audit --no-fund; } && npm run -s check)"
  网页规模 "web_scale"
  应用   "application_tests"
  外框   "application_tests 外框"
  链接补全 "(cd app && swift test --explicit-target-dependency-import-check error --filter XLink)"
  后台规模 "backend_scale"
  百万条 "million"
  插件连真后台 "HIMIND_PLUGIN_PASSED=\$work/插件连真后台过了 zsh 浏览器插件/检查/跑检查.sh 真后台"
  全链路 "zsh 工具/全链路检查/跑检查.sh"
  新原型 "zsh 新原型/检查/跑检查.sh"
  原型   "zsh 原型/检查/跑检查.sh"
  安装签名 "zsh 工具/安装签名检查.sh"
)
remember=()
if [[ ${1-} == 按改动 ]]; then
  base=${2:-origin/main}
  picked=("${(@f)$(python3 工具/按改动挑检查.py $base)}")
  parts=(${=picked[1]})
  (( $#parts )) || { print -r -- "按改动挑没挑出东西：${(j:；:)picked}"; exit 2; }
  print -r -- "━━ 按改动挑（和 $base 比）：跑 ${(j:、:)parts}（${(j:；:)picked[2,-1]}）"
  [[ -n ${GITHUB_ACTIONS-} ]] && remember=($parts)
else
  parts=("$@")
  (( $#parts )) || parts=(规则 插件 网页 应用 后台规模 插件连真后台 全链路)
fi
# —— 几路同时跑（2026-12-02 用户要求极致优化 CI；虚拟机只给 4 核 16 GB）。原来一段接一段：网页那几路大半在等动画、提示条，
# 后台检查在吃 CPU，全链路在等真窗口，排着队白等，两边都改的 PR 要 17 分钟。
# 同一路里的依次跑，各路同时跑：swift test 都放「后台」一路（swift test 跑多久就锁编译目录多久，两个同时跑，后一个干等前一个跑完）；
# 量速度的（后台规模、应用里的推送和 3000 条计时、网页规模、百万条）放在「安静」那一段，等别的几路都跑完、机器空下来再跑，量才准。
# 同时跑那段 4 个核本来就满，往里塞吃 CPU 的活，掐时间的检查就偶发没过。后台规模造五十万条那半段（规模准备）是先有了
# 「第一回没过的单独再跑一回」才挪进来的（v0.4.287）；挪进来以后碰上的偶发，量速度的挪去安静那段（网页规模），别的逐条改得不怕挤。网页多开一个浏览器（四个同时跑）没做，同理；不跑 Swift 那几部分时才多开（见下面「网页开几个浏览器」）。
# 网页依赖（npm ci）在分路以前装好：两路同时装同一份会装坏。全链路打包自己的网页另放一处，不碰网页检查正在用的 web/dist。
# 每路的记录先写进临时文件夹，哪一路先跑完先把它整段印出来；每段后面印一行用了几秒（⏱），看得出慢在哪、照它再分。
typeset -A line_of=(
  规则 其它  插件 其它  插件连真后台 其它  新原型 其它  原型 其它
  网页 网页
  编Swift 后台  应用 后台  外框 后台  链接补全 后台  安装签名 后台  规模准备 其它
  全链路 窗口
  量速度 安静  后台规模 安静  网页规模 安静  百万条 安静
)
command[量速度]="application_speed"
command[编Swift]="swift_build_once"
command[规模准备]="scale_prepare"
# 「应用」带着它量速度的两样；「后台规模」带着它不怕挤的那一半（规模准备，见 scale_prepare）
(( ${parts[(Ie)应用]} )) && parts+=(量速度)
# 「应用」里已经有外框那块，两个都写了只跑「应用」
(( ${parts[(Ie)应用]} )) && parts=(${parts:#外框})
(( ${parts[(Ie)后台规模]} )) && parts+=(规模准备)
# 「网页」带着它量速度的那一样（网页规模，见 web_scale）
(( ${parts[(Ie)网页]} && ! ${parts[(Ie)网页规模]} )) && parts+=(网页规模)
# 内容一个字不差、已经过了的部分不跑第二遍（工具/一起查.py）：几件接成一串一起查过的，和没过、到点被停掉以后原样重跑的。
# 只在 CI 里认；每一回过了哪几部分在最后记下（remember_passed）
if (( $#remember )); then
  remember=($parts)
  left=("${(@f)$(python3 工具/一起查.py 还要跑 $parts)}")
  parts=(${=left[1]})
  (( $#parts )) || { print -r -- "✗ 一起查.py 没说还要跑哪几部分"; exit 2; }
  (( $#left > 1 )) && print -r -- "━━ ${(j:；:)left[2,-1]}"
fi
# 用到编出来的 Swift 的几部分。SwiftPM 编、跑检查时一直锁着编译目录（app/.build），swift test 跑多久就锁多久：
# 同时跑的几路各自去编，就得排队等后台检查全跑完（2026-12-02 CI 里全链路、插件连真后台因此从 2 分钟拖到 7 分钟）。
# 所以分路以后「后台」那一路先统一编一次（外框、后台、检查都编好），编好了写下程序在哪；
# 别的路跑到这几部分时等它编好，经 HIMIND_SWIFT_BIN 拿编好的程序，不再叫 swift build（打包应用.sh、全链路、插件连真后台都认这个）
swift_parts=(应用 外框 链接补全 后台规模 规模准备 百万条 插件连真后台 全链路 量速度)
for part in $parts; do (( ${swift_parts[(Ie)$part]} )) && { parts=(编Swift $parts); break; }; done
# 网页开几个浏览器：这回不跑 Swift 那几部分（只改网页、网页检查的 PR 多半如此）时开 6 个，跑就照旧 3 个（2026-12-02 用户要求极致优化 CI）。
# 网页的检查大半在等动画、提示条、回话，不在算：只跑网页时 3 个浏览器 CPU 还闲八成。在 CI 虚拟机里（4 核）只跑网页量的：
# 3 个约 240 秒、4 个 187 秒、5 个 160 秒、6 个 146 秒（CPU 闲三成，38 串一次全过）；再往上卡在最长的那一串（零件页三个连着，120 秒）。
# 跑 Swift 那几部分时 4 个核本来就满，多开只会更挤、掐时间的检查偶发没过（见上面「网页多开一个浏览器」）。自己写了 HIMIND_WEB_LANES 的照写的
if (( ${parts[(Ie)网页]} && ! ${parts[(Ie)编Swift]} )) && [[ -z ${HIMIND_WEB_LANES-} ]]; then
  export HIMIND_WEB_LANES=6
fi
for part in $parts; do
  [[ -n ${command[$part]-} ]] || { print -r -- "不认识的部分：$part（可选：规则 插件 网页 网页规模 应用 外框 链接补全 后台规模 百万条 插件连真后台 全链路 安装签名 新原型 原型 快 按改动）"; exit 2; }
done
(( ${parts[(Ie)应用]} || ${parts[(Ie)外框]} )) && temporary_before=(${(f)"$(temporary_names)"})
work=$(mktemp -d /tmp/himind-run-check.XXXXXX)
# 网页半路加开（web/checks/browserCheck.sh 的「半路加开」）：跑 Swift 那几部分时网页先开 3 个浏览器，别的几路都跑完、机器空出来了，
# 下面写下这个文件，网页还没人领的串再加开到 6 个去领（2026-12-02 用户要求极致优化 CI：全套跑时别的几路 280 秒左右跑完，网页 3 个浏览器还要再跑 80 秒）。
# 已经是 6 个（不跑 Swift 那几部分）、自己写了 HIMIND_WEB_LANES 的不加开
if (( ${parts[(Ie)网页]} )) && [[ -z ${HIMIND_WEB_LANES-} ]]; then export HIMIND_WEB_MORE=$work/别的路跑完了; fi
# 检查被取消（CI 取消时发 SIGINT、SIGTERM，本机按 Ctrl-C；第1段施工第 48 张）：停掉正在跑的几路连同它们起的进程，后面的不跑了。
# 各路都放到后台再 wait：zsh 等前台命令时收到信号要等命令跑完才处理，wait 却能马上被打断
source 工具/停干净.sh
cancelled=0
# 记下这一回过了哪几部分（工具/一起查.py）：全过了连接在里面的分支一起记，没全过的只记这一版自己，重跑时只跑剩下的
remember_passed() {
  (( $#remember )) || return 0
  local passed=(${(u)${(f)"$(cat $work/过了 2>/dev/null)"}}) lost=(${(f)"$(cat $work/没过 2>/dev/null)"})
  passed=(${${passed:|lost}:#编Swift})  # 编Swift 不是一部分检查，用到时每回都编
  (( $#passed )) || return 0
  python3 工具/一起查.py 记下 "${(j: :)remember}" $passed
}
# 被停掉时先记下过了的，再停：检查机从头一个信号到强行杀掉一共等 10 秒，停干净就要五六秒
on_cancel() {
  (( cancelled )) && return
  cancelled=1
  : >$work/取消了
  remember_passed
  stop_trees $(pgrep -P $$)
}
trap on_cancel INT TERM
# 被取消时把还没跑完的几路已经写下的记录印出来：CI 到点（检查.yml 的 timeout-minutes）被停掉时，看得出卡在哪
cancel_exit() {
  local line
  for line in ${(k)line_pid}; do print -r -- "━ 「$line」这一路没跑完，已经印出来的："; cat $work/$line.log; done
  print -r -- "━━ 检查被取消：停在「$1」，后面的不跑了"; rm -rf $work; exit 130
}

# 编一次 Swift，编好了在 编好了 里写下程序在哪；没编成留下 没编成，等着的几路就不跑了
swift_build_once() {
  if (cd app && swift build --build-tests --explicit-target-dependency-import-check error) && swift build --package-path app --show-bin-path >$work/编好了.写着; then
    mv $work/编好了.写着 $work/编好了
  else
    touch $work/没编成; return 1
  fi
}
# 等「后台」那一路编好 Swift（编Swift 必在后台那一路最前面），拿到编好的程序放在哪
wait_built() {
  until [[ -e $work/编好了 || -e $work/没编成 ]]; do sleep 0.5; done
  [[ -e $work/编好了 ]] || return 1
  export HIMIND_SWIFT_BIN=$(<$work/编好了)
}

# 一路：依次跑这几段，没过的记进 没过 那个文件
run_line() {
  local part start
  for part in "$@"; do
    print -r -- "━━ $part"
    if [[ $part != 编Swift ]] && (( ${swift_parts[(Ie)$part]} )) && ! wait_built; then
      print -r -- "✗ Swift 没编成（看「后台」那一路的「编Swift」），$part 没跑"; print -r -- $part >>$work/没过; continue
    fi
    start=$SECONDS
    if ! eval "${command[$part]}"; then
      print -r -- $part >>$work/没过
    elif [[ ! -e $work/取消了 ]]; then  # 被停掉的那几段不管退出码是几，都不算过
      print -r -- $part >>$work/过了
    fi
    print -r -- "⏱ $part 用了 $((SECONDS - start)) 秒"
  done
}

# —— 第一回没过的，单独再跑一回（2026-12-02 用户定）：几路同时跑、4 个核全满时，掐时间的检查偶发没过（大约每三四次碰上一回），
# 一碰上就整次重跑，要再等 9 分多钟。这里只重跑没过的：应用只重跑没过的那几条测试（照 应用-swift-testing.xml），规则只重跑没过的那几个脚本，插件从没过的那一段接着跑，别的部分整段重跑；
# 网页在它自己里面重跑没过的那几串（web/checks/browserCheck.sh），这里不再整段重跑；Swift 没编成的不是偶发，不重跑。
# 同时跑的几路都跑完、机器空下来再重跑，量速度的那几样没过就紧接着重跑（还是空着的）。再跑一回过了算过，
# 但最后大声标出来（⚠；CI 里还在 PR 的检查页挂一条提醒，并留下这回的现场），照规矩记一张待定；两回都没过才算没过
# 重跑的是哪几条、哪几个脚本、从哪一段起，记进 $work/重跑了（HIMIND_RERAN），写进那条提醒：数偶发时不用下日志就知道是谁
flaky=()
retry_part() {
  local part=$1 filter only
  export HIMIND_RERAN=$work/重跑了
  # 用编好的 Swift 的几部分：拿编好的程序在哪（同时跑时是各路自己拿的，这里在外面，再拿一回）
  (( ${swift_parts[(Ie)$part]} )) && { wait_built || return 1; }
  if [[ $part == (应用|外框) ]]; then
    filter=$(failed_tests_filter $work/$part-swift-testing.xml)
    if [[ -n $filter ]]; then
      print -r -- ${filter//\\/} >$HIMIND_RERAN
      print -r -- "只重跑没过的：${filter//\\/}"
      (cd app && "${swift_checks[@]}" --filter "$filter")
      return
    fi
  elif [[ $part == 规则 && -s $work/规则没过 ]]; then
    only=(${(f)"$(<$work/规则没过)"})
    print -r -- ${(j:、:)only:t:r} >$HIMIND_RERAN
    print -r -- "只重跑没过的：${(j:、:)only:t:r}"
    rules $only
    return
  fi
  eval "${command[$part]}"
}
# 这一部分记在 没过 里，就单独再跑一回：过了从 没过 里拿掉、记进 flaky
run_again_if_failed() {
  local part=$1 start code which
  grep -qxF -- $part $work/没过 2>/dev/null || return 0
  [[ $part == (网页|编Swift) ]] && return 0
  [[ -e $work/没编成 ]] && (( ${swift_parts[(Ie)$part]} )) && return 0
  grep -vxF -- $part $work/没过 >$work/没过.留下 || true
  mv $work/没过.留下 $work/没过
  print -r -- "━━ $part 第一回没过，单独再跑一回"
  start=$SECONDS
  rm -f $work/重跑了
  retry_part $part &
  wait $! && code=0 || code=$?
  (( cancelled )) && cancel_exit "重跑 $part"
  print -r -- "⏱ $part 再跑一回用了 $((SECONDS - start)) 秒"
  if (( code == 0 )); then
    which=$(cat $work/重跑了 2>/dev/null)
    flaky+="$part${which:+（$which）}第一回没过，单独再跑一回过了"
    print -r -- $part >>$work/过了
  else
    print -r -- $part >>$work/没过
  fi
}

if (( ${parts[(Ie)网页]} || ${parts[(Ie)网页规模]} || ${parts[(Ie)全链路]} || ${parts[(Ie)百万条]} )); then
  (cd web && { [[ node_modules/.package-lock.json -nt package-lock.json ]] || npm ci --no-audit --no-fund; }) || { print -r -- "✗ 网页依赖没装上"; exit 1; }
fi
typeset -A lines line_pid
for part in $parts; do
  [[ ${line_of[$part]} == 安静 ]] && continue
  lines[${line_of[$part]}]+="$part "
done
said=()
for line in ${(k)lines}; do said+="$line：${${lines[$line]% }// /、}"; done
quiet=(); for part in $parts; do [[ ${line_of[$part]} == 安静 ]] && quiet+=$part; done
if (( ${#lines} )); then
  print -r -- "━━ 同时跑 ${#lines} 路（${(j:；:)said}）${quiet:+；跑完再依次跑量速度的：${(j:、:)quiet}}"
else
  print -r -- "━━ 只有量速度的，依次跑：${(j:、:)quiet}"
fi
started=$SECONDS
for line in ${(k)lines}; do
  run_line ${=lines[$line]} >$work/$line.log 2>&1 &
  line_started=$!  # zsh 里直接写 line_pid[$line]=$! 存进去的是「$!」这两个字，要先过一道普通变量
  line_pid[$line]=$line_started
done
while (( ${#line_pid} )); do
  for line in ${(k)line_pid}; do
    kill -0 ${line_pid[$line]} 2>/dev/null && continue
    wait ${line_pid[$line]}
    print -r -- "━ 「$line」这一路跑完（第 $((SECONDS - started)) 秒）："
    cat $work/$line.log
    unset "line_pid[$line]"
  done
  # 只剩网页那一路还在跑：叫它加开浏览器（见上面「网页半路加开」）
  if [[ -n ${HIMIND_WEB_MORE-} && ! -e $HIMIND_WEB_MORE && ${(k)line_pid} == 网页 ]]; then touch $HIMIND_WEB_MORE; fi
  (( cancelled )) && cancel_exit 同时跑的几路
  sleep 0.5 & wait $!
done
(( cancelled )) && cancel_exit 同时跑的几路
# 网页自己重跑过、过了的那几串
flaky+=(${(f)"$(grep -h '^⚠ 偶发：' $work/*.log 2>/dev/null | sed 's/^⚠ 偶发：//')"})
for part in $parts; do [[ ${line_of[$part]} == 安静 ]] || run_again_if_failed $part; done

# 安静的那一段：机器空下来了，量速度的依次跑
for part in $parts; do
  [[ ${line_of[$part]} == 安静 ]] || continue
  run_line $part &
  wait $!
  (( cancelled )) && cancel_exit $part
  run_again_if_failed $part
done
for part in 应用 外框; do (( ${parts[(Ie)$part]} )) && { temporary_left || print -r -- $part >>$work/没过; }; done

failed=(${(u)${(f)"$(cat $work/没过 2>/dev/null)"}})
remember_passed
rm -rf $work
if (( $#flaky )); then
  print -r -- "━━ ⚠ 有 $#flaky 处偶发：第一回没过、单独再跑一回过了（照规矩记一张待定）："
  for one in $flaky; do
    print -r -- "   ⚠ $one"
    # CI 里在 PR 的检查页挂一条提醒；留个记号，检查配置照它把这回的现场留在虚拟机里
    [[ -n ${GITHUB_ACTIONS-} ]] && print -r -- "::warning title=偶发没过::${${one//\%/%25}}"
  done
  [[ -n ${GITHUB_ACTIONS-} ]] && touch /tmp/himind-偶发
fi
if (( $#failed )); then
  print -r -- "━━ 没通过：${(j:、:)failed}"
  exit 1
fi
print -r -- "━━ 全部通过：${(j:、:)parts}（共 $SECONDS 秒${flaky:+，其中 $#flaky 处偶发，见上面的 ⚠}）"
