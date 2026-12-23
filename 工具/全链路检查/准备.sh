#!/bin/zsh
# 全链路检查开跑前备好的东西：检查版 himind、没装进应用的外框、检查用的图。一台机器上只做一回，几串各拷一份去用。
#   工具/全链路检查/准备.sh <放在哪个空文件夹>
# HIMIND_SWIFT_BIN 写着编好的外框、后台在哪时直接用；没写就自己编。
set -euo pipefail
here=${0:A:h}
root=${here:h:h}
out=${1:A}
[[ -d $out ]] || { print -r -- "没有这个文件夹：$out"; exit 2; }
zmodload zsh/datetime
from=$EPOCHREALTIME
# 图、动图、只有声音的视频：编的（渐变、一格格变亮的灰、440Hz 的音），两边机器用同一份
cp -R $here/图 $out/图
if [[ $OSTYPE != darwin* ]]; then
  # Linux 上没有 himind 的窗口：照应用里的摆法放好后台、restic、网页，外框那个位置放桥（桥.mjs），别的脚本照旧叫它们
  # 后台和它要用的系统库先整个读进内存。刚开机的机器上这些都没读过，后台头一回起来时从硬盘一小块一小块地读，要等 1～4 秒，
  # 慢的机器 5 秒都起不来（2026-12-23 一台机器上三串一起停在这里）。先等硬盘写完（sync）不管用：等了 5 秒，起来还要 2 秒
  ldd $HIMIND_SWIFT_BIN/Agent | awk '$3 ~ /^\// { print $3 }' | xargs cat $HIMIND_SWIFT_BIN/Agent >/dev/null &
  warmed=$!
  app="$out/himind 检查版.app/Contents"
  mkdir -p $app/MacOS $app/Resources
  cp $HIMIND_SWIFT_BIN/Agent $(zsh $root/工具/取外部程序.sh) $app/MacOS/
  (cd $root/web && npm run -s build -- --outDir $app/Resources/web --emptyOutDir) >$out/打包.log 2>&1 \
    || { print -r -- "✗ 网页没打包成："; tail -30 $out/打包.log; exit 1; }
  print -rl -- '#!/bin/sh' "exec node ${(qq)here}/桥.mjs --web \"\${0%/MacOS/*}/Resources/web\" --copied \"\$HIMIND_BRIDGE_COPIED\" \"\$@\"" >$app/MacOS/Shell
  chmod +x $app/MacOS/Shell
  wait $warmed || { print -r -- "✗ 后台要用的系统库没读成"; exit 1; }
  printf '⏱ 准备（打包网页、放好后台）用了 %.0f 秒\n' $(( EPOCHREALTIME - from ))
  exit 0
fi
# 两样头一回特别慢的，刚开机的机器上先各来一回（2026-12-23 量的）：
# - 系统的采样（sample）：「卡住」要采两回后台停在哪，头一回要 17 秒（系统库里的名字都没读过），之后 1.5 秒。
# - 开窗口：苹果的网页内核头一回要从硬盘读起。三串一起开，没先开过的五回等 6.4 到 11.1 秒，
#   先开过的三回等 4.9 到 7.8 秒（每回机器快慢不一样，只能看个大概）。
#   开的是没装进应用的外框，里面只有一句话，在别的窗口后面。
# 和打包同时做，不等它；没做成也不算没过，只是后面慢一点。用户的 Mac 不是刚开的，不走这里
warm_up() {
  local place=$(mktemp -d /tmp/himind-e2e-warm.XXXXXX) began=$EPOCHREALTIME pid window said=没采成
  $HIMIND_SWIFT_BIN/Agent --library $place/资料库 --port 20999 --offline >/dev/null 2>&1 &
  pid=$!
  mkdir $place/网页
  print -r -- '<!DOCTYPE html><meta charset="utf-8"><title>先开一回</title><p>先开一回</p>' >$place/网页/index.html
  $HIMIND_SWIFT_BIN/Shell --web $place/网页 --agent-port 20999 --background >/dev/null 2>&1 &
  window=$!
  sleep 1
  sample $pid 1 -mayDie -file $place/采样.txt >/dev/null 2>&1 && said=采成了
  kill $window $pid 2>/dev/null || true
  wait $window $pid 2>/dev/null || true
  rm -rf -- $place
  printf '⏱ 先采一回样、开一回窗口 用了 %.1f 秒，%s\n' $(( EPOCHREALTIME - began )) $said
}
[[ ${GITHUB_ACTIONS-} != true || -z ${HIMIND_SWIFT_BIN-} ]] || warm_up &
swiftc -module-name Language -o $out/应用语言 $here/应用语言.swift 2>$out/应用语言.log &  # 和打包同时编，下面要用
language_tool=$!
app=$(zsh $root/工具/打包应用.sh 检查版 $out 2>$out/打包.log | tail -1) || { print -r -- "✗ 检查版 himind 没打出来："; tail -30 $out/打包.log; exit 1; }
[[ $(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist") == com.suxingxing.himind.check ]] || { print -r -- "✗ 检查版的应用编号不对"; exit 1; }
print -r -- "✓ 打出检查版 himind：应用编号 com.suxingxing.himind.check，和用户在用的 himind 分开，设置、网页数据、系统权限都不混"
wait $language_tool || { cat $out/应用语言.log; exit 1; }
language=$($out/应用语言 $app) && [[ $language == zh-Hans ]] || { print -r -- "✗ 检查版 himind 跑起来不是中文：$language"; exit 1; }
print -r -- "✓ himind 跑起来是中文（防：系统画的右键菜单、存文件的面板是英文，待定第 43 张）"
cp ${HIMIND_SWIFT_BIN:-$(swift build --package-path $root/app --show-bin-path)}/Shell $out/没装进应用的外框
printf '⏱ 准备（打包检查版）用了 %.0f 秒\n' $(( EPOCHREALTIME - from ))
