#!/bin/zsh
# 插件检查：先跑单元测试，再把插件装进后台浏览器，在仿推特页面上真点一遍。
# 每个 ✓ 后面写着它防什么问题；临时数据和截图只留在 /tmp。
#   跑检查.sh          插件对着假后台（假后台.py）
#   跑检查.sh 真后台    插件对着真的 himind 后台（app/ 里的 Agent，先编译），资料库是临时建的；
#                     要后台故意出错、故意答「已存过」的那两步换成假后台，出错后重发那一下换回真后台，其余都对着真后台
#   跑检查.sh 假后台 网页   只跑一段（推特、公众号、小红书、抖音、YouTube、哔哩哔哩、哔哩哔哩封面、哔哩哔哩图文、哔哩哔哩列表、Reddit、Instagram、网页、GitHub、推文收件箱、自己更新），改哪段调那段
#   HIMIND_PLUGIN_SHARE=2/4 跑检查.sh   几台机器一起跑（GitHub 上）：只跑四份里的第二份，照 各段秒数.txt 分匀（web/checks/lib/shares.zsh）
#   再加 HIMIND_PLUGIN_LANES=3：一台机器上同时开三个浏览器跑（几份同时跑.sh）
set -euo pipefail
export PYTHONDONTWRITEBYTECODE=1

here=${0:A:h}
(( ${HIMIND_PLUGIN_LANES:-1} == 1 )) || exec zsh "$here/几份同时跑.sh" "$@"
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
# 后台里断网试放会动的网页、照原版拍封面要苹果的网页引擎：Linux 上的后台做不到，靠它的那几步只在 Mac 上查
apple=""
[[ $OSTYPE != darwin* ]] || apple=1
# Linux 上没有钥匙串，后台的替身把钥匙存在这个文件里（app/Linux/Security）；Mac 上没人看它
export HIMIND_LINUX_KEYCHAIN="$work/钥匙"
if [[ -n $real ]]; then
  backend_name=真后台
  if [[ -n ${HIMIND_SWIFT_BIN-} ]]; then
    agent="$HIMIND_SWIFT_BIN/Agent"  # 工具/跑检查.py 已经统一编好（同时跑的后台检查一直锁着编译目录）
  else
    swift build --package-path "$repo/app" --product Agent >"$work/编译后台.txt" 2>&1 || { cat "$work/编译后台.txt"; exit 1; }
    agent="$(swift build --package-path "$repo/app" --show-bin-path)/Agent"
  fi
fi
extension_copy="$work/extension"
mkdir -p "$data_dir"
# 后台（假的或真的）和各个仿页面各挑一个空着的端口、互不相同，绝不用正式 himind 的 17861：用户开着 himind 时，
# 检查的假数据不会交到真资料库里，也不会和它抢端口（检查用的插件副本只连这里挑的端口，见下面改 manifest 那步）。
# 一台机器上同时跑几份时（几份同时跑.sh）每份从自己那一段里挑（HIMIND_PLUGIN_PORTS 起的一百个），不会两份挑中同一个
free_port() {
  python3 -c '
import socket, sys
start, taken = int(sys.argv[1]), sys.argv[2].split()
for port in (range(start, start + 100) if start else [0]):
    if str(port) in taken: continue
    try:
        with socket.socket() as s: s.bind(("127.0.0.1", port)); print(s.getsockname()[1])
        break
    except OSError: pass
' ${HIMIND_PLUGIN_PORTS:-0} "$taken"
}
taken=" "
pick_port() {  # $1：放端口的变量名；前面挑走的不再要
  local port=$(free_port)
  while [[ $taken == *" $port "* ]]; do port=$(free_port); done
  taken+="$port "
  typeset -g "$1=$port"
}
# 后台、仿推特页面，和仿公众号、小红书、抖音、YouTube、Reddit、普通网页、哔哩哔哩、GitHub、Instagram 的页面（各段用各自的）
for name in backend page wechat xhs douyin youtube reddit web bili github instagram; do pick_port ${name}_port; done

backend_pid=""
page_pid=""
wechat_pid=""
xhs_pid=""
douyin_pid=""
youtube_pid=""
reddit_pid=""
web_pid=""
bili_pid=""
github_pid=""
instagram_pid=""
browser_open=""
source "$here/看页面.sh"
# agent-browser 只在浏览器启动时装扩展；每轮先关自己的会话，防止沿用上一轮的副本。
AGENT_BROWSER_SESSION="$session" agent-browser close >/dev/null 2>&1 || true
stop_backend() {
  [[ -z "$backend_pid" ]] && return
  kill "$backend_pid" 2>/dev/null || true
  wait "$backend_pid" 2>/dev/null || true
  backend_pid=""
}
# 等一件事成立，最多一分钟：soon 命令…（回成就算）。平常零点几秒就成；电脑很忙时，开一个小服务、插件重新加载一回都要十几秒
soon() { local limit=$((SECONDS + 60)); until "$@"; do (( SECONDS < limit )) || return 1; sleep 0.1; done; }
# 等一个本机服务开起来：wait_url 地址 名字 它的日志
wait_url() {
  soon curl -s --max-time 5 -o /dev/null "$1" && return
  print -r -- "✗ $2 等了一分钟还没开起来："; cat "$3"; return 1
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
cleanup() {
  local result=$?
  # 没通过时先留截图和现场再关浏览器（CI 会把这个临时目录传回来）；只留一次，浏览器没开过就不留。
  if (( result )) && [[ -n $browser_open ]]; then
    browser_open=""
    # 出错那句在哪个文件第几行：从最外面往里找，跳过「把那一段 source 进来」的那几行（各平台的检查各在各的文件里）
    local at line=""
    for at in ${(Oa)funcfiletrace}; do
      line=$(sed -n "${at##*:}p" "${at%:*}" 2>/dev/null)
      [[ ${line//[[:space:]]/} == source* ]] || break
    done
    [[ $at == *:<-> ]] && print -r -- "停在 ${${at%:*}:t} 第 ${at##*:} 行：$line"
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
  [[ -n "$bili_pid" ]] && { kill "$bili_pid" 2>/dev/null || true; wait "$bili_pid" 2>/dev/null || true; }
  [[ -n "$web_pid" ]] && { kill "$web_pid" 2>/dev/null || true; wait "$web_pid" 2>/dev/null || true; }
  [[ -n "$instagram_pid" ]] && { kill "$instagram_pid" 2>/dev/null || true; wait "$instagram_pid" 2>/dev/null || true; }
  [[ -n "$github_pid" ]] && { kill "$github_pid" 2>/dev/null || true; wait "$github_pid" 2>/dev/null || true; }
  AGENT_BROWSER_SESSION="$session" agent-browser close >/dev/null 2>&1 || true
}
# zsh 在 set -e 下因函数出错退出时不跑 EXIT 钩子（实测），出错那一刻用 ZERR 也清理一次，免得假后台和仿推特页面残留占着端口。
# 出错那一刻 ZERR 是在出错的那句里面叫的：那句写着 >/dev/null 时，收拾现场印的截图、页面跟着扔进 /dev/null，一句都看不到
# （待定 83 本机实测：截图拍了，话没印）。先记下本来的输出，收拾现场一律印到那里
exec {scene_out}>&1 {scene_err}>&2
trap 'cleanup >&$scene_out 2>&$scene_err' EXIT INT TERM
trap 'cleanup >&$scene_out 2>&$scene_err' ZERR
# 后台收到了什么：假后台记在 collected.json；真后台的从临时资料库里整理成同样的样子再核对
saved_on_backend() {
  local file="$data_dir/collected.json"
  if [[ -n $real ]]; then
    file="$work/真后台收到的.json"
    python3 "$here/真后台收到的.py" "$library" >"$file"
  fi
  python3 - "$file" "$@"
}
# 拨 himind 设置里某个来源的自动保存（抖音、YouTube、Reddit 那几段用）：假后台照资料目录里的 auto_save.json，真后台照设置接口拨 <来源>_auto_save
auto_save_switch() {
  if [[ -z $real ]]; then print -r -- "{\"$1\": $2}" >"$data_dir/auto_save.json"; return; fi
  local code=$(curl -s -o "$work/拨开关.txt" -w '%{http_code}' -X PUT -H 'Content-Type: application/json' \
    --data "{\"$1_auto_save\": $2}" "http://127.0.0.1:$backend_port/v1/settings")
  [[ $code == 200 ]] || { print -r -- "✗ 真后台拨 $1 自动保存没成（$code）：$(cat "$work/拨开关.txt")"; return 1; }
}

# 这个文件夹里叫「…单元测试.mjs」的都跑，不手写名单（防：新加了一份忘了写进来，谁也不知道它没跑）
# 一台机器上同时跑几份时只有第一份跑它（HIMIND_PLUGIN_UNITS=no 是不跑）；
# 对着真后台、又只跑其中一份的也不跑：这些不碰后台，假后台那边跑过了
unit_tests=("$here"/*单元测试.mjs)
if [[ ${HIMIND_PLUGIN_UNITS:-yes} == yes && ( -z $real || -z ${HIMIND_PLUGIN_SHARE-} ) ]]; then
  node --test "${unit_tests[@]}" >"$work/单元测试.txt" 2>&1 || {
    cat "$work/单元测试.txt"
    # node 给没过的画 ✖，检查页上只挂带 ✗ 的行：没过的每条另写一行
    sed -n '/failing tests:$/d; s/^✖ /✗ 单元测试没过：/p' "$work/单元测试.txt" | sort -u
    exit 1
  }
  unit_names="抽取、合并、打包、抓取、保存流程、公众号拼包、小红书认编号和拼包、抖音记作品评论和拼包、\
YouTube 记字幕和拼包、\
哔哩哔哩认视频和拼包、Instagram 认编号和拼包、自动保存、报到和自己更新、网页认网址和原版、小圆钮让位和关掉"
  print -r -- "✓ 单元测试：$(grep -c '^✔' "$work/单元测试.txt") 组全过（$unit_names）"
fi

cp -R "$extension_root" "$extension_copy"
rm -rf "$extension_copy/检查"
cp "$here/记提示.js" "$extension_copy/"
node - "$extension_copy" "$backend_port" "$page_port" "$wechat_port" "$xhs_port" "$douyin_port" "$youtube_port" "$reddit_port" "$web_port" "$bili_port" \
  "$github_port" "$instagram_port" <<'NODE'
const fs = require("fs");
const path = require("path");
const [dir, backendPort, pagePort, wechatPort, xhsPort, douyinPort, youtubePort, redditPort, webPort, biliPort,
  githubPort, instagramPort] = process.argv.slice(2);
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
// 哔哩哔哩只在主站、搜索、动态和 UP 主空间（www、search、t、space）起作用：页面那一层一组、插件这一层一组；直播（live.）不装
const isBili = (entry) => entry.matches.some((m) => m.includes("bilibili.com"));
const bili = manifest.content_scripts.filter(isBili);
const biliSites = ["www", "search", "t", "space"].map((one) => `https://${one}.bilibili.com/*`).join();
if (bili.length !== 2 || bili.some((entry) => entry.matches.join() !== biliSites)) {
  throw new Error("哔哩哔哩应该只放行主站、搜索、动态和 UP 主空间，实际 " + JSON.stringify(bili.map((entry) => entry.matches)));
}
// Instagram 只在网页版（www.instagram.com）起作用：页面那一层一组、插件这一层一组
const isInstagram = (entry) => entry.matches.some((m) => m.includes("instagram.com"));
const instagram = manifest.content_scripts.filter(isInstagram);
if (instagram.length !== 2 || instagram.some((entry) => JSON.stringify(entry.matches) !== JSON.stringify(["https://www.instagram.com/*"]))) {
  throw new Error("Instagram 应该只放行网页版，实际 " + JSON.stringify(instagram.map((entry) => entry.matches)));
}
// GitHub（GitHub这条线第 02 张）用的还是小圆钮：自己这一组只管项目主页怎么认、交什么，排在普通网页那一组前面
const isGitHub = (entry) => entry.matches.some((m) => m.includes("github.com"));
const github = manifest.content_scripts.filter(isGitHub);
if (github.length !== 1 || JSON.stringify(github[0].matches) !== JSON.stringify(["https://github.com/*"])) {
  throw new Error("GitHub 应该只有一组、只放行 github.com，实际 " + JSON.stringify(github.map((entry) => entry.matches)));
}
// 普通网页（网页这条线第 02 张）一组，别的平台和本机都排除在外；检查里它只放行仿的普通网页、仿的 GitHub 和仿的动态老地址（真站上两样都装，看它让不让开），别的仿页面上照旧没有小圆钮
const isWeb = (entry) => entry.matches.includes("https://*/*");
if (manifest.content_scripts.filter(isWeb).length !== 1) throw new Error("普通网页应该只有一组");
// 本机只连 17861；网页那两条是点了保存时把取正文的那一份放进网页要的
const official = ["http://127.0.0.1:17861/*", "http://*/*", "https://*/*"];
if (JSON.stringify(manifest.host_permissions) !== JSON.stringify(official)) {
  throw new Error("正式 manifest 应该只放行 " + official + "，实际 " + JSON.stringify(manifest.host_permissions));
}
manifest.host_permissions = [backendPort, webPort, githubPort].map((port) => `http://127.0.0.1:${port}/*`)
  .concat(`http://localhost:${webPort}/*`); // localhost：仿网页的框
// 每组脚本放行它自己的仿页面：推特的放行仿推特页面，公众号、小红书、抖音、YouTube、Reddit 的各放行各自的仿页面
const portOf = (entry) => (isWechat(entry) ? wechatPort : isXhs(entry) ? xhsPort : isDouyin(entry) ? douyinPort
  : isYoutube(entry) ? youtubePort : isReddit(entry) ? redditPort : isBili(entry) ? biliPort : isGitHub(entry) ? githubPort
  : isInstagram(entry) ? instagramPort
  : isWeb(entry) ? webPort : pagePort);
for (const entry of manifest.content_scripts) {
  const fake = `http://127.0.0.1:${portOf(entry)}/*`;
  if (isWeb(entry)) {
    entry.matches = [fake, `http://127.0.0.1:${githubPort}/*`, `http://127.0.0.1:${biliPort}/9*`];
    delete entry.exclude_matches;
  } else entry.matches.push(fake);
}
// 记提示.js：每个仿页面上一开始就记着提示说过什么、按钮变过什么样
const fakes = [...new Set(manifest.content_scripts.flatMap((entry) => entry.matches.filter((one) => one.startsWith("http://127.0.0.1:"))))];
manifest.content_scripts.push({ matches: fakes, js: ["记提示.js"], run_at: "document_start", world: "MAIN" });
fs.writeFileSync(manifestFile, JSON.stringify(manifest, null, 2));
const protocolFile = path.join(dir, "通用", "协议.js");
const protocol = fs.readFileSync(protocolFile, "utf8");
const line = "const DEFAULT_PORT = 17861;";
if (protocol.split(line).length !== 2) throw new Error("通用/协议.js 里找不到唯一一行 " + line);
fs.writeFileSync(protocolFile, protocol.replace(line, `const DEFAULT_PORT = ${backendPort};`));
// 插件等 himind 回话，正式的最多等 10 秒，副本里等 60 秒：电脑很忙时小后台十几秒才回得出来，不该说成没连上（没开是马上就连不上，不靠它）
const workerFile = path.join(dir, "后台.js");
const worker = fs.readFileSync(workerFile, "utf8");
const within = "const REQUEST_TIMEOUT_MS = 10000;";
if (worker.split(within).length !== 2) throw new Error("后台.js 里找不到唯一一行 " + within);
fs.writeFileSync(workerFile, worker.replace(within, "const REQUEST_TIMEOUT_MS = 60000;"));
// 封面上存的要向哔哩哔哩的读接口要一次：副本里改成问仿页面，检查不真去哔哩哔哩
const biliFile = path.join(dir, "平台", "哔哩哔哩", "视频数据.js");
const biliData = fs.readFileSync(biliFile, "utf8");
const api = 'const API = "https://api.bilibili.com/x";';
if (biliData.split(api).length !== 2) throw new Error("哔哩哔哩的 视频数据.js 里找不到唯一一行 " + api);
fs.writeFileSync(biliFile, biliData.replace(api, `const API = "http://127.0.0.1:${biliPort}/x";`));
// 小圆钮那一层正式的是关着的（网页看不进去）；检查要看里面，副本改成看得进去的
const dotFile = path.join(dir, "平台", "网页", "小圆钮.js");
const dot = fs.readFileSync(dotFile, "utf8");
if (dot.split('mode: "closed"').length !== 2) throw new Error("小圆钮那一层应该是关着的（closed），只写一处");
fs.writeFileSync(dotFile, dot.replace('mode: "closed"', 'mode: "open"'));
// 带按钮的提示正式的留 8 秒，副本里留 60 秒：电脑忙时，从提示出来到点上「撤销」中间那几句命令就要十几秒
const tokensFile = path.join(dir, "通用", "视觉令牌.js");
const tokens = fs.readFileSync(tokensFile, "utf8");
const lifetime = "toastActionLifetime: 8000,";
if (tokens.split(lifetime).length !== 2) throw new Error("通用/视觉令牌.js 里找不到唯一一处 " + lifetime);
fs.writeFileSync(tokensFile, tokens.replace(lifetime, "toastActionLifetime: 60000,"));
NODE
print -r -- "✓ 临时 manifest：正式文件只认 x.com、公众号文章页、小红书、抖音、YouTube、哔哩哔哩、新版 Reddit、Instagram 的网页版，普通网页一组把这些都排除在外\
（哔哩哔哩只排除视频、番剧、课程、直播、专栏动态页；GitHub 不排除，项目主页另有一组），本机只连 17861；检查用的副本才放行各自的仿页面"
! grep -rq 17861 "$extension_copy" || { print -r -- "✗ 检查用的插件副本里还有 17861：$(grep -rl 17861 "$extension_copy")"; exit 1; }
print -r -- "✓ 检查用的插件副本只连检查自己的端口（$backend_port），碰不到正式 himind 的 17861"

start_backend
node "$here/仿推特页面.mjs" "$page_port" >"$work/page.log" 2>&1 &
page_pid=$!
wait_url "http://127.0.0.1:$page_port/home" 仿推特页面 "$work/page.log"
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
came_in() { [[ $(reported) == $plugin_version ]]; }
soon came_in || { print -r -- "✗ 插件装上没报到：${backend_name}记下的是「$(reported)」，应该是 $plugin_version"; exit 1; }
print -r -- "✓ 插件装上就向${backend_name}报到，说了自己是 $plugin_version（防：装上插件、没看推特之前 himind 一直写没连上）"
# 一段一段跑，每段一个文件，都用上面这些（浏览器、后台、核对的几个小函数），哪段都能单独跑：
#   推特：首页、长文页、详情页，直接打开一条；公众号：文章页标题下面；小红书：直接打开的、点开的那一层；
#   抖音：作品页、精选点开的那一层、推荐往下刷；YouTube：视频页、Shorts；哔哩哔哩：视频页；哔哩哔哩封面：首页、搜索结果；哔哩哔哩图文：专栏、动态页；
#   哔哩哔哩列表：动态首页、UP 主空间的动态；
#   Reddit：帖子页、版块列表；Instagram：首页、点开的那一层、帖子页、整屏短视频、作者主页；
#   网页：右下角小圆钮；GitHub：项目主页的小圆钮；推文收件箱：打开收件箱里等着的那条推文就存；自己更新：要关掉浏览器重新装一遍插件，放在最后
sections=(推特 公众号 小红书 抖音 YouTube 哔哩哔哩 哔哩哔哩封面 哔哩哔哩图文 哔哩哔哩列表 Reddit Instagram 网页 GitHub 推文收件箱 自己更新)
[[ -n $only ]] && sections=($only)
# 只跑其中一份：段的先后照上面的不变（自己更新照旧最后）。每一段都在某一份里：名单只有上面这一处，几份由机器数定
if [[ -n ${HIMIND_PLUGIN_SHARE-} ]]; then
  source "$repo/web/checks/lib/shares.zsh"
  my_share $HIMIND_PLUGIN_SHARE "$here/各段秒数.txt" $sections || exit 1
  sections=(${sections:*shared})
  print -r -- "第 $HIMIND_PLUGIN_SHARE 份：${(j:、:)sections}，照上回的用时合起来约 $shared_seconds 秒"
fi
# 工具/跑检查.py 给一个记账的文件（HIMIND_PLUGIN_PASSED），每过一段记一行。没过、单独再跑一回时，记着的不再跑，从没过的那一段接着跑：
# 原来一处掐时间的没过，九段从头再来，忙的时候一回要十几分钟
passed=()
[[ -s ${HIMIND_PLUGIN_PASSED-} ]] && passed=(${(f)"$(<$HIMIND_PLUGIN_PASSED)"})
sections=(${sections:|passed})
if (( $#passed )); then
  print -r -- "上一回过了的不再跑（${(j:、:)passed}），从「${sections[1]-}」接着跑"
  [[ -z ${HIMIND_RERAN-} ]] || print -r -- "从${sections[1]-}接着跑" >$HIMIND_RERAN
fi
zmodload zsh/datetime
for section in $sections; do
  section_from=$EPOCHREALTIME
  source "$here/${section}端到端.sh"
  printf '⏱ 插件·%s 用了 %.1f 秒\n' $section $(( EPOCHREALTIME - section_from ))  # takeSeconds.py 照这一行记
  [[ -z ${HIMIND_PLUGIN_PASSED-} ]] || print -r -- $section >>$HIMIND_PLUGIN_PASSED
done
if [[ -n $only ]]; then print -r -- "只跑了「$only」这一段"; fi
(( ${missed:-0} == 0 )) || { print -r -- "✗ 有 $missed 条没过（往上找 ✗）"; exit 1; }
