# 全链路检查的一段：直接叫后台设好备份密码、加好备份盘、备一回，设置停在「备份」。不点界面：后面几段只要备份盘里有一份就行，
# 界面上怎么设、怎么加在 备份.sh 里走。苹果机器上，应用里带的那个 restic 开不开得动、备份密码进没进真的钥匙串，也靠这一段看。
# 跑检查.sh 拼进来跑（source），用它的 ev、expect、$work、$library、$agent_port、$bundle_id；留下 $backup_pw、$backup_disk 给后面几段。
backup_pw=e2e-backup-pass-1
backup_disk=$work/备份盘
mkdir -p $backup_disk
source $here/等备份.sh
ask_backup() {
  local code
  code=$(curl -s -o $work/备份.json -w '%{http_code}' -X POST -H 'Content-Type: application/json' --data "$2" "http://127.0.0.1:$agent_port/v1/backup/$1")
  [[ $code == 200 ]] || { print -r -- "✗ 叫后台备份（$1）没成（$code）：$(cat $work/备份.json)"; exit 1; }
}
ask_backup password "{\"password\":\"$backup_pw\"}"
security find-generic-password -s $bundle_id.backup -a password >/dev/null 2>&1 || { print -r -- "✗ 钥匙串里没有备份密码（服务名 $bundle_id.backup）"; exit 1; }
ask_backup destinations "{\"kind\":\"folder\",\"path\":\"$backup_disk\"}"
ask_backup run '{}'
for _ in {1..300}; do [[ -n $(backup_newest) ]] && break; sleep 0.1; done
[[ -n $(backup_newest) ]] || { print -r -- "✗ 叫后台立即备份，备份盘里没有一份：$(ls $backup_disk) $(tail -3 $work/后台.log)"; exit 1; }
print -r -- "✓ 后台用应用里带的 restic 在备份盘里备了一份，密码进了钥匙串（防：打包漏了 restic，或者带进去的开不动）"
ev "document.querySelector('[data-foot=settings]')?.click(); true" >/dev/null
expect "打开设置" "!!document.querySelector('.sb [data-tab=备份]')"
ev "document.querySelector('.sb [data-tab=备份]').click(); true" >/dev/null
expect "到备份：备份盘那一行写着刚备份过，「立即备份」能点（检查自己的准备）" \
  "$backup_idle && document.querySelector('.settings [data-kind=folder] .set-desc')?.textContent.startsWith('上次备份：') === true"
