# 全链路检查的一段：点「立即备份」、等它真的做完（几段共用）。备份.sh 开头拼进来（source），后面几段都用得到；
# 用跑检查.sh 的 ev、expect、$app、$work，备份.sh 的 $backup_disk、$backup_pw。要设置开在「备份」。
# 「已完成」那一句出来时，后台可能还在比对、清旧版本、删临时快照，这时按钮还忙着、点了不算。忙的按钮只写 aria-busy、aria-disabled
# （网页 busy.ts），.disabled 一直是 false：拿它判断等于没等（2026-12-22 PR #659 的 CI 因为这个没过；#656 那回「没比出来只剩备份里有」也对得上）。
backup_idle="(() => { const b = document.querySelector('.settings [data-row=立即备份] button');
  return !!b && !b.disabled && b.getAttribute('aria-busy') !== 'true' && b.textContent.trim() === '立即备份'; })()"
# 连服务器、建备份、传三个地方要 restic 算几回密码的钥匙，虚拟机里忙时比 expect 的 20 秒久：先多等一会儿（最多 90 秒），再照常 expect
wait_long() {
  local from=$EPOCHREALTIME
  ev "($1) === true" "until?times=900" 240 >/dev/null 2>&1 || true
  e2e_waited=$(( e2e_waited + EPOCHREALTIME - from ))
}
# 备份盘里最新那份是什么时候做的（清旧版本会让总份数不增，看最新那份换没换）。--no-lock：一遍遍问的时候不给备份上锁，不然后台要清旧版本会被挡住
backup_newest() {
  RESTIC_PASSWORD=$backup_pw "$app/Contents/MacOS/restic" --repo $backup_disk/himind备份 --cache-dir $work/restic缓存 --no-lock snapshots --json 2>/dev/null \
    | python3 -c 'import json, sys; print(max((one["time"] for one in json.load(sys.stdin)), default=""))'
}
# 备份盘里有哪几份，只看文件名：一遍遍问时用它。restic 每开一回都要从密码重算钥匙，很费处理器，一秒问几回会把别的串拖慢
backup_files() {
  local all=( $backup_disk/himind备份/snapshots/*(N:t) )
  print -rl -- ${all:#*-tmp-*}
}
# 立即备份一回，到比对也做完才回来。成没成看备份盘自己那一行，不看最上面那句：还原.sh 以后对象存储的钥匙已经不在这台电脑上，
# 它那一处每回都没备份成，最上面写的是「1 个备份位置备份失败」
backup_now() {
  expect "$1：上一回备份做完了，「立即备份」点得了（检查自己的准备）" "$backup_idle"
  local before=$(backup_newest) files=$(backup_files) now
  [[ -n $before ]] || { print -r -- "✗ $1：备份盘里有哪几份读不出来"; exit 1; }
  ev "document.querySelector('.settings [data-row=立即备份] button').click(); true" >/dev/null
  for _ in {1..900}; do
    now=$(backup_files)
    if [[ $now != $files ]]; then
      files=$now
      if [[ $(backup_newest) > $before ]]; then break; fi
    fi
    sleep 0.1
  done
  [[ $(backup_newest) > $before ]] || { print -r -- "✗ $1：点「立即备份」，备份盘里没多出新的一份（最新的还是 $before）"; exit 1; }
  # 几个备份位置一个个来，备份盘好了别的还在传；连不上的要等它自己到点
  wait_long "$backup_idle"
  expect "$1：备份盘那一行写备份好了，比对也做完了" \
    "$backup_idle && document.querySelector('.settings [data-kind=folder] .set-desc')?.textContent.startsWith('上次备份：') === true"
}
