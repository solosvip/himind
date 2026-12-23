# 全链路检查停下时说清停在哪（待定 208）：跑检查.sh 拼进来用（source），收场那一步叫它。
ev_failed=""  # 网页里最后一回没算成的：回的号和它说的话（跑检查.sh 的 ev 记下，下一回算成了清掉）

# 参数：出错那一刻的 funcfiletrace（文件:行，里面的在前）。从外往里一层层印：source 进来的那一段里是哪一句、它叫的函数停在哪。
# 只印最外层就只知道停在哪一段：那一段里 >/dev/null 的句子没过时什么都不说
print_where() {
  local at
  for at in ${(Oa)@}; do
    [[ $at == *:<-> ]] || continue
    print -r -- "停在 ${${at%:*}:t} 第 ${at##*:} 行：$(sed -n "${at##*:}p" "${at%:*}" 2>/dev/null)"
  done
  [[ -z $ev_failed ]] || print -r -- "网页里最后一回没算成：$ev_failed"
}
