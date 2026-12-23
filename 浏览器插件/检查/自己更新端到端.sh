# 插件自己更新（插件跟着himind走第 03 张）：由 跑检查.sh 在最后 source 进来，用的是它的浏览器、后台、核对的几个小函数。
# 只对着假后台跑：真后台是直接编出来的、没打包，回话里不带 himind 手里那份插件的版本。
# 假后台说 himind 带的是 99.0：插件重新加载一回，Chrome 从装它的那个文件夹读到的还是这一版（就像插件不是从 himind 的文件夹装的），
# 之后报到说 stuck、不再重新加载。开着的页面上，旧插件留下的按钮一点就提示刷新页面；刷新以后照常能存。
# 关掉浏览器再开就是重新装一遍插件（每回的副本在新的临时文件夹里，插件的存储也是新的）。
[[ -n $real ]] && return 0
start_fake
AGENT_BROWSER_SESSION="$session" agent-browser close >/dev/null 2>&1 || true
rm -f "$data_dir/hellos.json" "$data_dir/release"
print -r -- 99.0 >"$data_dir/offer.txt"
# 关掉以后马上再开，agent-browser 的后台还没退干净，头一下没有回话（本机实测回回如此）：隔一会再开，开不起来下面等页面时报
for _ in {1..20}; do ab open "http://127.0.0.1:$page_port/home" >/dev/null 2>&1 && break; sleep 0.3; done
browser_open=1
ab wait --fn "window.homeReady === true && document.querySelectorAll('.himind-save-button').length >= 6" >/dev/null
# 报到的样子：[说了 stuck 的次数, 一共几次]
hellos() {
  python3 -c 'import json, pathlib, sys
p = pathlib.Path(sys.argv[1]); h = json.loads(p.read_text()) if p.exists() else []
print(sum(x["stuck"] for x in h), len(h))' \
    "$data_dir/hellos.json"
}
# 打开开发者模式，和用户的 Chrome 一样（装插件那一步要打开它）：关着时插件自己重新加载，Chrome 当它是不认的开发版、直接停用
# （disableReasons.unsupportedDeveloperExtension，本机实测）。检查装插件走的是命令行，开发者模式本来关着
ab tab new chrome://extensions >/dev/null
check "测试浏览器打开了开发者模式" \
  "chrome.developerPrivate.updateProfileConfiguration({ inDeveloperMode: true })
    .then(() => chrome.developerPrivate.getProfileConfiguration()).then((c) => c.inDeveloperMode)"
ab tab close >/dev/null
ab tab t1 >/dev/null
touch "$data_dir/release"
for _ in {1..50}; do [[ $(hellos) != 0\ * ]] && break; sleep 0.2; done
[[ $(hellos) != 0\ * ]] || { print -r -- "✗ 插件没为 himind 带的新版重新加载、或者重新加载以后没报到：报到 $(hellos)（说 stuck 的次数、一共几次）"; exit 1; }
sleep 3
[[ $(hellos) == 1\ * ]] || { print -r -- "✗ 重新加载以后还旧，又试了：报到 $(hellos)（说 stuck 的次数、一共几次）"; exit 1; }
print -r -- "✓ himind 带的插件比自己新：自己重新加载一回；读到的还旧，报到说 stuck，不再重新加载（防：插件一直跑旧的；从别的文件夹装的每两分钟重新加载一回）"
act click "[data-case='100'] .himind-save-button"
toast_has "插件已更新，请刷新页面后重试"
print -r -- "✓ 插件重新加载以后，页面上旧插件留下的按钮一点就提示刷新页面（防：误报「无法连接 himind」）"
ab reload >/dev/null
ab wait --fn "window.homeReady === true && document.querySelectorAll('.himind-save-button').length >= 6" >/dev/null
# 挑一条还没存的点：已经存过的本来就是蓝勾，点没点上看不出来
fresh=$(ab eval "[...document.querySelectorAll('.himind-save-button')].find((b) => b.dataset.state === 'default')?.dataset.himindId ?? ''")
fresh=${fresh//\"/}
[[ -n $fresh ]] || { print -r -- "✗ 刷新以后页面上没有还没存的按钮：$(scene)"; exit 1; }
act click ".himind-save-button[data-himind-id='$fresh']"
ab wait --fn "document.querySelector(\".himind-save-button[data-himind-id='$fresh']\")?.dataset.state === 'saved'" >/dev/null \
  || { print -r -- "✗ 刷新以后点 $fresh 没存上：$(scene)"; exit 1; }
print -r -- "✓ 刷新页面以后照常能存"
ab errors --json | python3 -c 'import json,sys; errors=json.load(sys.stdin)["data"]["errors"]; assert not errors, errors'
print -r -- "✓ 插件重新加载前后页面没有报错（防：和插件断开的旧代码一直报错）"
rm -f "$data_dir/offer.txt" "$data_dir/release"
