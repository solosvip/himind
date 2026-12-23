# 截图对比的后半截：分几个浏览器一页页拍、和主线的比、报出哪几页变了（compareMain.sh 装好有哪几页、怎么搭，再装这一份）

# 这一份比哪几页：写了 HIMIND_SHOTS_PART=第几份/共几份 的，隔几页取一页；没写就全比
if [[ -n ${HIMIND_SHOTS_PART-} ]]; then
  [[ $HIMIND_SHOTS_PART == <1->/<1-> ]] && (( ${HIMIND_SHOTS_PART%/*} <= ${HIMIND_SHOTS_PART#*/} )) \
    || { print -r -- "✗ 截图对比：HIMIND_SHOTS_PART 要写成「第几份/共几份」，现在是 $HIMIND_SHOTS_PART"; return 1; }
  picked_scenes=()
  for (( i = ${HIMIND_SHOTS_PART%/*}; i <= $#shot_scenes; i += ${HIMIND_SHOTS_PART#*/} )); do picked_scenes+=("$shot_scenes[i]"); done
  shot_scenes=("${picked_scenes[@]}")
fi

# 搭出主线的这一页拍下来，要存的存一份。下面三个都用 compare_scene 里的 parts、full、dir、said、how
shoot_main() {
  stage_scene main/web "${(@)parts[2,6]}" || return 1
  ab screenshot ${full:+--full} $dir/main.png >/dev/null
  [[ -z $full ]] || staged_size=""  # 拍整页会动窗口大小，下一页重新设
  spent_on 拍主线
  [[ -z $kept ]] || { mkdir -p $kept; cp $dir/main.png $kept/$parts[1].写着; mv $kept/$parts[1].写着 $kept/$parts[1].png; }
}
# 两边比一回：主线那一边用 存着的 | 当场拍
compare_pair() {
  local count light
  said=变了 how=""
  if [[ $1 == 存着的 ]]; then
    cp $kept/$parts[1].png $dir/main.png
  elif ! shoot_main; then
    # 算这页变了，但说清是 main 上搭不起来、没有 main 的截图可比（不然看着像真的变了，查半天）
    how="main 上搭不起来（等不到：$parts[4] / $parts[6]）"
  fi
  if ! stage_scene web "${(@)parts[2,6]}"; then
    said=搭不起来 how="等不到：$parts[4] / $parts[6]"
    ab screenshot $dir/搭不起来.png >/dev/null 2>&1 || true
  elif [[ -z $how ]]; then
    # 差得明显的一个点都不许有；浅灰变白、淡淡的细线这种差得浅的（4/255 以上），满 100 点才算：
    # 整页截图时浏览器把圆角的边画成两种样子之一，设计规范页有 56 个点时有时无（待定第 72 张）
    # （第 72 张和第 119、131 张多半是同一个根子：显卡画图有两种毛边。现在截图只用 CPU 画，这条放宽先留着，看一阵不再碰到再收）
    # 先照严的那档比：连差得浅的都一个没有，就不用再比差得明显的（一般都是这样，省下再截、再比一回）
    count=$(diff_count $dir/main.png $dir/不同.png "$full" 0.015)
    how="差得浅的 $count 点"
    if [[ $count == 0 ]]; then
      said=没变
    else
      light=$count
      count=$(diff_count $dir/main.png $dir/明显.png "$full" 0.1)
      # 标出不同的那张图：有差得明显的就标明显的，没有才留标浅的那张
      if [[ $count != 0 ]]; then
        how="差得明显的 $count 点"
        [[ ! -e $dir/明显.png ]] || mv $dir/明显.png $dir/不同.png
      else
        rm -f -- $dir/明显.png
        (( light > 0 && light < 100 )) && said=没变
      fi
    fi
    [[ -z $full ]] || staged_size=""
    spent_on 比
  fi
}
# 比一页，结果写进 $work/截图/结果/<第几页>：头一行 没变 | 变了 | 搭不起来，第二行差了多少，第三行几秒，第四行主线那一边是哪来的
compare_scene() {
  local parts=("${(@s:|:)2}") full="" said="" how="" from=$EPOCHREALTIME main_from=当场拍
  local dir=$shots/$parts[1]
  [[ $parts[3] == design.html ]] && full=1
  mkdir -p $dir
  if [[ -n $only_keep ]]; then
    said=没变
    [[ -s $kept/$parts[1].png ]] || shoot_main || said=搭不起来 how="等不到：$parts[4] / $parts[6]"
  elif [[ -n $kept && -s $kept/$parts[1].png ]]; then
    main_from=存着的
    compare_pair 存着的
    [[ $said == 没变 ]] || { main_from="重拍的（和存着的比：$how）"; compare_pair 当场拍; }
  else
    compare_pair 当场拍
  fi
  if [[ $said == 没变 ]]; then rm -rf -- $dir
  elif [[ $said == 变了 ]]; then ab screenshot ${full:+--full} $dir/这次.png >/dev/null; fi
  printf '%s\n%s\n%.1f\n%s\n' $said "$how" $(( EPOCHREALTIME - from )) "$main_from" >$work/截图/结果/$1.写着
  mv $work/截图/结果/$1.写着 $work/截图/结果/$1
}
# 一路：单开一个浏览器，领一页比一页；完了、出错了都关掉它
shot_lane() {
  shot_session=$session-shots-$1 shot_at=$EPOCHREALTIME
  trap 'ab close >/dev/null 2>&1 || true' EXIT
  local i
  [[ -n ${HIMIND_SHOTS_PART-} ]] || ab close >/dev/null 2>&1 || true  # 分到几台机器上跑时机器是新的，没有上回留下的
  # 关掉以后紧接着的头一句偶尔收到 EOF、没做成（2026-12-10 虚拟机里碰到，窗口大小没设上），先开一页空白垫一下
  ab open about:blank >/dev/null 2>&1 || ab open about:blank >/dev/null
  spent_on 开浏览器
  for i in {1..$#shot_scenes}; do
    mkdir $work/截图/领走/$i 2>/dev/null || continue
    compare_scene $i "$shot_scenes[i]"
  done
}
mkdir -p $work/截图/领走 $work/截图/结果
shot_pids=()
for i in {1..${HIMIND_SHOTS_LANES:-3}}; do ( shot_lane $i ) & shot_pids+=$!; done
for i in $shot_pids; do wait $i || true; done

changed=() broken=() spent=() from_kept=0 shot_again=()
# 每页差了多少：没过时连同截图另存的地方一起印（待定第 119 张：设计规范页偶发「变了」，单独再跑一回把截图清掉了，看不到差在哪）
typeset -A how
for i in {1..$#shot_scenes}; do
  name=${shot_scenes[i]%%\|*}
  if [[ ! -s $work/截图/结果/$i ]]; then broken+="$name（比到一半停了）"; continue; fi
  said=("${(@f)$(<$work/截图/结果/$i)}")
  spent+="$name $said[3]"
  how[$name]=$said[2]
  case $said[4] in 存着的) (( ++from_kept )) ;; 重拍的*) shot_again+="$name$said[4]" ;; esac
  case $said[1] in
    变了) changed+=($name); [[ $said[2] == main* ]] && print -r -- "  截图对比：「$name」$said[2]，算这页变了" ;;
    搭不起来) broken+="$name（$said[2]）" ;;
  esac
done
print -r -- "  截图对比每页几秒：${(j:、:)spent}"
print -r -- "  时间花在哪（各浏览器合计）：$(cat $work/截图/花在哪/* | awk '{ s[$1] += $2; n[$1]++; if (n[$1] == 1) o[++k] = $1 }
  END { for (i = 1; i <= k; i++) printf "%s%s %.1f 秒（%d 回）", (i > 1 ? "、" : ""), o[i], s[o[i]], n[o[i]] }')"
if [[ -n $kept && -z $only_keep ]]; then
  print -r -- "  主线那一边：$from_kept 页用存着的"
  (( ! $#shot_again )) || print -r -- "  和存着的不一样、当场又拍了的 $#shot_again 页：${(j:、:)shot_again}"
fi
if (( $#broken )); then
  print -r -- "✗ 截图对比：这次的这几页搭不起来：${(j:；:)broken}（截图在 $shots/）"
  return 1
fi

if [[ -n $only_keep ]]; then
  rm -rf -- $shots
  print -r -- "✓ 截图对比：主线的 $#shot_scenes 页拍好存下了"
  return 0
fi

if (( ! $#changed )); then
  rm -rf -- $shots
  print -r -- "✓ 截图对比：和 $base 比，$#shot_scenes 页的样子都没变"
  return 0
fi
# 试跑的分支没有 PR 描述，写不了要变哪几页：只报出来
if [[ -z ${HIMIND_PR_BODY+x} || ${GITHUB_EVENT_NAME-pull_request} != pull_request ]]; then
  print -r -- "✓ 截图对比（不是 PR，只报不拦）：和 $base 比，样子变了的页面：${(j:、:)changed}（两边的截图和标出不同的图在 $shots/）"
  [[ -z ${GITHUB_ACTIONS-} ]] || print -r -- "::notice title=截图::样子变了的页面：${(j:、:)changed}"
  return 0
fi
# 没过时把这一回的截图另存一份：入口照规矩单独再跑一回时先清掉 $shots，原来那份就没了；另存的不清（跟着附件一起传走）
keep_shots() {
  local keep=${shots}-没过/$(date +%m%d-%H%M%S) said=() one
  for one in $changed; do said+="$one ${how[$one]}"; done
  # 这一串开着 set -e：另存没成只说一声，照样印、照样算没过
  { mkdir -p ${keep:h} && cp -R $shots $keep } || keep="（另存没成）"
  print -r -- "  截图对比：差了多少——${(j:；:)said}；这一回的截图另存在 $keep（单独再跑不清）"
}
# CI 里：PR 描述里写了哪几页要变
declared=("${(@f)$(HIMIND_PR_BODY=$HIMIND_PR_BODY python3 $repo/工具/截图要变的页面.py)}")
if [[ ${declared[1]-} == 没写 ]]; then
  print -r -- "✗ 截图对比：样子变了的页面：${(j:、:)changed}；PR 描述里没有「截图要变的页面：」这一行，写上这次要变哪几页（不改样子写「无」）"
  keep_shots
  return 1
fi
unexpected=(${changed:|declared})
if (( $#unexpected )); then
  print -r -- "✗ 截图对比：这几页的样子变了，PR 描述的「截图要变的页面」里没写：${(j:、:)unexpected}（两边的截图和标出不同的图在检查现场的 $shots/）"
  keep_shots
  return 1
fi
print -r -- "✓ 截图对比：和 $base 比，样子变了的页面都是 PR 描述里写了要变的：${(j:、:)changed}"
