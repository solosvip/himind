# 全链路检查在 Linux 上跑时，跑检查.sh 拼进来（source）的一份：只有苹果系统才有的那几样，在这里各换一种写法，各段的脚本不用改。
# Linux 上没有 himind 的窗口：网页开在后台浏览器里，由 桥.mjs 替外框转话；网页、后台都是真的。非得真窗口才查得出的几段只在苹果机器上跑（跑检查.sh 的 chains）。

# 后台在 Linux 上没有应用编号，钥匙存在这一组名字下（后台的 AISecrets）
bundle_id=com.suxingxing.himind.bare
keys_service=$bundle_id.ai-model-keys
tg_service=$bundle_id.telegram-bot
# 没有钥匙串：后台把钥匙存进这个文件（app/Linux/Security/Keychain.swift），存没存、删没删就看它
export HIMIND_LINUX_KEYCHAIN=$work/钥匙
security() {
  [[ $1 == find-generic-password ]] || return 1
  python3 - $HIMIND_LINUX_KEYCHAIN "${@:2}" <<'PY'
import json, sys
file, *rest = sys.argv[1:]
asked = dict(zip(rest[::2], rest[1::2]))
try:
    kept = json.load(open(file, encoding="utf-8"))
except FileNotFoundError:
    sys.exit(1)
sys.exit(0 if f"{asked['-s']}\n{asked['-a']}" in kept else 1)
PY
}
ci_keychain_close() { :; }

# 剪贴板：网页让外框复制的字，桥写进这个文件
export HIMIND_BRIDGE_COPIED=$work/剪贴板.txt
pasteboard() {
  if [[ $1 == *clearContents* ]]; then : >$HIMIND_BRIDGE_COPIED; else cat $HIMIND_BRIDGE_COPIED; fi
}

# 没有真窗口，留给人看的照片不拍
keep_photo() { :; }

# himind 的窗口里网页自己放视频放得出声，浏览器也让。写在这里不写在桥里：下面拍照也要带同样的参数，不一样的话它另开一个空的浏览器去拍
export AGENT_BROWSER_ARGS=${AGENT_BROWSER_ARGS:+$AGENT_BROWSER_ARGS,}--autoplay-policy=no-user-gesture-required

# 窗口开好了没有：桥塞进网页的那一段在，就是接上了
window_opened="window.__himindBridge === true"

# 硬盘还有多少没写完：刚解开一大包存好的东西就开跑时会有
disk_backlog() { awk '/^(Dirty|Writeback):/ { kb += $2 } END { printf "，硬盘还有 %d MB 没写完", kb / 1024 }' /proc/meminfo; }
# 后台每条线在等什么（D 是在等硬盘）
agent_stuck() {
  ps -L -o stat=,wchan:28= -p $agent_pid | sort | uniq -c | tr -s ' \n' ' ' || print -rn -- "进程已经没了"
  disk_backlog
}

# 没过时把网页那会儿的样子拍下来，跟现场一起留着
window_photo() { AGENT_BROWSER_SESSION=himind-e2e-$shell_pid agent-browser screenshot $work/没通过时.png >/dev/null 2>&1 || true; }
