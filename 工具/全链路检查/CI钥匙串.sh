# 全链路检查的一段：CI 里另用一个不上锁的临时钥匙串。跑检查.sh 拼进来（source），开头叫 ci_keychain_open，收尾（cleanup）叫 ci_keychain_close；
# 小测试在 工具/CI钥匙串的测试.py（拿一个假的 security 命令跑）。
# 为什么要：CI 的虚拟机里检查机跑在没登录桌面的会话里，登录钥匙串锁着，后台存 AI 模型的密钥时钥匙串回 -25308（不允许和用户交互）。
# 所以只在 CI 里另建一个不上锁的临时钥匙串，检查这一会儿当默认的，完了换回去。用户的 Mac 上不走这里，照旧用登录钥匙串里检查版自己那一组。
# 换回去时不照抄开跑前的样子：哪一回被中途打断（超时取消、强行结束、收尾半路出错）没换回来，名单里就挂着那一回的临时钥匙串，默认也指着它；
# 照抄会一直带着，等那个文件被删掉，默认那一栏就空了，下一回连默认钥匙串都读不到、全链路一开头就停（2026-11-20 PR #114 碰到）。
# 所以名单里只留还在的、不是检查自己建的；原来的默认不在了、或者是检查自己建的，换回登录钥匙串。

ci_keychain="" ci_default="" ci_kept=()

# 检查自己建的临时钥匙串（跑检查.sh 的临时文件夹 /tmp/himind-e2e-check.XXXXXX 里的 ci.keychain-db）
ci_keychain_ours() { [[ $1 == */himind-e2e-check.*/ci.keychain-db ]]; }

# $1：这回检查的临时文件夹
ci_keychain_open() {
  local login=$HOME/Library/Keychains/login.keychain-db listed k
  listed=$(security list-keychains -d user 2>/dev/null | tr -d ' "') || listed=""
  ci_kept=()
  for k in ${(f)listed}; do
    if [[ -e $k ]] && ! ci_keychain_ours $k; then ci_kept+=$k; fi
  done
  (( ${#ci_kept} )) || ci_kept=($login)
  ci_default=$(security default-keychain -d user 2>/dev/null | tr -d ' "') || ci_default=""
  if [[ ! -e $ci_default ]] || ci_keychain_ours $ci_default; then ci_default=$login; fi
  ci_keychain=$1/ci.keychain-db
  security create-keychain -p himind-ci $ci_keychain
  security set-keychain-settings $ci_keychain
  security unlock-keychain -p himind-ci $ci_keychain
  security list-keychains -d user -s $ci_keychain $ci_kept
  security default-keychain -d user -s $ci_keychain
}

# 换回原来的默认钥匙串和名单，再删掉临时的；没开过就什么都不做
ci_keychain_close() {
  [[ -n $ci_keychain ]] || return 0
  security list-keychains -d user -s $ci_kept >/dev/null 2>&1 || true
  security default-keychain -d user -s $ci_default >/dev/null 2>&1 || true
  security delete-keychain $ci_keychain >/dev/null 2>&1 || true
  ci_keychain=""
}
