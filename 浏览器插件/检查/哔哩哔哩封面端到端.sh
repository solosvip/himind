# 插件检查的哔哩哔哩封面那一段（哔哩哔哩这条线第 04 张；跑检查.sh source 进来，用它的浏览器、后台和 check、act、toast_has、saved_on_backend 这些小函数）。
# 仿的首页、搜索结果上真点：视频封面左上角一颗白圆，鼠标停在封面上才出现；点了就存、不打开视频；存过的不用停上去就是蓝勾。
# 广告、直播、番剧、课程的封面不放；往下翻、「换一换」、同一张卡片换了视频的都跟上；网页接管封面以前不往里插。
node "$here/仿哔哩哔哩页面.mjs" "$bili_port" >"$work/bili-page.log" 2>&1 &
bili_pid=$!
wait_url "http://127.0.0.1:$bili_port/" 仿哔哩哔哩页面 "$work/bili-page.log"
bili_samples="$repo/app/Tests/Samples/BiliCollect.json"
# 三条各是样例里的一条，编号另起：视频页那一段先存过的不算在这里
bili_one=BV1Cover0001
bili_parts=BV1Cover0002
bili_season=BV1Cover0003
cover_open() {
  ab open "http://127.0.0.1:$bili_port$1" >/dev/null
  ab wait --fn "window.biliReady !== undefined" >/dev/null
}
# 哪条视频封面上的按钮：选择器；没有动画在走时的不透明度、状态
cover_button() { print -r -- ".himind-save-button[data-place=cover][data-himind-id=$1]"; }
cover_there() { ab wait --fn "!!document.querySelector('$(cover_button $1)')" >/dev/null; }
cover_still() { ab wait --fn "document.querySelector('$(cover_button $1)').getAnimations({ subtree: true }).length === 0" >/dev/null; }
cover_seen() { print -r -- "getComputedStyle(document.querySelector('$(cover_button $1)')).opacity === '1'"; }
cover_state() {
  ab wait --fn "document.querySelector('$(cover_button $1)')?.dataset.state === '$2'" >/dev/null && return
  local now="document.querySelector('$(cover_button $1)')?.dataset.state"
  print -r -- "✗ 等封面上的按钮（$1）变成 $2 超时，实际：$(look "$now + ' / ' + document.getElementById('himind-toast')?.textContent")"
  return 1
}
# 一张封面一颗、编号对得上链接；不是视频的一颗都没有
covers_right="(() => { const got = [...document.querySelectorAll('.bili-video-card')].map((card) => {
    const id = card.querySelector('a')?.href.match(/\\/video\\/(BV\\w{10})/)?.[1] || '';
    const mine = [...card.querySelectorAll('.himind-save-button')].map((one) => one.dataset.himindId).join();
    return id === mine; });
  return (got.length >= 1 && got.every(Boolean)) || JSON.stringify([got, document.querySelector('.cards').innerHTML.length]); })()"
cover_link() { print -r -- ".bili-video-card__image--wrap:has($(cover_button $1))"; }

# 一、网页还没接管封面：不往里插；接管了才放
cover_open "/?mounted=0"
sleep 1
check "哔哩哔哩封面：网页还没接管时不放（防：抢在前面插东西，网页对不上、整页重画）" "!document.querySelector('.himind-save-button')"
ab eval "window.biliMount()" >/dev/null
cover_there $bili_one
check "哔哩哔哩封面：接管时封面还是原样" "window.__torn === 0 || window.__torn"
check "哔哩哔哩封面：两条视频各一颗，广告、直播、番剧、课程的封面不放" \
  "document.querySelectorAll('.bili-video-card').length === 6 && document.querySelectorAll('.himind-save-button').length === 2 && $covers_right"
check "哔哩哔哩封面：没存过的平时看不见" "!($(cover_seen $bili_one)) && !($(cover_seen $bili_parts))"

# 二、鼠标停在封面上：只有这一张的出来；位置、大小、层级
act hover "$(cover_link $bili_one)"
cover_still $bili_one
check "哔哩哔哩封面：停在封面上，这一张的按钮出来，别的不出来" "$(cover_seen $bili_one) && !($(cover_seen $bili_parts))"
check "哔哩哔哩封面：左上角，离边 8、28 大，和右上角的「稍后再看」离边一样远、圆心一样高；白底深箭头；盖在预览上面" \
  "(() => { const b = document.querySelector('$(cover_button $bili_one)'), image = b.closest('.bili-video-card__image').getBoundingClientRect();
    const mine = b.getBoundingClientRect(), icon = b.querySelector('svg').getBoundingClientRect();
    const later = b.parentElement.querySelector('.bili-watch-later').getBoundingClientRect();
    const got = { left: mine.left - image.left, top: mine.top - image.top, right: image.right - later.right,
      size: [mine.width, mine.height, icon.width, icon.height],
      middle: mine.top + mine.height / 2 - later.top - later.height / 2, fill: getComputedStyle(b.querySelector('.himind-save-base')).fill,
      arrow: getComputedStyle(b.querySelector('path')).stroke, preview: getComputedStyle(b.parentElement.querySelector('.v-inline-player')).display,
      hit: b.contains(document.elementFromPoint(mine.left + 14, mine.top + 14)) };
    return (got.left === 8 && got.top === 8 && got.right === 8 && got.size.every((one) => one === 28) && got.middle === 0 && got.fill === 'rgb(255, 255, 255)'
      && got.arrow === 'rgb(22, 24, 35)' && got.preview === 'block' && got.hit) || JSON.stringify(got); })()"
act hover "$(cover_button $bili_one)"
ab wait --fn "document.getElementById('himind-tooltip')?.style.visibility === 'visible'" >/dev/null
cover_still $bili_one
check "哔哩哔哩封面：停在按钮上，悬停说明「保存到 himind」、白底深一点；预览和「稍后再看」还在（防：一碰按钮预览就没了）" \
  "document.getElementById('himind-tooltip').textContent === '保存到 himind'
    && getComputedStyle(document.querySelector('$(cover_button $bili_one) .himind-save-base')).fill === 'rgb(236, 238, 240)'
    && getComputedStyle(document.querySelector('$(cover_link $bili_one) .v-inline-player')).display === 'block'
    && getComputedStyle(document.querySelector('$(cover_link $bili_one) .bili-watch-later')).display === 'block'"

# 三、点了就存：不打开视频；这一条的数据点了才要、只要一次；后台收到的和视频页存的一样，只是没有「在看第几集」
asked="fetch('/asked').then((reply) => reply.json())"
check "哔哩哔哩封面：没点以前一条都没问过哔哩哔哩（防：封面一露出来就挨个去要）" "$asked.then((asked) => asked.length === 0 || JSON.stringify(asked))"
act click "$(cover_button $bili_one)"
cover_state $bili_one saved
toast_has "已保存「虚构的观星人」的视频"
check "哔哩哔哩封面：点按钮没打开视频" "window.__opened.length === 0 || JSON.stringify(window.__opened)"
check "哔哩哔哩封面：只为点的这一条问了一次（视频一句、标签一句）" \
  "$asked.then((asked) => asked.join() === '/x/web-interface/view?bvid=$bili_one,/x/tag/archive/tags?bvid=$bili_one' || JSON.stringify(asked))"
saved_on_backend "$bili_one" "$bili_samples" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))[sys.argv[2]]
want = dict(json.load(open(sys.argv[3]))["single"]["raw"])
want.pop("page")
want.pop("captions")
want["videoData"] = {**want["videoData"], "bvid": sys.argv[2]}
assert saved["source"] == "bili" and saved["action"] == "save" and saved["root"]["id"] == sys.argv[2], ("防：编号对不上", saved["root"])
assert saved["raw"] == want, ("防：封面上存的缺简介、集数，或者编了一个「在看第几集」、带上别的视频的字幕", saved["raw"])
PY
print -r -- "✓ 哔哩哔哩封面：${backend_name}收到的简介、集数、标签都全，没写在看第几集"
ab eval "document.activeElement?.blur(); true" >/dev/null
ab mouse move 1 1 >/dev/null
cover_still $bili_one
check "哔哩哔哩封面：存好了，鼠标移开还看得见，哔哩哔哩的蓝底白勾；没存的那张又藏起来" \
  "$(cover_seen $bili_one) && !($(cover_seen $bili_parts))
    && getComputedStyle(document.querySelector('$(cover_button $bili_one) circle')).fill === 'rgb(0, 174, 236)'"
check "哔哩哔哩封面：中键点按钮也不打开视频；点封面别的地方照样打开" \
  "!document.querySelector('$(cover_button $bili_one)').dispatchEvent(new MouseEvent('auxclick', { button: 1, bubbles: true, cancelable: true }))
    && (document.querySelector('$(cover_link $bili_parts) picture').dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true })),
      window.__opened.length === 1 && window.__opened[0].endsWith('/video/$bili_parts')) || JSON.stringify(window.__opened)"

# 四、没存上：红的、不用停上去也看得见；连上以后再点存好，多集的也全
stop_backend
act click "$(cover_button $bili_parts)"
cover_state $bili_parts failed
ab eval "document.activeElement?.blur(); true" >/dev/null
ab mouse move 1 1 >/dev/null
cover_still $bili_parts
check "哔哩哔哩封面：没存上是红的，鼠标移开也看得见" \
  "$(cover_seen $bili_parts) && getComputedStyle(document.querySelector('$(cover_button $bili_parts) circle')).fill === 'rgb(255, 45, 85)'"
start_backend
act click "$(cover_button $bili_parts)"
cover_state $bili_parts saved
saved_on_backend "$bili_parts" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))[sys.argv[2]]["raw"]
assert len(saved["videoData"]["pages"]) == 3 and "page" not in saved, ("防：多集的没带全、编了一个在看第几集", saved)
PY
print -r -- "✓ 哔哩哔哩封面：再点存好了，多集的三集都带着"

# 五、翻出来的、「换一换」换来的、同一张卡片换了视频的
ab eval "window.biliMore('$bili_season') && window.biliMore('$bili_one')" >/dev/null
cover_there $bili_season
expect "哔哩哔哩封面：往下翻出来的也放上，存过的那条直接是蓝勾" \
  "$covers_right && [...document.querySelectorAll('$(cover_button $bili_one)')].map((one) => one.dataset.state).join() === 'saved,saved'"
act hover "$(cover_link $bili_season)"
act click "$(cover_button $bili_season)"
cover_state $bili_season saved
ab eval "window.biliReuse(0, '$bili_season')" >/dev/null
expect "哔哩哔哩封面：同一张卡片换成别的视频，按钮跟着换、还是一颗（防：存成上一条视频）" \
  "$covers_right && document.querySelector('.bili-video-card .himind-save-button').dataset.himindId === '$bili_season'"
ab eval "window.biliSwap('$bili_parts')" >/dev/null
expect "哔哩哔哩封面：「换一换」以后新的卡片也有" "document.querySelectorAll('.himind-save-button').length === 1 && $covers_right"

# 六、搜索结果（链接是 // 开头的，混着没填好的空卡）：打开就是蓝勾；后来翻出来的也问过 himind
cover_open "/all"
cover_state $bili_one saved
cover_state $bili_parts saved
cover_still $bili_one
cover_still $bili_parts
check "哔哩哔哩封面：搜索结果里也一张一颗，存过的一打开就是蓝勾，空卡、广告、直播不放" \
  "document.querySelectorAll('.bili-video-card').length === 7 && document.querySelectorAll('.himind-save-button').length === 2 && $covers_right
    && $(cover_seen $bili_one) && $(cover_seen $bili_parts)"
ab eval "window.biliMore('$bili_season')" >/dev/null
cover_state $bili_season saved
print -r -- "✓ 哔哩哔哩封面：翻出来的新封面也问过 himind，存过的变蓝勾"

kill "$bili_pid" 2>/dev/null || true
wait "$bili_pid" 2>/dev/null || true
bili_pid=""
