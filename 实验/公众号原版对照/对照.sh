#!/bin/zsh
# 公众号原版对照（公众号这条线第 03 张）：拿几篇真文章，比「himind 存下的原版」和「微信网页上的样子」是不是逐个元素一样。
# 什么时候跑：改了插件存整页（浏览器插件/平台/公众号/整页.js）、后台清原版（WechatOriginal）、框里那一段（page-frame.js）之后，
# 或者怀疑微信改了页面。不进 CI：要上网打开真文章、下真图；文章和量出来的结果都留在本机临时文件夹，不进仓库。
#
# 用法：zsh 实验/公众号原版对照/对照.sh <网址清单>
#   网址清单：一行一篇公众号文章的地址（https://mp.weixin.qq.com/s/...），# 开头的行不算；放在仓库外面（文章是私人内容）。
#
# 每篇这样比：
#   1. 在单独的后台浏览器（agent-browser 会话 himind-wx-compare，不碰你的 Chrome）里打开真文章，滚一遍让图都出来，
#      在 1200 宽量标题、作者那一行、正文里每个元素的方框（量位置.js）；
#   2. 照平时在宽窗口里存：就在 1200 宽把插件读公众号页面的四个脚本装进这一页，照插件一样读出要交给 himind 的那一包；
#      再把窗口调到 680 量一遍（微信的程序跟着重排，动图这些的宽它会重算）；
#   3. 交给一个临时后台（检查版的后台程序，临时资料库、空着的端口；不带 --offline，会上网下这篇的图），它存下原版和图；
#   4. 用一个本机小服务打开存下的原版，同样两种宽度量一遍，和第 1 步比（比位置.py）：差超过半个像素算一处不同，微信小部件里面的不比。
#      1200 宽直接打开整页；680 宽照 himind 的样子装进一个 680 宽的框（框.html），框里照外框那样在文档读完时放进
#      page-frame.js（小部件等比缩）：用另一个浏览器会话，开页前登记好这一段（--init-script），量的时候进框里量。
#      page-frame.js 只在框里干活，直接当整页打开它什么都不做。
# 结果：每篇每种宽度一行，有不同的列出前几处；全都一样时退出码是 0。
set -e -u -o pipefail

here=${0:A:h}
repo=${here:h:h}
list=${1-}
[[ -n $list && -f $list ]] || { print -u2 -- "用法：zsh 实验/公众号原版对照/对照.sh <网址清单>"; exit 2; }
urls=(${(f)"$(grep -v '^[[:space:]]*\(#\|$\)' "$list")"})
(( ${#urls} )) || { print -u2 -- "网址清单里没有地址"; exit 2; }

work=$(mktemp -d "${TMPDIR:-/tmp}/himind-原版对照.XXXXXX")
library=$work/资料库
mkdir -p $library
plugin=$repo/浏览器插件
PLUGIN_SCRIPTS=(通用/协议.js 平台/公众号/文章数据.js 平台/公众号/整页.js 平台/公众号/读文章页.js)

print -- "编后台……"
swift build --package-path $repo/app --product Agent >$work/编译后台.txt 2>&1 || { cat $work/编译后台.txt; exit 1; }
agent="$(swift build --package-path $repo/app --show-bin-path)/Agent"
print -- "打包网页（要 page-frame.js）……"
(cd $repo/web && npm run build >$work/打包网页.txt 2>&1) || { cat $work/打包网页.txt; exit 1; }
frame_script=$repo/web/dist/page-frame.js

free_port() { python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])'; }
backend_port=$(free_port)
site_port=$(free_port)
$agent --library $library --port $backend_port >$work/后台.log 2>&1 &
backend_pid=$!
cp $here/框.html $library/框.html
python3 -m http.server --bind 127.0.0.1 --directory $library $site_port >$work/小服务.log 2>&1 &
site_pid=$!
ab() { agent-browser --session himind-wx-compare "$@"; }
# 量 himind 的那个会话：每个框文档读完时跑 page-frame.js（外框 PageFrame 用的也是「文档读完时」）
{ print -r -- "addEventListener('DOMContentLoaded', () => {"; cat $frame_script; print -r -- "});"; } >$work/框里那一段.js
abh() { agent-browser --session himind-wx-compare-frame --init-script $work/框里那一段.js "$@"; }
# 收拾：停掉临时后台、小服务、两个浏览器。zsh 在 set -e 停下时不跑 EXIT 那一句，ZERR 也挂上（照 web/checks/browserCheck.sh），只收拾一次
cleaned=""
cleanup() {
  (( ZSH_SUBSHELL == 0 )) || return 0
  [[ -z $cleaned ]] || return 0
  cleaned=1
  kill $backend_pid $site_pid 2>/dev/null || true
  ab close >/dev/null 2>&1 || true
  abh close >/dev/null 2>&1 || true
}
trap cleanup EXIT
trap cleanup ZERR
for _ in {1..150}; do
  curl -s --max-time 1 -o /dev/null http://127.0.0.1:$backend_port/ && curl -s --max-time 1 -o /dev/null http://127.0.0.1:$site_port/ && break
  sleep 0.2
done
database=$library/数据库/核心库.sqlite

SHOW_ALL="(async () => { const pause = (ms) => new Promise((r) => setTimeout(r, ms));
  for (let y = 0; y < document.body.scrollHeight; y += 600) { scrollTo(0, y); await pause(150); }
  scrollTo(0, 0); await pause(1500); return true; })()"
# 量 680 时原版在框里：等图、量位置都进框里（框.html 的 himind-frame）
WAIT_IMAGES="(async () => { const doc = document.getElementById('himind-frame')?.contentDocument ?? document;
  const imgs = [...doc.querySelectorAll('#js_content img')];
  await Promise.all(imgs.map((i) => i.complete ? 0 : new Promise((r) => { i.onload = i.onerror = r; setTimeout(r, 8000); })));
  await new Promise((r) => setTimeout(r, 500)); return imgs.length; })()"
READ_PAGE="(() => { const og = document.querySelector('meta[property=\"og:url\"]')?.content || location.href;
  const read = HimindWechatArticle.prepare(HimindWechatPage.readDocument(document, og), 'save');
  return JSON.stringify(read.payload ?? { problem: read.problem ?? '插件没读出来' }); })()"
# agent-browser 把网页回的字串再包一层 JSON，拆掉
unwrap() { python3 -c 'import json, sys; v = json.load(sys.stdin); sys.stdout.write(v if isinstance(v, str) else json.dumps(v))'; }
measure() { ab eval --stdin <$here/量位置.js | unwrap >$1; }
measure_himind() { abh eval --stdin <$here/量位置.js | unwrap >$1; }
sql() { sqlite3 -readonly $database "$1"; }

different=0
n=0
for url in $urls; do
  n=$((n + 1))
  dir=$work/$n
  mkdir -p $dir
  print -r -- "== 第 $n 篇"
  ab set viewport 1200 900 >/dev/null
  # 真文章在网上：一篇打不开（网慢、微信要验证）就记下、接着比下一篇
  if ! ab open "$url" >/dev/null 2>&1 || ! ab wait --fn "document.readyState === 'complete' && !!document.getElementById('js_content')
    && getComputedStyle(document.getElementById('js_content')).visibility === 'visible'" >/dev/null 2>&1; then
    print -r -- "  打不开，或者等不到正文（网慢、微信要验证），这篇没比"; different=1; continue
  fi
  ab eval "$SHOW_ALL" >/dev/null
  ab eval "$WAIT_IMAGES" >/dev/null
  measure $dir/微信-1200.json
  # 照平时用：在宽窗口里存（微信的程序会把动图这些的宽写死成存的时候的宽），再看 himind 在 680 那一栏里排得对不对
  for script in $PLUGIN_SCRIPTS; do ab eval --stdin <$plugin/$script >/dev/null; done
  ab eval "$READ_PAGE" | unwrap >$dir/交给himind的.json
  ab set viewport 680 900 >/dev/null
  ab wait 1500 >/dev/null
  measure $dir/微信-680.json
  if python3 -c 'import json, sys; sys.exit("problem" not in json.load(open(sys.argv[1])))' $dir/交给himind的.json; then
    print -r -- "  插件没读出来：$(cat $dir/交给himind的.json)"; different=1; continue
  fi
  reply=$(curl -s --max-time 30 -H 'Content-Type: application/json' --data-binary @$dir/交给himind的.json http://127.0.0.1:$backend_port/v1/collect)
  row=$(sql "SELECT id || '|' || folder FROM items WHERE source = 'wechat' ORDER BY id DESC LIMIT 1")
  [[ -n $row ]] || { print -r -- "  后台没存下：${reply:0:200}"; different=1; continue; }
  id=${row%%|*}
  folder=${row#*|}
  for _ in {1..600}; do
    (( $(sql "SELECT count(*) FROM files WHERE item_id = $id AND state = 'pending'") == 0 )) && break
    sleep 0.2
  done
  # remote 是照下载设置只记原地址（原版里从微信现拿），不算没下下来
  failed=$(sql "SELECT count(*) FROM files WHERE item_id = $id AND state NOT IN ('done', 'remote')")
  (( failed )) && print -r -- "  有 $failed 张图该下没下下来，这几张的位置可能对不上"

  page=$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1]))' "$folder/原版.html")
  abh set viewport 1200 900 >/dev/null
  abh open "http://127.0.0.1:$site_port/$page" >/dev/null 2>&1
  abh wait --fn "document.readyState === 'complete'" >/dev/null 2>&1
  abh eval "$WAIT_IMAGES" >/dev/null
  measure_himind $dir/himind-1200.json
  abh open "http://127.0.0.1:$site_port/框.html#/$page" >/dev/null 2>&1
  abh wait --fn "document.getElementById('himind-frame').contentDocument?.readyState === 'complete'" >/dev/null 2>&1
  abh eval "$WAIT_IMAGES" >/dev/null
  abh wait 1000 >/dev/null
  measure_himind $dir/himind-680.json
  python3 $here/比位置.py $dir/微信-1200.json $dir/himind-1200.json || different=1
  python3 $here/比位置.py $dir/微信-680.json $dir/himind-680.json || different=1
done

print -r -- "量出来的方框、交给 himind 的那一包、临时资料库都在：$work（用完自己删）"
(( different == 0 )) && print -- "全都一样" || print -- "有不一样的，看上面"
exit $different
