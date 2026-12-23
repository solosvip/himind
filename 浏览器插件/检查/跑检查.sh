#!/bin/zsh
# 插件检查：先跑单元测试，再把插件装进后台浏览器，在仿推特页面上真点一遍。
# 每个 ✓ 后面写着它防什么问题；临时数据和截图只留在 /tmp。
#   跑检查.sh          插件对着假后台（假后台.py）
#   跑检查.sh 真后台    插件对着真的 himind 后台（app/ 里的 Agent，先编译），资料库是临时建的；
#                     要后台故意出错、故意答「已存过」的那两步换成假后台，出错后重发那一下换回真后台，其余都对着真后台
#   跑检查.sh 假后台 网页   只跑一段（网页、公众号、小红书、抖音、YouTube、Reddit），改哪段时调那段用；交付前还是要整套跑
set -euo pipefail
export PYTHONDONTWRITEBYTECODE=1

here=${0:A:h}
extension_root=${here:h}
repo=${extension_root:h}
real=""
case ${1-} in
  ""|假后台) ;;
  真后台) real=1 ;;
  *) print -r -- "不认识的参数：$1（可选：假后台、真后台）"; exit 2 ;;
esac
only=${2-}
[[ -z $only || -f "$here/${only}端到端.sh" ]] || { print -r -- "没有「$only」这一段"; exit 2; }
# 对着假后台、真后台的两套能同时跑：各用各的浏览器，同名的后开的会把先开的关掉
session=${AGENT_BROWSER_SESSION:-himind-plugin-check${real:+-real}}
work=$(mktemp -d /tmp/himind-plugin-check.XXXXXX)
data_dir="$work/data"
library="$work/资料库"
backend_name=假后台
if [[ -n $real ]]; then
  backend_name=真后台
  if [[ -n ${HIMIND_SWIFT_BIN-} ]]; then
    agent="$HIMIND_SWIFT_BIN/Agent"  # 工具/跑检查.sh 已经统一编好（同时跑的后台检查一直锁着编译目录）
  else
    swift build --package-path "$repo/app" --product Agent >"$work/编译后台.txt" 2>&1 || { cat "$work/编译后台.txt"; exit 1; }
    agent="$(swift build --package-path "$repo/app" --show-bin-path)/Agent"
  fi
fi
extension_copy="$work/extension"
mkdir -p "$data_dir"
# 后台（假的或真的）和仿推特页面各挑一个空着的端口，绝不用正式 himind 的 17861：用户开着 himind 时，
# 检查的假数据不会交到真资料库里，也不会和它抢端口（检查用的插件副本只连这里挑的端口，见下面改 manifest 那步）。
free_port() { python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])'; }
backend_port=$(free_port)
page_port=$(free_port)
until [[ $page_port != $backend_port ]]; do page_port=$(free_port); done
# 仿公众号页面（公众号那一段用）
wechat_port=$(free_port)
until [[ $wechat_port != $backend_port && $wechat_port != $page_port ]]; do wechat_port=$(free_port); done
# 仿小红书页面（小红书那一段用）
xhs_port=$(free_port)
until [[ $xhs_port != $backend_port && $xhs_port != $page_port && $xhs_port != $wechat_port ]]; do xhs_port=$(free_port); done
# 仿抖音页面（抖音那一段用）
douyin_port=$(free_port)
until [[ $douyin_port != $backend_port && $douyin_port != $page_port && $douyin_port != $wechat_port && $douyin_port != $xhs_port ]]; do
  douyin_port=$(free_port)
done
# 仿 YouTube 页面（YouTube 那一段用）
youtube_port=$(free_port)
until [[ ! " $backend_port $page_port $wechat_port $xhs_port $douyin_port " == *" $youtube_port "* ]]; do youtube_port=$(free_port); done
# 仿 Reddit 页面（Reddit 那一段用）
reddit_port=$(free_port)
until [[ ! " $backend_port $page_port $wechat_port $xhs_port $douyin_port $youtube_port " == *" $reddit_port "* ]]; do reddit_port=$(free_port); done
# 仿的普通网页（网页那一段用）
web_port=$(free_port)
until [[ ! " $backend_port $page_port $wechat_port $xhs_port $douyin_port $youtube_port $reddit_port " == *" $web_port "* ]]; do web_port=$(free_port); done

backend_pid=""
page_pid=""
wechat_pid=""
xhs_pid=""
douyin_pid=""
youtube_pid=""
reddit_pid=""
web_pid=""
browser_open=""
# 装扩展时 agent-browser 自己会开有窗口的浏览器：窗口出现在屏幕上，用户的鼠标移过去就打断悬停类检查（本机实测连挂两次）。
# 把 Chrome 的新无窗口模式（支持扩展）直接交给浏览器，整个检查在后台跑，不占屏幕、不受鼠标影响。
ab() { AGENT_BROWSER_SESSION="$session" agent-browser --extension "$extension_copy" --args --headless=new "$@"; }
# agent-browser 只在浏览器启动时装扩展；每轮先关自己的会话，防止沿用上一轮的副本。
AGENT_BROWSER_SESSION="$session" agent-browser close >/dev/null 2>&1 || true
stop_backend() {
  [[ -z "$backend_pid" ]] && return
  kill "$backend_pid" 2>/dev/null || true
  wait "$backend_pid" 2>/dev/null || true
  backend_pid=""
}
# 等一个本机服务开起来（最多 5 秒）：wait_url 地址 名字 它的日志
wait_url() {
  for _ in {1..50}; do curl -s --max-time 1 -o /dev/null "$1" && return; sleep 0.1; done
  print -r -- "✗ $2 5 秒内没开起来："; cat "$3"; return 1
}
wait_backend() { wait_url "http://127.0.0.1:$backend_port/" "$backend_name" "$work/backend.log"; }
# 假后台：编号 400 一律答「已存过」，好检查插件这时的样子；要它故意出错、慢一点，在后面加参数
start_fake() {
  stop_backend
  python3 "$here/假后台.py" --port "$backend_port" --data-dir "$data_dir" --already-on-save-id 400 "$@" >"$work/backend.log" 2>&1 &
  backend_pid=$!
  wait_backend
}
start_backend() {
  [[ -z $real ]] && { start_fake; return; }
  stop_backend
  "$agent" --library "$library" --port "$backend_port" --offline >"$work/backend.log" 2>&1 &  # 假数据里的图片地址不真去下
  backend_pid=$!
  wait_backend
}
# 没通过时的页面现场：窗口多大、滚到哪；每个按钮「编号:状态 @离窗口顶多远」，在窗口外的、中心被别的东西盖住的，都标出来。
scene() {
  ab eval "JSON.stringify({page: location.pathname, visibility: document.visibilityState, window: innerWidth + 'x' + innerHeight + ' 外框 ' + outerWidth + 'x' + outerHeight + ' 可见 ' + Math.round(visualViewport.width) + 'x' + Math.round(visualViewport.height), scrollY, cardClicks: window.cardClickCount, toast: document.getElementById('himind-toast')?.textContent, buttons: [...document.querySelectorAll('.himind-save-button')].map((b) => { const r=b.getBoundingClientRect(); const shown=r.bottom>0 && r.top<innerHeight; const hit=shown && document.elementFromPoint(r.left+r.width/2, r.top+r.height/2); const note=!shown ? ' 在窗口外' : hit && !b.contains(hit) ? ' 被盖住:' + hit.tagName + (hit.closest('[data-case]') ? '@' + hit.closest('[data-case]').dataset.case : '') : ''; return b.dataset.himindId + ':' + b.dataset.state + ' @' + Math.round(r.top) + note; })})"
}
cleanup() {
  local result=$?
  # 没通过时先留截图和现场再关浏览器（CI 会把这个临时目录传回来）；只留一次，浏览器没开过就不留。
  if (( result )) && [[ -n $browser_open ]]; then
    browser_open=""
    local at=${funcfiletrace[-1]-}  # 出错那句在脚本里的位置（文件:行）
    [[ $at == *:<-> ]] && print -r -- "停在第 ${at##*:} 行：$(sed -n "${at##*:}p" "${at%:*}" 2>/dev/null)"
    ab screenshot "$work/没通过时.png" >/dev/null 2>&1 && print -r -- "没通过时的截图：$work/没通过时.png"
    print -r -- "没通过时的页面：$(scene 2>&1)"
  fi
  stop_backend
  [[ -n "$page_pid" ]] && { kill "$page_pid" 2>/dev/null || true; wait "$page_pid" 2>/dev/null || true; }
  [[ -n "$wechat_pid" ]] && { kill "$wechat_pid" 2>/dev/null || true; wait "$wechat_pid" 2>/dev/null || true; }
  [[ -n "$xhs_pid" ]] && { kill "$xhs_pid" 2>/dev/null || true; wait "$xhs_pid" 2>/dev/null || true; }
  [[ -n "$douyin_pid" ]] && { kill "$douyin_pid" 2>/dev/null || true; wait "$douyin_pid" 2>/dev/null || true; }
  [[ -n "$youtube_pid" ]] && { kill "$youtube_pid" 2>/dev/null || true; wait "$youtube_pid" 2>/dev/null || true; }
  [[ -n "$reddit_pid" ]] && { kill "$reddit_pid" 2>/dev/null || true; wait "$reddit_pid" 2>/dev/null || true; }
  [[ -n "$web_pid" ]] && { kill "$web_pid" 2>/dev/null || true; wait "$web_pid" 2>/dev/null || true; }
  AGENT_BROWSER_SESSION="$session" agent-browser close >/dev/null 2>&1 || true
}
# zsh 在 set -e 下因函数出错退出时不跑 EXIT 钩子（实测），出错那一刻用 ZERR 也清理一次，免得假后台和仿推特页面残留占着端口。
# 出错那一刻 ZERR 是在出错的那句里面叫的：那句写着 >/dev/null 时，收拾现场印的截图、页面跟着扔进 /dev/null，一句都看不到
# （待定 83 本机实测：截图拍了，话没印）。先记下本来的输出，收拾现场一律印到那里
exec {scene_out}>&1 {scene_err}>&2
trap 'cleanup >&$scene_out 2>&$scene_err' EXIT INT TERM
trap 'cleanup >&$scene_out 2>&$scene_err' ZERR
check() {
  local name=$1 expression=$2 output
  output=$(ab eval "$expression" 2>&1) || { print -r -- "✗ $name：$output"; return 1; }
  [[ "$output" == "true" ]] || { print -r -- "✗ $name：实际 $output"; return 1; }
  print -r -- "✓ $name"
}
# 后台收到了什么：假后台记在 collected.json；真后台的从临时资料库里整理成同样的样子再核对
saved_on_backend() {
  local file="$data_dir/collected.json"
  if [[ -n $real ]]; then
    file="$work/真后台收到的.json"
    python3 "$here/真后台收到的.py" "$library" >"$file"
  fi
  python3 - "$file" "$@"
}
button() { print -r -- "document.querySelector(\"[data-case='$1'] .himind-save-button\")"; }
# 点击、悬停前先把元素滚到窗口正中：agent-browser 只看元素顶边在不在窗口里，按钮只露出一两像素时它不滚动、直接点中心，
# 就点到窗口外去了（GitHub 上 557 高的窗口里实测，点击丢了、什么都没发生）。
act() { ab scrollintoview "$2" >/dev/null && ab "$1" "$2" >/dev/null; }
state_is() { ab wait --fn "$(button $1)?.dataset.state === '$2'" >/dev/null || { print -r -- "✗ 等 $1 变成 $2 超时，实际：$(ab eval "$(button $1)?.dataset.state + ' / ' + document.getElementById('himind-toast')?.textContent")"; cat "$work/backend.log"; return 1; }; }
# 等到条件成立（结果要正好是 true，返回诊断文字不算）；超时就和 check 一样报出实际值。
expect() { ab wait --fn "($2) === true" >/dev/null 2>&1 || true; check "$1" "$2"; }
# 这几条推文的按钮全是蓝勾（长文上下两个操作栏各一个，都要是）。
all_saved() { print -r -- "[$(printf "'%s'," "$@")].every((id) => { const found=document.querySelectorAll(\"[data-case='\" + id + \"'] .himind-save-button\"); return found.length > 0 && [...found].every((b) => b.dataset.state === 'saved'); })"; }
toast_has() { ab wait --fn "document.getElementById('himind-toast')?.style.visibility === 'visible' && document.getElementById('himind-toast').textContent.includes('$1')" >/dev/null || { print -r -- "✗ 等提示「$1」超时，实际：$(ab eval "document.getElementById('himind-toast')?.textContent + ' / ' + document.getElementById('himind-toast')?.style.visibility")"; return 1; }; }
# 拨 himind 设置里某个来源的自动保存（抖音、YouTube、Reddit 那几段用）：假后台照资料目录里的 auto_save.json，真后台照设置接口拨 <来源>_auto_save
auto_save_switch() {
  if [[ -z $real ]]; then print -r -- "{\"$1\": $2}" >"$data_dir/auto_save.json"; return; fi
  local code=$(curl -s -o "$work/拨开关.txt" -w '%{http_code}' -X PUT -H 'Content-Type: application/json' \
    --data "{\"$1_auto_save\": $2}" "http://127.0.0.1:$backend_port/v1/settings")
  [[ $code == 200 ]] || { print -r -- "✗ 真后台拨 $1 自动保存没成（$code）：$(cat "$work/拨开关.txt")"; return 1; }
}
# 新版推特（2026-12）那一排：按钮跟在分享后面、在同一格里，图标和分享的竖直居中对齐、中心隔一个方格（$3，推特自己图标的间距），
# 按钮那格的右边就是操作栏的右边，图标 $2 px。
aligned() {
  print -r -- "(() => { const bar=document.querySelector(\"$1\"); const share=bar.querySelector('[data-engagement-action=share]');
    const mine=share.parentElement.lastElementChild; if (!mine?.classList.contains('himind-save-button')) return 'not-last';
    const s=share.querySelector('svg').getBoundingClientRect(), icon=mine.querySelector('svg').getBoundingClientRect(), box=mine.getBoundingClientRect();
    const dy=Math.abs((icon.top+icon.height/2)-(s.top+s.height/2)), dx=(icon.left+icon.width/2)-(s.left+s.width/2);
    const edge=bar.getBoundingClientRect().right-box.right;
    const fine=dy<0.5 && Math.abs(dx-$3)<0.5 && Math.abs(edge)<0.5 && Math.abs(icon.width-$2)<0.01 && box.width===$3;
    return fine ? true : JSON.stringify({dy,dx,edge,w:icon.width,box:box.width}); })()"
}

# 这个文件夹里叫「…单元测试.mjs」的都跑，不手写名单（防：新加了一份忘了写进来，谁也不知道它没跑）
unit_tests=("$here"/*单元测试.mjs)
node --test "${unit_tests[@]}" >"$work/单元测试.txt" 2>&1 || { cat "$work/单元测试.txt"; exit 1; }
print -r -- "✓ 单元测试：$(grep -c '^✔' "$work/单元测试.txt") 组全过（抽取、合并、打包、抓取、保存流程、公众号拼包、小红书认编号和拼包、抖音记作品评论和拼包、YouTube 记视频字幕和拼包、自动保存、报到和自己更新、网页认网址和原版、小圆钮让位和关掉）"

cp -R "$extension_root" "$extension_copy"
rm -rf "$extension_copy/检查"
node - "$extension_copy" "$backend_port" "$page_port" "$wechat_port" "$xhs_port" "$douyin_port" "$youtube_port" "$reddit_port" "$web_port" <<'NODE'
const fs = require("fs");
const path = require("path");
const [dir, backendPort, pagePort, wechatPort, xhsPort, douyinPort, youtubePort, redditPort, webPort] = process.argv.slice(2);
const manifestFile = path.join(dir, "manifest.json");
const manifest = JSON.parse(fs.readFileSync(manifestFile, "utf8"));
if (manifest.content_scripts.some((entry) => entry.matches.some((m) => m.includes("127.0.0.1")))) {
  throw new Error("正式 manifest 不能放行本机页面");
}
// 公众号只在文章页（/s 开头的地址）起作用：别的微信页面（公众平台后台、验证页）不装插件
const isWechat = (entry) => entry.matches.some((m) => m.includes("mp.weixin.qq.com"));
const wechat = manifest.content_scripts.filter(isWechat);
if (wechat.length !== 1 || wechat[0].matches.some((m) => !/^https?:\/\/mp\.weixin\.qq\.com\/s\*$/.test(m))) {
  throw new Error("公众号应该只放行文章页，实际 " + JSON.stringify(wechat.map((entry) => entry.matches)));
}
// 小红书只在网页版（www.xiaohongshu.com）起作用：页面那一层一组、插件这一层一组
const isXhs = (entry) => entry.matches.some((m) => m.includes("xiaohongshu.com"));
const xhs = manifest.content_scripts.filter(isXhs);
if (xhs.length !== 2 || xhs.some((entry) => JSON.stringify(entry.matches) !== JSON.stringify(["https://www.xiaohongshu.com/*"]))) {
  throw new Error("小红书应该只放行网页版，实际 " + JSON.stringify(xhs.map((entry) => entry.matches)));
}
// 抖音只在网页版（www.douyin.com）起作用：页面那一层一组、插件这一层一组
const isDouyin = (entry) => entry.matches.some((m) => m.includes("douyin.com"));
const douyin = manifest.content_scripts.filter(isDouyin);
if (douyin.length !== 2 || douyin.some((entry) => JSON.stringify(entry.matches) !== JSON.stringify(["https://www.douyin.com/*"]))) {
  throw new Error("抖音应该只放行网页版，实际 " + JSON.stringify(douyin.map((entry) => entry.matches)));
}
// YouTube 只在网页版（www.youtube.com）起作用：页面那一层一组、插件这一层一组
const isYoutube = (entry) => entry.matches.some((m) => m.includes("youtube.com"));
const youtube = manifest.content_scripts.filter(isYoutube);
if (youtube.length !== 2 || youtube.some((entry) => JSON.stringify(entry.matches) !== JSON.stringify(["https://www.youtube.com/*"]))) {
  throw new Error("YouTube 应该只放行网页版，实际 " + JSON.stringify(youtube.map((entry) => entry.matches)));
}
// Reddit 只在新版网页（www.reddit.com）起作用：页面一开始记原文的一组、放按钮的一组；旧版 old.reddit.com 不认
const isReddit = (entry) => entry.matches.some((m) => m.includes("reddit.com"));
const reddit = manifest.content_scripts.filter(isReddit);
if (reddit.length !== 2 || reddit.some((entry) => JSON.stringify(entry.matches) !== JSON.stringify(["https://www.reddit.com/*"]))) {
  throw new Error("Reddit 应该只放行新版网页，实际 " + JSON.stringify(reddit.map((entry) => entry.matches)));
}
// 普通网页（网页这条线第 02 张）一组，别的平台和本机都排除在外；检查里它只放行仿的普通网页，别的仿页面上照旧没有小圆钮
const isWeb = (entry) => entry.matches.includes("https://*/*");
if (manifest.content_scripts.filter(isWeb).length !== 1) throw new Error("普通网页应该只有一组");
// 本机只连 17861；网页那两条是点了保存时把取正文的那一份放进网页要的
const official = ["http://127.0.0.1:17861/*", "http://*/*", "https://*/*"];
if (JSON.stringify(manifest.host_permissions) !== JSON.stringify(official)) {
  throw new Error("正式 manifest 应该只放行 " + official + "，实际 " + JSON.stringify(manifest.host_permissions));
}
manifest.host_permissions = [`http://127.0.0.1:${backendPort}/*`, `http://127.0.0.1:${webPort}/*`, `http://localhost:${webPort}/*`]; // localhost：仿网页的框
// 每组脚本放行它自己的仿页面：推特的放行仿推特页面，公众号、小红书、抖音、YouTube、Reddit 的各放行各自的仿页面
const portOf = (entry) => (isWechat(entry) ? wechatPort : isXhs(entry) ? xhsPort : isDouyin(entry) ? douyinPort
  : isYoutube(entry) ? youtubePort : isReddit(entry) ? redditPort : isWeb(entry) ? webPort : pagePort);
for (const entry of manifest.content_scripts) {
  const fake = `http://127.0.0.1:${portOf(entry)}/*`;
  if (isWeb(entry)) {
    entry.matches = [fake];
    delete entry.exclude_matches;
  } else entry.matches.push(fake);
}
fs.writeFileSync(manifestFile, JSON.stringify(manifest, null, 2));
const protocolFile = path.join(dir, "通用", "协议.js");
const protocol = fs.readFileSync(protocolFile, "utf8");
const line = "const DEFAULT_PORT = 17861;";
if (protocol.split(line).length !== 2) throw new Error("通用/协议.js 里找不到唯一一行 " + line);
fs.writeFileSync(protocolFile, protocol.replace(line, `const DEFAULT_PORT = ${backendPort};`));
// 小圆钮那一层正式的是关着的（网页看不进去）；检查要看里面，副本改成看得进去的
const dotFile = path.join(dir, "平台", "网页", "小圆钮.js");
const dot = fs.readFileSync(dotFile, "utf8");
if (dot.split('mode: "closed"').length !== 2) throw new Error("小圆钮那一层应该是关着的（closed），只写一处");
fs.writeFileSync(dotFile, dot.replace('mode: "closed"', 'mode: "open"'));
NODE
print -r -- "✓ 临时 manifest：正式文件只认 x.com、公众号文章页、小红书、抖音、YouTube、新版 Reddit 的网页版，普通网页一组把这些都排除在外，本机只连 17861；检查用的副本才放行各自的仿页面"
! grep -rq 17861 "$extension_copy" || { print -r -- "✗ 检查用的插件副本里还有 17861：$(grep -rl 17861 "$extension_copy")"; exit 1; }
print -r -- "✓ 检查用的插件副本只连检查自己的端口（$backend_port），碰不到正式 himind 的 17861"

start_backend
node "$here/仿推特页面.mjs" "$page_port" >"$work/page.log" 2>&1 &
page_pid=$!
sleep 0.5
ab open "http://127.0.0.1:$page_port/home" >/dev/null
browser_open=1
check "浏览器在无窗口模式：不在屏幕上弹窗口，用户动鼠标也打断不了悬停类检查" "navigator.userAgent.includes('HeadlessChrome')"
# 插件装上就报到（插件跟着himind走第 02 张）：后台记下了插件自己的版本。假后台记在 hellos.json，真后台问设置里的插件状态（不带 Origin）
plugin_version=$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["version"])' "$extension_root/manifest.json")
reported() {
  if [[ -n $real ]]; then
    curl -s "http://127.0.0.1:$backend_port/v1/plugin" | python3 -c 'import json, sys; print(json.load(sys.stdin).get("version") or "")'
  else
    python3 -c 'import json, pathlib, sys; p = pathlib.Path(sys.argv[1]); print(json.loads(p.read_text())[-1]["plugin"] if p.exists() else "")' \
      "$data_dir/hellos.json"
  fi
}
for _ in {1..50}; do [[ $(reported) == $plugin_version ]] && break; sleep 0.2; done
[[ $(reported) == $plugin_version ]] || { print -r -- "✗ 插件装上没报到：${backend_name}记下的是「$(reported)」，应该是 $plugin_version"; exit 1; }
print -r -- "✓ 插件装上就向${backend_name}报到，说了自己是 $plugin_version（防：装上插件、没看推特之前 himind 一直写没连上）"
if [[ -n $only ]]; then
  source "$here/${only}端到端.sh"
  print -r -- "只跑了「$only」这一段"
  exit 0
fi
ab wait --fn "window.homeReady === true && document.querySelectorAll('.himind-save-button').length >= 6" >/dev/null
check "首页：每条普通推文一个按钮，广告没有" "document.querySelectorAll('article .himind-save-button').length === 6 && !$(button 900) && [...document.querySelectorAll('article')].every((a) => a.querySelectorAll('.himind-save-button').length <= 1)"
check "转推卡按原文编号存；引用卡里的时间不被误认成本条" "$(button 301)?.dataset.himindId === '301' && $(button 600)?.dataset.himindId === '600'"
check "普通操作栏：跟在分享后面占一格，和分享图标竖直居中、隔一格、在最右边" "$(aligned "[data-case='100'] .bar" 20 36)"
act hover "[data-case='100'] .himind-save-button"
ab wait --fn "document.getElementById('himind-tooltip')?.style.visibility === 'visible'" >/dev/null
check "悬停说明完整显示在最上层，不被下一条推文盖住、不出窗口（v0.3.0 被切掉）" "(() => { const tip=document.getElementById('himind-tooltip'); const r=tip.getBoundingClientRect(); tip.style.pointerEvents='auto'; const hit=document.elementFromPoint(r.left+r.width/2, r.top+r.height/2); tip.style.pointerEvents='none'; return hit===tip && tip.textContent==='保存到 himind' && r.left>=0 && r.right<=innerWidth && r.top>=0 && r.bottom<=innerHeight; })()"
# 底色有 0.2 秒渐变；刚启动的浏览器偶尔在渐变走完前就被取值（五遍里见过一遍），所以等它到位。
expect "悬停有推特那样的淡蓝圆底" "(() => { const b=$(button 100); const bg=getComputedStyle(b).backgroundColor; return bg === 'rgba(29, 155, 240, 0.1)' || JSON.stringify({bg, hover: b.matches(':hover'), animations: b.getAnimations().map((a) => a.playState + '@' + a.currentTime), clock: document.timeline.currentTime, visibility: document.visibilityState}); })()"

act click "[data-case='100'] .himind-save-button"
check "点了先转圈" "$(button 100)?.dataset.state === 'loading' || $(button 100)?.dataset.state === 'saved'"
state_is 100 saved
toast_has "已保存 @tester_a 的推文"
check "保存成功：蓝勾、提示带账号名，且没触发推特的「打开这条推文」" "$(button 100).querySelector('circle').getAttribute('fill') === '#1D9BF0' && window.cardClickCount === 0"
check "提示条点得穿，不挡底下推文的按钮" "getComputedStyle(document.getElementById('himind-toast')).pointerEvents === 'none'"
saved_on_backend <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))["100"]
assert saved["source"] == "x" and saved["action"] == "save" and saved["root"]["id"] == "100"
assert saved["raw"]["tweets"][0]["legacy"]["extended_entities"]["media"][0]["type"] == "photo"
PY
print -r -- "✓ ${backend_name}收到原样的推文原始数据（含图片）"

act click "[data-case='700'] .himind-save-button"
toast_has "这是一篇长文"
check "首页里只有开头的长文：只提示去长文页存，不发半截、按钮不变红" "$(button 700).dataset.state === 'default'"
saved_on_backend <<'PY'
import json, sys
assert "700" not in json.load(open(sys.argv[1]))
PY
print -r -- "✓ ${backend_name}没收到半截长文"

act click "[data-case='801'] .himind-save-button"
toast_has "第一条尚未加载"
check "推文串第一条没加载的回复：只提示去详情页存，不存半截、按钮不变红" "$(button 801).dataset.state === 'default'"
saved_on_backend <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))
assert "800" not in saved and "801" not in saved, list(saved)
PY
print -r -- "✓ ${backend_name}没收到半截推文串"

ab focus "[data-case='600'] .himind-save-button" >/dev/null
ab press Enter >/dev/null
state_is 600 saved
check "键盘回车也能存，且不触发推特的快捷键" "window.shortcutCount === 0"

ab tab new "http://127.0.0.1:$page_port/home" >/dev/null
ab wait --fn "window.homeReady === true && $(button 100)?.dataset.state === 'saved'" >/dev/null
print -r -- "✓ 新开的页面：按钮出现后问 himind，存过的直接是蓝勾"
ab tab t1 >/dev/null
act click "[data-case='102'] .himind-save-button"
state_is 102 saved
ab tab t2 >/dev/null
ab wait --fn "$(button 102)?.dataset.state === 'saved'" >/dev/null
print -r -- "✓ 一个标签页存好，另一个标签页同一条立刻变蓝勾"
ab tab close >/dev/null
ab tab t1 >/dev/null

ab find role button click --name "进入长文页" >/dev/null
ab wait --fn "window.articleReady === true && document.querySelectorAll(\"[data-case='700'] .himind-save-button\").length === 2" >/dev/null
check "长文页：标题下和文末两个操作栏都有按钮，各自对齐、大小跟推特图标走" "$(aligned "[data-case='700'] .bar.top" 20 36) && $(aligned "[data-case='700'] .bar.bottom" 21.33 40)"
act click "[data-case='701'] .himind-save-button"
toast_has "已保存 @writer 的长文，含 2 条评论"
check "点评论存的是整篇长文：长文上下两个按钮和每条评论一起变蓝勾" "$(all_saved 700 701 702)"
saved_on_backend <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
saved = data["700"]
assert "701" not in data, list(data)
assert saved["root"]["id"] == "700"
assert [t["rest_id"] for t in saved["raw"]["tweets"]] == ["700", "701", "702"], saved["raw"]["tweets"]
root = saved["raw"]["tweets"][0]
content = root["article"]["article_results"]["result"]["content_state"]
assert len(content["blocks"]) == 4 and "entity_map" not in content, content
assert content["entityMap"][0]["value"]["data"]["mediaItems"][0]["mediaId"] == "m1", content["entityMap"]
assert content["blocks"][1]["entityRanges"][0]["key"] == 1 and root["legacy"]["created_at"], root
PY
if [[ -n $real ]]; then
  python3 - "$library" <<'PY'
import re, sqlite3, sys
from pathlib import Path
library = Path(sys.argv[1])
folder, = sqlite3.connect(str(library / "数据库" / "核心库.sqlite")).execute("SELECT folder FROM items WHERE source_id = '700'").fetchone()
text = (library / folder / "内容.md").read_text(encoding="utf-8")
# 检查用的后台不下载（--offline），没下的图写原地址
pattern = r"### 第一节\s+虚构长文的第一段，链到\[别处\]\(https://example\.invalid/elsewhere\)。\s+!\[\]\(https://img\.invalid/inline\.jpg[^)]*\)\s+- 要点一"
assert re.search(pattern, text), text
PY
fi
print -r -- "✓ ${backend_name}收到长文全文和已加载的评论，记在长文名下，没另记一条评论；新版长文页单独送来的全文换回了旧写法（防：长文页点保存说只加载了开头）"

ab find role button click --name "返回首页（不请求）" >/dev/null
ab wait --fn "location.pathname === '/home' && $(button 700)?.dataset.state === 'saved'" >/dev/null
print -r -- "✓ 站内回到首页（推特不重新请求），刚存的长文在首页也是蓝勾"

ab find role button click --name "进入详情" >/dev/null
ab wait --fn "window.detailReady === true && $(button 104)" >/dev/null
check "详情页主推文：大操作栏里也对齐，按钮跟着变大；认的是底下那个时间，不是视频上「来自某某」、引用卡、浏览数" "$(aligned ".focal .bar" 21.33 40) && $(button 100)?.dataset.himindId === '100'"
expect "进详情页：首页存过的对话，主推文、推文串第二条、评论直接全是蓝勾" "$(all_saved 100 105 103 104)"
act click "[data-case='104'] .himind-save-button"
toast_has "已重新抓取，现含 2 条评论"
check "重新抓取后整个对话仍是蓝勾" "$(all_saved 100 105 103 104)"
saved_on_backend <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
saved = data["100"]
assert saved["action"] == "refresh" and saved["root"]["id"] == "100", saved["action"]
assert [t["rest_id"] for t in saved["raw"]["tweets"]] == ["100", "103", "104", "105"], saved["raw"]["tweets"]
assert not {"103", "104", "105"} & set(data), list(data)
PY
print -r -- "✓ 点评论：重新抓取整个对话（主推文、推文串、评论），仍记在第一条名下，别的对话不混进来"

ab find role button click --name "复用第一张卡片" >/dev/null
ab wait --fn "$(button 201)" >/dev/null
check "推特把卡片换成别的推文后，按钮跟着换成新编号，旧按钮不残留" "$(button 201).dataset.himindId === '201' && document.querySelectorAll(\"[data-case='201'] .himind-save-button\").length === 1"
expect "换上来的是已存对话里的评论：数据到了就变蓝勾" "$(button 201)?.dataset.state === 'saved'"

ab find role button click --name "只改第一张卡片的链接" >/dev/null
ab wait --fn "$(button 202)?.dataset.himindId === '202'" >/dev/null
print -r -- "✓ 推特只改链接地址、不换节点时，按钮也跟着换成新编号"
ab find role button click --name "复用第一张卡片" >/dev/null
ab wait --fn "$(button 201)" >/dev/null

ab find role button click --name "用 fetch 加载新卡片" >/dev/null
ab wait --fn "$(button 200)" >/dev/null
act click "[data-case='200'] .himind-save-button"
state_is 200 saved
print -r -- "✓ 推特改用 fetch 发请求时也能收到内容并保存"

# 下面「已存过」「故意出错」两步要后台配合演，对着真后台跑时也换成假后台
[[ -n $real ]] && start_fake
ab find role button click --name "加载已收过卡片" >/dev/null
ab wait --fn "$(button 400)" >/dev/null
act click "[data-case='400'] .himind-save-button"
toast_has "此前已保存"
check "himind 说已存过：蓝勾并说明" "$(button 400).dataset.state === 'saved'"

ab find role button click --name "加载离线卡片" >/dev/null
ab wait --fn "$(button 500)" >/dev/null
start_fake --fail-next 1 --delay-ms 400
# 按钮一变成转圈就当场记下它转不转，检查看记下的那份：机器忙时点完再去看，假后台压的 400 毫秒早过了、已经是红叹号（2026-12-02 CI 偶发过）
ab eval "(() => { const b = $(button 500); window.__himindSpin = null; new MutationObserver((_, watcher) => { if (b.dataset.state !== 'loading') return; window.__himindSpin = getComputedStyle(b.querySelector('svg')).animationName; watcher.disconnect(); }).observe(b, { attributes: true, attributeFilter: ['data-state'] }); })()" >/dev/null
act click "[data-case='500'] .himind-save-button"
check "等 himind 回话时是转圈" "window.__himindSpin === 'himind-save-spin'"
state_is 500 failed
toast_has "Fake backend failure"
act hover "[data-case='500'] .himind-save-button"
ab wait --fn "document.getElementById('himind-tooltip')?.textContent === '保存失败，点按重试'" >/dev/null
check "himind 拒收：红感叹号，悬停说明可以重试" "$(button 500).querySelector('circle').getAttribute('fill') === '#FF2D55'"
# 对着真后台跑时，重发这一步换回真后台：拒收过一次的，再点要真的存进资料库
[[ -n $real ]] && start_backend
act click "[data-case='500'] .himind-save-button"
state_is 500 saved
print -r -- "✓ 再点红感叹号：重发成功变蓝勾"
if [[ -n $real ]]; then
  saved_on_backend <<'PY'
import json, sys
assert json.load(open(sys.argv[1]))["500"]["root"]["id"] == "500"
PY
  print -r -- "✓ 真后台关了又开：拒收过一次的重发后存进资料库"
fi

stop_backend
act click "[data-case='501'] .himind-save-button"
state_is 501 failed
toast_has "无法连接 himind"
# 不在检查里点它：点了会把这台电脑上真的 himind 打开
check "himind 没开：红感叹号，提示带一个点得到的「打开 himind」，提示别处照样点得穿（防：只说连不上，用户不知道怎么办；整条提示挡住底下的推文）" "(() => { const b = document.querySelector('#himind-toast button'); return b?.textContent === '打开 himind' && getComputedStyle(b).pointerEvents === 'auto' && getComputedStyle(document.getElementById('himind-toast')).pointerEvents === 'none'; })()"

# 新版推特（2026-12）直接打开一条推文的链接（刷新、新标签页、从收件箱打开）：不发请求，数据跟着网页送来、推特自己 JSON.parse 拆开
start_backend
ab open "http://127.0.0.1:$page_port/direct/status/150" >/dev/null
ab wait --fn "window.directReady === true && !!$(button 150)" >/dev/null
check "直接打开推文链接：一个请求没发也有按钮，认的是这条自己" "window.graphqlCount === 0 && $(button 150)?.dataset.himindId === '150'"
act click "[data-case='150'] .himind-save-button"
state_is 150 saved
toast_has "已保存 @direct 的推文，含 1 条评论"
saved_on_backend <<'PY'
import json, sys
tweets = json.load(open(sys.argv[1]))["150"]["raw"]["tweets"]
assert [t["rest_id"] for t in tweets] == ["150", "151"], [t["rest_id"] for t in tweets]
legacy = tweets[0]["legacy"]
assert legacy["full_text"] == "虚构推文 150 https://t.co/p150" and legacy["created_at"] == "Thu Oct 22 08:00:00 +0000 2026", legacy
assert legacy["extended_entities"]["media"][0]["url"] == "https://t.co/p150", legacy
PY
if [[ -n $real ]]; then
  python3 - "$library" <<'PY'
import sqlite3, sys
from pathlib import Path
library = Path(sys.argv[1])
folder, = sqlite3.connect(str(library / "数据库" / "核心库.sqlite")).execute("SELECT folder FROM items WHERE source_id = '150'").fetchone()
text = (library / folder / "内容.md").read_text(encoding="utf-8")
assert "虚构推文 150" in text and "t.co/p150" not in text, text
PY
fi
print -r -- "✓ ${backend_name}收到直接打开的那条和评论：正文、发布时间、图片都补回了旧结构（防：新版推特上直接打开、刷新、从收件箱打开的推文存不了，存下的没正文）"

ab errors --json | python3 -c 'import json,sys; errors=json.load(sys.stdin)["data"]["errors"]; assert not errors, errors'
print -r -- "✓ 整个过程页面没有报错"
ab screenshot "$work/端到端检查.png" >/dev/null
print -r -- "截图：$work/端到端检查.png"

# 公众号文章页（公众号这条线第 02 张）：写在 公众号端到端.sh 里，用的是上面这些（浏览器、后台、核对的几个小函数）
source "$here/公众号端到端.sh"
# 小红书的笔记（小红书这条线第 02 张）：直接打开的、点开的那一层都放按钮，真点
source "$here/小红书端到端.sh"
# 抖音的视频（抖音这条线第 02 张）：直接打开的作品页、精选点开的那一层、推荐往下刷都放按钮，真点
source "$here/抖音端到端.sh"
# YouTube 的视频（YouTube这条线第 04 张）：视频页「分享」后面、Shorts 那一列「分享」下面放按钮，换视频跟着走，真点
source "$here/YouTube端到端.sh"
# Reddit 的帖子（Reddit这条线第 02 张）：帖子页、版块列表里每一篇「Share」后面放圆钮，存的是原文不是翻译插件的中文，真点
source "$here/Reddit端到端.sh"
# 普通网页（网页这条线第 02 张）：右下角小圆钮，取正文，站内跳转，没有正文的网页，真点
source "$here/网页端到端.sh"
# 收件箱里的推文（公众号这条线第 17 张）：打开收件箱里等着的那条推文就存
source "$here/推文收件箱端到端.sh"
# 插件自己更新（插件跟着himind走第 03 张）：要关掉浏览器重新装一遍插件，放在最后
source "$here/自己更新端到端.sh"
