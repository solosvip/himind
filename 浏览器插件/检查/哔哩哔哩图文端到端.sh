# 插件检查的哔哩哔哩图文那一段（哔哩哔哩这条线第 05 张；跑检查.sh source 进来，用它的浏览器、后台和 check、act、toast_has、saved_on_backend 这些小函数）。
# 仿的专栏、动态页上真点：右边那一列正下方单独一张小方卡，图标下面写「保存」，和那一列一样宽、一样的字；窗口矮放到那一列上面。
# 专栏页自带的数据直接用，动态的老地址向哔哩哔哩要一次；滚到评论区以后存的带上显示出来的评论；老地址上的视频动态存成那条视频；转发的动态连原动态一起存（第 11 张）；
# 直播的动态不放，普通网页那颗小圆钮照旧在。
# 设置里开着自动保存时打开一条就存。
node "$here/仿哔哩哔哩页面.mjs" "$bili_port" >"$work/bili-page.log" 2>&1 &
bili_pid=$!
wait_url "http://127.0.0.1:$bili_port/" 仿哔哩哔哩页面 "$work/bili-page.log"
bili_samples="$repo/app/Tests/Samples/BiliCollect.json"
opus_column=900000000000000003
opus_dynamic=900000000000000002
opus_video=900000000000000004
opus_forward=900000000000000005
opus_bvid=BV1Opus00001
opus_auto=900000000000000006
opus_live=900000000000000009
ab set viewport 1280 900 >/dev/null
opus_card='.side-toolbar > .himind-save-button[data-place=card]'
opus_open() {
  ab open "http://127.0.0.1:$bili_port$1" >/dev/null
  ab wait --fn "window.biliReady !== undefined" >/dev/null
}
opus_on() { ab wait --fn "document.querySelector('$opus_card')?.dataset.himindId === '$1'" >/dev/null; }
opus_still() { ab wait --fn "document.querySelector('$opus_card').getAnimations({ subtree: true }).length === 0" >/dev/null; }
opus_state() {
  ab wait --fn "document.querySelector('$opus_card')?.dataset.state === '$1'" >/dev/null && return
  print -r -- "✗ 等小方卡变成 $1 超时，实际：$(look "document.querySelector('$opus_card')?.dataset.state + ' / ' + document.getElementById('himind-toast')?.textContent")"
  return 1
}
# 小方卡和那一列一样：58 见方、离那一列 12（$1 是 below 在下面、above 在上面）、白底圆角 6；图标 24、和那几格的图标左右对齐，
# 字是「保存」、字体和离图标多远同那几格；颜色是 $2（图标）、$3（字）
opus_aligned() {
  print -r -- "(() => { const card = document.querySelector('$opus_card'), box = card.parentElement.querySelector('.side-toolbar__box');
  const cell = box.querySelector('.side-toolbar__action'), theirs = cell.querySelector('.side-toolbar__action__text');
  const words = card.querySelector('.himind-save-caption');
  const at = (one) => one.getBoundingClientRect(), look = getComputedStyle(card);
  const a = at(box), b = at(card), icon = at(card.querySelector('svg')), their = at(cell.querySelector('svg')), w = at(words), t = at(theirs);
  const got = { size: [b.width, b.height], left: b.left - a.left, gap: '$1' === 'above' ? a.top - b.bottom : b.top - a.bottom,
    fill: look.backgroundColor, radius: look.borderRadius, icon: [icon.width, icon.height, icon.left - their.left, icon.top - b.top],
    words: words.textContent, text: [w.top - icon.bottom - (t.top - their.bottom), w.height - t.height],
    font: getComputedStyle(words).font === getComputedStyle(theirs).font,
    colors: [look.color, getComputedStyle(words).color] };
  const same = (list, want) => list.every((one, index) => Math.abs(one - want[index]) < 0.1);
  return (same(got.size, [58, 58]) && same([got.left, got.gap], [0, 12]) && got.fill === 'rgb(255, 255, 255)' && got.radius === '6px'
    && same(got.icon, [24, 24, 0, 8]) && got.words === '保存' && same(got.text, [0, 0]) && got.font
    && got.colors[0] === '$2' && got.colors[1] === '$3') || JSON.stringify(got); })()"
}
opus_asked="fetch('/asked').then((reply) => reply.json())"
opus_gray="rgb(97, 102, 109)"
opus_pale="rgb(148, 153, 160)"
opus_blue="rgb(0, 174, 236)"
# 滚到评论区、点开一条的回复，再存一次：$1 这一条（样例里叫 $2，提示条里叫 $3）带上显示出来的评论（第 09 张）
opus_talk() {
  ab eval "window.biliScroll().then(() => window.biliUnfold('7002'))" >/dev/null
  act click "$opus_card"
  toast_has "已重新抓取这条$3"
  saved_on_backend "$1" "$bili_samples" "$2" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))[sys.argv[2]]
samples = json.load(open(sys.argv[3]))
want = {**samples[sys.argv[4]]["raw"], "comments": samples["comments"]}
assert saved["raw"] == want, ("防：显示出来的评论没带上、回复没挂在那一条下面，或者多带了看的人点没点过赞", saved["raw"].get("comments"))
PY
  print -r -- "✓ 哔哩哔哩图文：$3滚到评论区以后再存，带上显示出来的评论"
}

# 一、专栏：网页接管以前不放；接管了在那一列正下方
opus_open "/opus/$opus_column?mounted=0"
sleep 1
check "哔哩哔哩图文：网页还没接管那一列时不放（防：抢在前面插东西，整页错乱）" "!document.querySelector('.himind-save-button')"
ab eval "window.biliMount()" >/dev/null
opus_on $opus_column
check "哔哩哔哩图文：接管时那一列还是原样，接管以后只放一个" "window.__torn === 0 && document.querySelectorAll('.himind-save-button').length === 1"
check "哔哩哔哩图文：那一列正下方单独一张小方卡：一样宽、隔 12、白底圆角，图标和字同那几格一样大、一样的灰" "$(opus_aligned below "$opus_gray" "$opus_pale")"
act hover "$opus_card"
ab wait --fn "document.getElementById('himind-tooltip')?.style.visibility === 'visible'" >/dev/null
opus_still
check "哔哩哔哩图文：指上去图标和字都变哔哩哔哩的蓝，底还是白的，悬停说明「保存到 himind」" \
  "$(opus_aligned below "$opus_blue" "$opus_blue") === true && document.getElementById('himind-tooltip').textContent === '保存到 himind'"

# 二、点了就存：页面上自带的直接用，不问哔哩哔哩；用不上的、看的人自己点没点过赞都不带
act click "$opus_card"
opus_state saved
toast_has "已保存「虚构的观星人」的专栏"
saved_on_backend "$opus_column" "$bili_samples" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))[sys.argv[2]]
sample = json.load(open(sys.argv[3]))["column"]
assert saved["source"] == "bili" and saved["action"] == "save" and saved["root"]["id"] == sys.argv[2], ("防：编号对不上", saved["root"])
assert saved["raw"] == sample["raw"], ("防：列表、引用、代码、头图、文集少带了，或者多带了看的人点没点过赞", saved["raw"])
PY
print -r -- "✓ 哔哩哔哩图文：点保存变蓝勾；${backend_name}收到的专栏和样例一样"
check "哔哩哔哩图文：专栏页自带的够用，没向外面要任何东西" \
  "$opus_asked.then((asked) => (asked.length === 0 && window.__blocked.length === 0) || JSON.stringify([asked, window.__blocked]))"
ab eval "document.activeElement?.blur(); true" >/dev/null
ab mouse move 1 1 >/dev/null
opus_still
check "哔哩哔哩图文：存好了，鼠标移开整张还是蓝的，圆里是勾" \
  "$(opus_aligned below "$opus_blue" "$opus_blue") === true && getComputedStyle(document.querySelector('$opus_card circle')).fill === '$opus_blue'"
opus_talk "$opus_column" column 专栏
ab mouse move 1 1 >/dev/null
ab eval "document.activeElement?.blur(); true" >/dev/null
opus_state saved
opus_still

# 三、窗口矮，下面会碰到「目录」「回顶部」：放到那一列上面；高回来又在下面。网页把那一列重画了，跟着放回去、还是蓝勾
ab set viewport 1280 690 >/dev/null
expect "哔哩哔哩图文：窗口矮，小方卡放到那一列上面，不压「目录」「回顶部」" "$(opus_aligned above "$opus_blue" "$opus_blue")"
ab set viewport 1280 900 >/dev/null
expect "哔哩哔哩图文：窗口高回来，又在下面，离底下那两颗至少 12" \
  "$(opus_aligned below "$opus_blue" "$opus_blue") === true && document.querySelector('.side-toolbar__bottom').getBoundingClientRect().top
    - document.querySelector('$opus_card').getBoundingClientRect().bottom >= 12"
ab eval "window.biliRedraw()" >/dev/null
opus_state saved
check "哔哩哔哩图文：网页重画了那一列，小方卡放回去，还是蓝勾、只有一个" "document.querySelectorAll('.himind-save-button').length === 1"

# 四、动态的老地址：动态画得晚，等它出来再放；数据点了才要、只要一次；普通网页那颗小圆钮让开
opus_open "/$opus_dynamic"
opus_on $opus_dynamic
check "哔哩哔哩图文：动态的老地址上也放在那一列下面，没点以前没问过哔哩哔哩" "$opus_asked.then((asked) => asked.length === 0 || JSON.stringify(asked))"
dot_shown="(() => { const dot = document.querySelector('himind-dot')?.shadowRoot?.querySelector('.spot');
  return Boolean(dot) && getComputedStyle(dot).display !== 'none'; })()"
expect "哔哩哔哩图文：有了小方卡，右下角那颗小圆钮让开（防：一页两颗保存，点哪颗存的不是一回事）" "Boolean(document.querySelector('himind-dot')) && !$dot_shown"
act click "$opus_card"
opus_state saved
# 记提示.js 只看得见网页自己那一层：提示条跑进小圆钮那一层就等不到
toast_has "已保存「虚构的观星人」的动态"
print -r -- "✓ 哔哩哔哩图文：两组脚本都在的页，提示条还在网页上（防：放进小圆钮那一层，在 himind 里关掉小圆钮的人点了没有任何提示）"
saved_on_backend "$opus_dynamic" "$bili_samples" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))[sys.argv[2]]
sample = json.load(open(sys.argv[3]))["dynamic"]
assert saved["root"].get("kind", "note") == "note" and saved["raw"] == sample["raw"], ("防：动态的图、话题没带全", saved)
PY
check "哔哩哔哩图文：老地址上只为点的这一条问了一次" \
  "$opus_asked.then((asked) => (asked.length === 1 && asked[0].startsWith('/x/polymer/web-dynamic/v1/opus/detail?id=$opus_dynamic&')) || JSON.stringify(asked))"
print -r -- "✓ 哔哩哔哩图文：动态的老地址存下的和样例一样，两张图都在"
opus_open "/opus/$opus_dynamic"
opus_state saved
print -r -- "✓ 哔哩哔哩图文：同一条动态换成 /opus/ 的地址打开，认成同一条，直接是蓝勾"
opus_talk "$opus_dynamic" dynamic 动态

# 五、老地址上的视频动态：存成那条视频；转发的动态连原动态的全文一起存；直播的动态不放，小圆钮照旧在
opus_open "/$opus_video"
opus_on $opus_bvid
act click "$opus_card"
opus_state saved
toast_has "已保存「虚构的观星人」的视频"
saved_on_backend "$opus_bvid" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))[sys.argv[2]]
raw = saved["raw"]
assert saved["root"].get("kind", "video") == "video" and raw["videoData"]["bvid"] == sys.argv[2] and "page" not in raw, ("防：视频动态没存成那条视频", saved)
if "page_url" in saved:
    assert saved["page_url"].startswith("https://t.bilibili.com/"), ("防：手机发来的那条动态存好了，收件箱里还留着", saved["page_url"])
PY
print -r -- "✓ 哔哩哔哩图文：视频动态存下的是那条视频，和视频页存的是同一条"
opus_open "/$opus_forward"
ab eval "$opus_asked.then((asked) => { window.__askedBefore = asked.length; return true; })" >/dev/null
opus_on $opus_forward
act click "$opus_card"
opus_state saved
toast_has "已保存「虚构的望远镜店」的动态"
saved_on_backend "$opus_forward" "$bili_samples" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))[sys.argv[2]]
sample = json.load(open(sys.argv[3]))["forward"]
assert saved["root"]["id"] == sys.argv[2] and saved["raw"] == sample["raw"], ("防：转发的话、原动态少带了一样，或者原动态只有开头一截", saved)
PY
check "哔哩哔哩图文：转发的动态存好了，只为原动态的全文问了一次" "$opus_asked.then((asked) => { const now = asked.slice(window.__askedBefore);
  return (now.length === 1 && now[0].includes('/opus/detail?id=$opus_dynamic&')) || JSON.stringify(now); })"
opus_open "/$opus_live"
ab wait --fn "Boolean(document.querySelector('.bili-dyn-item'))" >/dev/null
sleep 1
check "哔哩哔哩图文：直播的动态不放小方卡，小圆钮照旧在（防：两样都没有，这一页存不了）" "!document.querySelector('$opus_card') && $dot_shown"

# 六、自动保存（第 10 张）：开着时打开一条就存；网页重画了那一列不再存一回
auto_save_switch bili true
opus_open "/opus/$opus_auto"
opus_on $opus_auto
opus_state saved
toast_has "已保存「虚构的观星人」的动态"
saved_on_backend "$opus_auto" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1])).get(sys.argv[2])
assert saved and saved["action"] == "save" and saved["raw"]["opus"]["id_str"] == sys.argv[2], ("防：自动存的没到后台、或当成重新抓取", saved and saved["action"])
PY
ab eval "window.__before = globalThis.himindSeen.said.length; window.biliRedraw()" >/dev/null
opus_state saved
sleep 1
check "哔哩哔哩图文自动保存：打开动态不用点就存；网页重画那一列以后不再存、不再出提示" "!globalThis.himindSeen.said.slice(window.__before).some((one) => one.includes('保存'))"
auto_save_switch bili false
ab set viewport 1280 720 >/dev/null
kill "$bili_pid" 2>/dev/null || true
wait "$bili_pid" 2>/dev/null || true
bili_pid=""
