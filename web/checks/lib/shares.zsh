# 几台机器一起跑时怎么分份（GitHub 上一台跑一份）：网页（browserCheck.sh）和插件（浏览器插件/检查/跑检查.sh）共用。
#   my_share 3/14 秒数文件 串…    十四份里的第三份：放进 shared（从长到短），合起来约几秒放进 shared_seconds，没量过的脚本放进 shared_new
#   print_shares 14 秒数文件 串…  十四份各是哪些、约几秒，一份一行（只看不跑）
# 秒数文件一行一个脚本：名字、上回用了几秒，由 takeSeconds.py 照检查记录写；一串的用时是里头几个脚本加起来，没量过的脚本照 20 秒算。
# 分法：从长到短，一串一串放到眼下最轻的那一份。每台机器各算各的，算出来都一样，所以每一串不多不少正好在一份里。
my_share() {
  local share=$1 table=$2; shift 2
  local n=${share%%/*} of=${share##*/} name secs line chain i least
  local -a lines load
  local -A took
  shared=() shared_seconds=0 shared_new=()
  [[ $share == <1->/<1-> ]] && (( n <= of )) || { print -r -- "✗ 第几份写错了：$share（照 3/14 这样写）"; return 1; }
  while read -r name secs; do [[ -z $name || $name == \#* ]] || took[$name]=$secs; done <$table
  for (( i = 1; i <= $#; i++ )); do
    secs=0
    for name in ${=@[i]}; do (( secs += ${took[$name]:-20} )); done
    # 前面补零好按大小排；一样长的照原来的先后
    printf -v line '%07.1f %03d %s' $secs $(( 999 - i )) "${@[i]}"
    lines+="$line"
  done
  for (( i = 1; i <= of; i++ )); do load[i]=0; done
  for line in "${(@O)lines}"; do
    secs=${line%% *} chain=${line#* * }
    least=1
    for (( i = 2; i <= of; i++ )); do if (( load[i] < load[least] )); then least=$i; fi; done
    (( load[least] += secs ))
    if (( least == n )); then
      shared+="$chain"
      for name in ${=chain}; do [[ -n ${took[$name]-} ]] || shared_new+=$name; done
    fi
  done
  printf -v shared_seconds '%.0f' ${load[n]}
}

print_shares() {
  local of=$1 table=$2 n; shift 2
  for (( n = 1; n <= of; n++ )); do
    my_share $n/$of $table "$@" || return 1
    print -r -- "第 $n/$of 份，约 $shared_seconds 秒：${(j:；:)${(@)shared// /、}}${shared_new:+（没量过：${(j:、:)shared_new}）}"
  done
}
