# 插件检查的 YouTube 那一段（YouTube这条线第 04 张；跑检查.sh 在抖音那一段后面 source 进来，用它的浏览器、后台和 check、act、toast_has、saved_on_backend 这些小函数）。
# 仿 YouTube 页面上真点：视频页「分享」后面一颗和 YouTube 那几颗一样的灰圆钮、不写字；Shorts 右边那一列「分享」下面一样的灰圆钮、下面写「himind」
# （第 02 张用户在小样里定的，两处都选 A）。圆多大、底色、字的样子照旁边分享那一项现量，换深色跟着换；首页卡片上不放。
# 点了交给后台的是页面那一层要来的这一条 { video, captions }：字幕是让假播放器去要的那一份，要完关回原来那条、字幕偏好还原；不交评论（用户定的不存）。
# 换视频（视频页不重新载入、Shorts 往下刷）按钮跟着换到新的那一条。
node "$here/仿YouTube页面.mjs" "$youtube_port" >"$work/youtube-page.log" 2>&1 &
youtube_pid=$!
wait_url "http://127.0.0.1:$youtube_port/" 仿YouTube页面 "$work/youtube-page.log"
yt_video=fakeVid0001
yt_other=fakeVid0002
yt_row='#top-level-buttons-computed > .himind-save-button'
yt_column='reel-action-bar-view-model > .himind-save-button'
yt_open() {
  ab open "http://127.0.0.1:$youtube_port$1" >/dev/null
  ab wait --fn "window.ytReady === true" >/dev/null
}
yt_state() {
  ab wait --fn "document.querySelector('$1')?.dataset.state === '$2'" >/dev/null || {
    local got
    got=$(ab eval "document.querySelector('$1')?.dataset.state + ' / ' + document.getElementById('himind-toast')?.textContent")
    print -r -- "✗ 等 YouTube 的按钮变成 $2 超时，实际：$got"
    return 1
  }
}
# 视频页那一排：按钮紧跟在分享后面，圆和分享一样大（40）、竖直居中，离分享 8px（和那一排每颗之间一样），底色和分享一样；
# 图标 24px；不写字；深色时箭头圆是白的（$1 是要的那个白圆、黑圆的颜色）
yt_row_aligned() {
  print -r -- "(() => { const share = document.querySelector('#top-level-buttons-computed > yt-button-view-model'); const mine = share.nextElementSibling;
  if (!mine?.classList.contains('himind-save-button')) return 'not-after-share';
  const theirs = share.querySelector('button'), disc = mine.querySelector('.himind-save-disc');
  const a = theirs.getBoundingClientRect(), b = disc.getBoundingClientRect();
  const got = { gap: b.left - a.right, size: [b.width, b.height], middle: (b.top + b.bottom - a.top - a.bottom) / 2,
    icon: mine.querySelector('svg').getBoundingClientRect().width,
    fill: getComputedStyle(disc).backgroundColor === getComputedStyle(theirs).backgroundColor, words: mine.textContent,
    badge: mine.querySelector('circle').getAttribute('fill') };
  const near = (x, y) => Math.abs(x - y) < 0.5;
  return (near(got.gap, 8) && got.size.every((one) => one === a.height) && a.height === 40 && near(got.middle, 0) && got.icon === 24 && got.fill
    && got.words === '' && got.badge === '$1') || JSON.stringify(got); })()"
}
# Shorts 那一列：按钮紧跟在分享那一项后面，和它一样高（78）；圆和分享一样大（48）、左右居中、底色一样；「himind」和「分享」两个字一样的字体颜色、
# 离圆一样远（4px），左右居中
yt_column_aligned="(() => { const said = (one) => one.querySelector('button')?.getAttribute('aria-label');
  const share = [...document.querySelectorAll('reel-action-bar-view-model > *')].find((one) => said(one) === '分享');
  const mine = share.nextElementSibling;
  if (!mine?.classList.contains('himind-save-button')) return 'not-under-share';
  const theirs = share.querySelector('button'), words = share.querySelector('label > span'), disc = mine.querySelector('.himind-save-disc');
  const caption = mine.querySelector('.himind-save-caption'), a = theirs.getBoundingClientRect(), b = disc.getBoundingClientRect();
  const w = words.getBoundingClientRect();
  const c = caption.getBoundingClientRect();
  const got = { height: [mine.getBoundingClientRect().height, share.getBoundingClientRect().height], size: [b.width, b.height, a.width],
    center: (b.left + b.right - a.left - a.right) / 2, words: caption.textContent, gap: [c.top - b.bottom, w.top - a.bottom],
    textCenter: (c.left + c.right - b.left - b.right) / 2, font: getComputedStyle(caption).font === getComputedStyle(words).font,
    color: getComputedStyle(caption).color === getComputedStyle(words).color,
    fill: getComputedStyle(disc).backgroundColor === getComputedStyle(theirs).backgroundColor };
  const near = (x, y) => Math.abs(x - y) < 0.5;
  return (near(got.height[0], got.height[1]) && got.height[1] === 78 && got.size.every((one) => one === 48) && near(got.center, 0) && got.words === 'himind'
    && near(got.gap[0], got.gap[1]) && near(got.gap[1], 4) && near(got.textCenter, 0) && got.font && got.color && got.fill) || JSON.stringify(got); })()"

# 一、首页：卡片上不放
yt_open "/"
check "YouTube：首页的卡片上没有按钮（防：列表里也放，存下来是半截）" "!document.querySelector('.himind-save-button')"

# 二、视频页
yt_open "/watch?v=$yt_video"
ab wait --fn "document.querySelector('$yt_row')?.dataset.himindId === '$yt_video'" >/dev/null
check "YouTube：视频页按钮在标题下面那一排的「分享」后面，是这一条的，只放一个" "document.querySelectorAll('.himind-save-button').length === 1"
check "YouTube：视频页的按钮和分享一样的灰圆钮（一样大、竖直居中、隔 8、底色一样），图标 24、不写字，浅色是黑圆" "$(yt_row_aligned '#0F1419')"
act hover "$yt_row"
ab wait --fn "document.getElementById('himind-tooltip')?.style.visibility === 'visible'" >/dev/null
check "YouTube：指上去底色深一点（和 YouTube 那几颗一样是 10% 的黑），悬停说明「保存到 himind」" \
  "getComputedStyle(document.querySelector('$yt_row .himind-save-disc')).backgroundColor === 'rgba(0, 0, 0, 0.1)'
    && document.getElementById('himind-tooltip').textContent === '保存到 himind'"
yt_track="document.querySelector('#movie_player').getOption('captions', 'track').languageCode + '/' + localStorage.getItem('yt-player-caption-sticky-language')"
check "YouTube：存之前播放器开的是中文字幕（检查自己的准备）" "$yt_track === 'zh-CN/zh-CN'"
act click "$yt_row"
yt_state "$yt_row" saved
toast_has "已保存「Made Up Channel」的视频"
saved_on_backend "$yt_video" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))[sys.argv[2]]
assert saved["source"] == "youtube" and saved["action"] == "save" and saved["root"]["id"] == sys.argv[2], ("防：按钮问存没存和存的时候编号对不上", saved["root"])
raw = saved["raw"]
assert raw["video"]["id"] == sys.argv[2] and raw["video"]["title"] == "Small models for notes", ("防：交上去的是别的", raw["video"].get("title"))
assert raw["video"]["shorts"] is False and raw["video"]["chapters"][0] == {"start": 0, "title": "Intro"}, "防：视频页记成 Shorts、章节没交"
assert raw["captions"]["language"] == "en" and raw["captions"]["kind"] == "manual", ("防：字幕没挑原声语言的人工字幕", raw.get("captions", {}).get("language"))
assert raw["captions"]["events"][0]["segs"][0]["utf8"] == "Small models are fine.", "防：播放器要回来的那份字幕没交"
assert not raw.get("comments"), "防：评论交进 himind（用户定了不存）"
PY
print -r -- "✓ YouTube：视频页点保存，转圈变蓝勾，提示带频道名；${backend_name}收到这一条（编号、标题、章节、播放器要来的人工英语字幕都对，没有评论）"
check "YouTube：要完字幕关回原来那条中文、字幕偏好照原样（防：用户的字幕被换掉）" "$yt_track === 'zh-CN/zh-CN'"
check "YouTube：存的时候没向 YouTube 要任何东西（防：插件替用户去取封面、别的页面）" "window.__blocked.length === 0 || JSON.stringify(window.__blocked)"
act click ".next"
ab wait --fn "document.querySelector('$yt_row')?.dataset.himindId === '$yt_other'" >/dev/null
check "YouTube：视频页换了视频（不重新载入），按钮跟着换到新的那一条、还没存，只放一个" \
  "document.querySelectorAll('.himind-save-button').length === 1 && document.querySelector('$yt_row').dataset.state === 'default'"
# 深浅色在没存过的这一条上看（存过的是蓝勾）；鼠标停在「下一个视频」上，不在按钮上（在按钮上底色是指上去的那个）
ab eval "window.ytTheme(true)" >/dev/null
ab wait --fn "document.querySelector('$yt_row')?.dataset.tone === 'dark'" >/dev/null
expect "YouTube：换成深色，按钮跟着换：箭头圆变白，底色还和分享一样（白的 10%），别的照旧" "$(yt_row_aligned '#FFFFFF')"
ab eval "window.ytTheme(false)" >/dev/null
expect "YouTube：换回浅色，箭头圆变回黑的、底色跟着变回来" "$(yt_row_aligned '#0F1419')"

# 三、Shorts
yt_open "/shorts/$yt_video"
ab wait --fn "document.querySelector('$yt_column')?.dataset.himindId === '$yt_video'" >/dev/null
yt_state "$yt_column" saved
check "YouTube：Shorts 按钮在右边那一列「分享」下面，是这一条的、存过的直接是蓝勾（问过 himind），只放一个" \
  "document.querySelectorAll('.himind-save-button').length === 1"
check "YouTube：Shorts 的按钮和分享那一项一样（一样高、圆一样大、居中、底色一样），下面写「himind」，字和「分享」一样、离圆一样远" "$yt_column_aligned"
act click "$yt_column"
toast_has "已重新抓取这个视频"
saved_on_backend "$yt_video" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))[sys.argv[2]]
assert saved["action"] == "refresh", "防：存过的再点没走重新抓取"
PY
print -r -- "✓ YouTube：存过的在 Shorts 上再点是重新抓取，提示「已重新抓取这个视频」"
ab eval "document.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowDown' })); true" >/dev/null
ab wait --fn "document.querySelector('$yt_column')?.dataset.himindId === '$yt_other'" >/dev/null
check "YouTube：Shorts 往下刷一条，按钮跟着换到新的那一条、还没存，只放一个" \
  "document.querySelectorAll('.himind-save-button').length === 1 && document.querySelector('$yt_column').dataset.state === 'default'"
act click "$yt_column"
yt_state "$yt_column" saved
saved_on_backend "$yt_other" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1])).get(sys.argv[2])
assert saved and saved["raw"]["video"]["shorts"] is True, "防：Shorts 刷到的那一条没存上、没记成 Shorts"
PY
print -r -- "✓ YouTube：Shorts 刷到的那一条点保存，存进${backend_name}、记成 Shorts"

# 四、自动保存（第 06 张）：himind 设置里「YouTube」开着，打开一个视频就存，Shorts 往下刷到的每一条都存；关着只有按钮；
# 同一个标签页里同一条只自动存一回
yt_quiet="!document.getElementById('himind-toast')"  # 这一页一条提示都没出过
yt_auto=fakeVid0003
yt_auto_next=fakeVid0004
yt_open "/watch?v=$yt_auto"
ab wait --fn "document.querySelector('$yt_row')?.dataset.himindId === '$yt_auto'" >/dev/null
sleep 1  # 给插件问开关的时间：这里要的是不存
check "YouTube 自动保存：关着（默认），打开视频不存、不出提示，只有按钮（防：一装上插件，看过的视频全存进来）" \
  "document.querySelector('$yt_row')?.dataset.state === 'default' && $yt_quiet"
auto_save_switch youtube true
yt_open "/watch?v=$yt_auto"
yt_state "$yt_row" saved
toast_has "已保存「Made Up Channel」的视频"
saved_on_backend "$yt_auto" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1])).get(sys.argv[2])
assert saved and saved["action"] == "save" and saved["raw"]["video"]["id"] == sys.argv[2], ("防：自动存的没到后台、或当成重新抓取", saved and saved["action"])
PY
print -r -- "✓ YouTube 自动保存：开着，打开视频页不用点就存进${backend_name}，按钮变勾，提示「已保存「Made Up Channel」的视频」"
yt_open "/shorts/$yt_auto"
ab wait --fn "document.querySelector('$yt_column')?.dataset.himindId === '$yt_auto'" >/dev/null
sleep 1
check "YouTube 自动保存：同一个标签页里在 Shorts 上又打开这一条，不再存、不出提示（防：每打开一次存一遍）" "$yt_quiet"
ab eval "document.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowDown' })); true" >/dev/null
ab wait --fn "document.querySelector('$yt_column')?.dataset.himindId === '$yt_auto_next'" >/dev/null
yt_state "$yt_column" saved
saved_on_backend "$yt_auto_next" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1])).get(sys.argv[2])
assert saved and saved["action"] == "save" and saved["raw"]["video"]["shorts"] is True, "防：Shorts 往下刷到的那一条没自动存、没记成 Shorts"
PY
print -r -- "✓ YouTube 自动保存：Shorts 往下刷一条，刷到的那一条不用点也存进${backend_name}"
auto_save_switch youtube false

kill "$youtube_pid" 2>/dev/null || true
wait "$youtube_pid" 2>/dev/null || true
youtube_pid=""
