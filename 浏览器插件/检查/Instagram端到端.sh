# 插件检查的 Instagram 那一段（Instagram这条线第 05 张；跑检查.sh source 进来，用它的浏览器、后台和 check、act、toast_has、saved_on_backend 这些小函数）。
# 仿 Instagram 页面上真点（页面自己用 fetch、XMLHttpRequest 去要数据，和真的一样）：首页每一条、点开的那一层、单独的帖子页，按钮在那一排里挨着书签；
# 整屏短视频在右边那一列、书签上面，往下刷一条跟着换；作者主页的格子停上去左上角出白圆（用户 2026-12-24 在小样里定的）。
# 广告、没有编号的不放；深色时颜色跟着换；网页手里不全的说清怎么办、不存；和看的人有关的不带走；不向 Instagram 多要东西。
node "$here/仿Instagram页面.mjs" "$instagram_port" >"$work/instagram-page.log" 2>&1 &
instagram_pid=$!
wait_url "http://127.0.0.1:$instagram_port/" "仿 Instagram 页面" "$work/instagram-page.log"
ins_series=DmadeSer001 ins_photo=DmadePho002 ins_reel=DmadeRee004 ins_next=DmadeRee005
ins_grid=DmadeGri006 ins_thin=DmadeGri007 ins_gone=DmadeGon009 ins_late=DmadeLat010
ins_state() {
  ab wait --fn "document.querySelector('$1')?.dataset.state === '$2'" >/dev/null || {
    print -r -- "✗ 等 Instagram 的按钮变成 $2 超时，实际：$(ab eval \
      "document.querySelector('$1')?.dataset.state + ' / ' + document.getElementById('himind-toast')?.textContent")"
    return 1
  }
}
ins_open() {
  ab open "http://127.0.0.1:$instagram_port$1" >/dev/null
  ab wait --fn "window.insReady === true" >/dev/null
}
# $1 那一排里：按钮 24 大、离书签 16、和书签一样高、颜色一样，那一排高 $2（防：按钮占了一格，把书签挤到下一行）
ins_beside() {
  print -r -- "(() => { const bar = document.querySelector('$1'), mine = bar.querySelector(':scope > .himind-save-button');
    const mark = [...bar.querySelectorAll('svg')].find((one) => one.getAttribute('aria-label') === '收藏');
    if (!mine) return 'no-button';
    const a = mine.getBoundingClientRect(), b = mark.getBoundingClientRect(), icon = mine.querySelector('svg').getBoundingClientRect();
    const got = { gap: b.left - a.right, top: a.top - b.top, size: a.width, icon: icon.width, tall: bar.getBoundingClientRect().height,
      same: getComputedStyle(mine).color === getComputedStyle(mark).color, line: mine.querySelector('circle').getAttribute('stroke-width'),
      hit: document.elementFromPoint(a.left - 6, a.top + 12) === mine };
    const near = (x, y) => Math.abs(x - y) < 0.6;
    return (near(got.gap, 16) && near(got.top, 0) && got.size === 24 && got.icon === 24 && got.tall === $2 && got.same && got.line === '2' && got.hit)
      || JSON.stringify(got); })()"
}

# 一、首页
ins_home="article[data-code=\"$ins_series\"] .himind-save-button"
ins_open "/"
ab wait --fn "document.querySelectorAll('.himind-save-button').length > 0" >/dev/null
check "Instagram：首页两条帖子各有一个按钮，广告、没有编号的推荐没有（左边网站自己那一列也没有）" \
  "JSON.stringify([...document.querySelectorAll('.himind-save-button')].map((one) => one.dataset.himindId)) === '[\"$ins_series\",\"$ins_photo\"]'"
check "Instagram：首页的按钮和书签一样大、一样高、一样的颜色，离它 16，那一排不被撑高，四周 8 也点得到" "$(ins_beside "article[data-code=\"$ins_series\"] section" 40)"
ab eval "document.documentElement.classList.add('dark'); true" >/dev/null
expect "Instagram：换成深色，按钮跟着变浅（防：深底上看不见）" "getComputedStyle(document.querySelector('$ins_home')).color === 'rgb(245, 245, 245)'"
ab eval "document.documentElement.classList.remove('dark'); true" >/dev/null
act hover "$ins_home"
ab wait --fn "document.getElementById('himind-tooltip')?.style.visibility === 'visible'" >/dev/null
check "Instagram：悬停说明「保存到 himind」" "document.getElementById('himind-tooltip').textContent === '保存到 himind'"
act click "$ins_home"
ins_state "$ins_home" saved
toast_has "已保存「虚构的港口」的帖子"
check "Instagram：存好了是 Instagram 的蓝勾；另一条不跟着变" \
  "document.querySelector('$ins_home circle').getAttribute('fill') === '#0095F6' \
    && document.querySelector('article[data-code=\"$ins_photo\"] .himind-save-button').dataset.state === 'default'"
saved_on_backend "$ins_series" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))[sys.argv[2]]
assert saved["source"] == "ins" and saved["action"] == "save" and saved["root"]["id"] == sys.argv[2], saved["root"]
media = saved["raw"]["media"]
assert media["code"] == sys.argv[2] and media["caption"]["text"].startswith("港口的清晨"), ("防：交上去的是别的", media.get("code"))
assert [one["media_type"] for one in media["carousel_media"]] == [1, 2, 1] and media["carousel_media"][1]["video_versions"], "防：几张里少了，夹着的视频没交"
text = json.dumps(saved["raw"])
assert not [word for word in ("has_liked", "has_viewer_saved", "friendship_status", "tracking") if word in text], "防：看的人赞没赞过也交了"
PY
print -r -- "✓ Instagram：点保存，转圈变蓝勾，提示带作者名；${backend_name}收到这一条（三张都在，夹着的视频也在，和看的人有关的一样没带）"

# 二、点开的那一层：换网址、不重新载入
ins_layer='[role="dialog"] section > .himind-save-button'
act click "[data-open=\"$ins_series\"]"
ins_state "$ins_layer" saved
check "Instagram：点开的那一层，按钮在书签左边、存过的直接是蓝勾；评论右边那颗 12 的「赞」不算一排；首页底下的还是各是各的" \
  "document.querySelectorAll('[role=dialog] .himind-save-button').length === 1 && document.querySelector('$ins_layer').dataset.himindId === '$ins_series' \
    && document.querySelector('article[data-code=\"$ins_photo\"] .himind-save-button').dataset.himindId === '$ins_photo'"
act click ".replies"
ab wait --fn "window.repliesLoaded === true" >/dev/null
act click "$ins_layer"
toast_has "已重新抓取这条帖子"
saved_on_backend "$ins_series" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))[sys.argv[2]]
assert saved["action"] == "refresh", "防：存过的再点没走重新抓取"
assert [(one["pk"], one.get("parent_comment_id")) for one in saved["raw"]["comments"]] == [("11", None), ("13", None), ("12", "11")], saved["raw"]["comments"]
PY
print -r -- "✓ Instagram：存过的再点是重新抓取，页面上显示出来的评论、展开的回复跟着交"
act click ".close"
ab wait --fn "document.querySelectorAll('.himind-save-button').length === 2" >/dev/null
print -r -- "✓ Instagram：关掉那一层，首页的按钮还在、没有多出来的"

# 三、单独的帖子页：数据写在页面里
ins_row='main > section > .himind-save-button'
ins_open "/p/$ins_photo/"
ab wait --fn "document.querySelector('$ins_row')?.dataset.himindId === '$ins_photo'" >/dev/null
check "Instagram：单独的帖子页，按钮离书签 16、一样高，那一排不被撑高" "$(ins_beside "main > section" 55)"
act click "$ins_row"
ins_state "$ins_row" saved
saved_on_backend "$ins_photo" <<'PY'
import json, sys
raw = json.load(open(sys.argv[1]))[sys.argv[2]]["raw"]
assert raw["media"]["code"] == sys.argv[2] and [one["text"] for one in raw["comments"]] == ["写在页面里的评论"], raw["comments"]
PY
print -r -- "✓ Instagram：单独的帖子页，写在页面里的那一份连同评论存进${backend_name}"
ins_open "/p/$ins_gone/"
ab wait --fn "!!document.querySelector('$ins_row')" >/dev/null
act click "$ins_row"
toast_has "没有读到这条帖子"
print -r -- "✓ Instagram：页面没拿到这一条（被删、要登录）照放按钮，点了说清原因、不存"

# 四、整屏短视频
ins_reel_button() { print -r -- "[data-slide=\"$1\"] .himind-save-button"; }
ins_open "/reels/$ins_reel/"
ab wait --fn "document.querySelector('$(ins_reel_button $ins_reel)')?.dataset.himindId === '$ins_reel'" >/dev/null
check "Instagram：整屏短视频，按钮在右边那一列书签的上面：和分享隔一项、书签往下让 44，左右居中；只有眼前那一条有" "(() => {
  const col = document.querySelector('[data-slide=\"$ins_reel\"] .col'), mine = col.querySelector('.himind-save-button').getBoundingClientRect();
  const at = (name) => [...col.querySelectorAll('svg')].find((one) => one.getAttribute('aria-label') === name).getBoundingClientRect();
  const got = { up: mine.top - at('分享').top, down: at('收藏').top - mine.top, side: mine.left - at('收藏').left,
    all: document.querySelectorAll('.himind-save-button').length };
  return (Math.abs(got.up - 64) < 0.6 && Math.abs(got.down - 44) < 0.6 && Math.abs(got.side) < 0.6 && got.all === 1) || JSON.stringify(got); })()"
act click "$(ins_reel_button $ins_reel)"
ins_state "$(ins_reel_button $ins_reel)" saved
toast_has "已保存「虚构的港口」的短视频"
ab eval "document.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowDown' })); true" >/dev/null
ab wait --fn "document.querySelector('$(ins_reel_button $ins_next)')?.dataset.himindId === '$ins_next'" >/dev/null
check "Instagram：往下刷一条，按钮换到新的那一条、还没存，上一条的拿掉" \
  "document.querySelectorAll('.himind-save-button').length === 1 && document.querySelector('$(ins_reel_button $ins_next)').dataset.state === 'default'"

# 五、作者主页的格子
ins_tile() { print -r -- "[data-tile=\"$1\"] > .himind-save-button"; }
ins_open "/madeup_harbor/"
ab wait --fn "document.querySelectorAll('.tile > .himind-save-button').length === 2" >/dev/null
check "Instagram：作者主页的格子，按钮离左上各 8、28 大，平时看不见" "(() => {
  const cell = document.querySelector('[data-tile=\"$ins_grid\"]').getBoundingClientRect(), mine = document.querySelector('$(ins_tile $ins_grid)');
  const at = mine.getBoundingClientRect(), got = [at.left - cell.left, at.top - cell.top, at.width, getComputedStyle(mine).opacity].join();
  return got === '8,8,28,0' || got; })()"
act hover "[data-tile=\"$ins_grid\"]"
expect "Instagram：鼠标停在格子上，白圆出来；别的格子不出" \
  "getComputedStyle(document.querySelector('$(ins_tile $ins_grid)')).opacity === '1' \
    && getComputedStyle(document.querySelector('$(ins_tile $ins_thin)')).opacity === '0'"
act click "$(ins_tile $ins_grid)"
ins_state "$(ins_tile $ins_grid)" saved
check "Instagram：点格子上的按钮存下，没有点开那一条；存过的不停上去也看得见，是 Instagram 的蓝" \
  "!window.linkClicks && getComputedStyle(document.querySelector('$(ins_tile $ins_grid) circle')).fill === 'rgb(0, 149, 246)'"
act click "$(ins_tile $ins_thin)"
toast_has "页面还没有加载这条帖子的全部内容，请点开后再保存"
check "Instagram：从头到尾没向 Instagram 要任何东西（防：插件替用户去取图和视频）" "window.__blocked.length === 0 || JSON.stringify(window.__blocked)"
saved_on_backend "$ins_reel" "$ins_grid" "$ins_series" "$ins_photo" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))
assert sorted(key for key, one in saved.items() if one["source"] == "ins") == sorted(sys.argv[2:]), ("防：没点的、没读全的也存了", list(saved))
assert saved[sys.argv[2]]["raw"]["media"]["product_type"] == "clips"
PY
print -r -- "✓ Instagram：网页手里只有封面的那一格请用户点开再存；${backend_name}里只有点过的四条"
if [[ -n $real ]]; then
  python3 - "$library" <<'PY'
import sys
from pathlib import Path
texts = [(one / "内容.md").read_text(encoding="utf-8") for one in Path(sys.argv[1]).glob("收藏/Instagram/@madeup_harbor/*/")]
assert len(texts) == 4, len(texts)
series = next(text for text in texts if "/p/DmadeSer001/" in text)
for line in ["来源: Instagram", '作者: "虚构的港口（@madeup_harbor）"', "港口的清晨。", "![视频](", "在哪个港口？", "虚构港，早上去"]:
    assert line in series, (line, series)
assert any("链接: https://www.instagram.com/reel/DmadeRee004/" in text for text in texts), "防：短视频记成帖子页"
PY
  print -r -- "✓ Instagram：真后台存下的 内容.md 有作者、正文、夹着的视频、评论和回复；短视频的链接是短视频页"
fi

# 六、打开就存（第 06 张）：himind 设置里「Instagram」开着，点开的、单独打开的、整屏刷到的每一条不用点就存；首页刷过去的不存；关着只有按钮
ins_quiet="!document.getElementById('himind-toast')"  # 这一页一条提示都没出过
ins_open "/p/$ins_late/"
ab wait --fn "document.querySelector('$ins_row')?.dataset.himindId === '$ins_late'" >/dev/null
sleep 1.5  # 评论 0.7 秒后到，再给插件问开关的时间：这里要的是不存
check "Instagram 打开就存：关着（默认），打开帖子不存、不出提示，只有按钮（防：一装上插件就把看过的全存进来）" \
  "document.querySelector('$ins_row').dataset.state === 'default' && $ins_quiet"
auto_save_switch ins true
ins_open "/p/$ins_late/"
ins_state "$ins_row" saved
toast_has "已保存「虚构的港口」的帖子"
saved_on_backend "$ins_late" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1])).get(sys.argv[2])
assert saved and saved["action"] == "save", ("防：自动存的没到后台、或当成重新抓取", saved and saved["action"])
assert [one["text"] for one in saved["raw"]["comments"]] == ["在哪个港口？", "好看"], ("防：没等评论到就存了", saved["raw"]["comments"])
PY
print -r -- "✓ Instagram 打开就存：开着，打开帖子不用点，等评论到了一起存进${backend_name}"
check "Instagram 打开就存：提示上是「在 himind 里看」「撤销」两个按钮（防：自动存了想撤没处撤）" \
  "[...document.querySelectorAll('#himind-toast button')].map((one) => one.textContent).join() === '在 himind 里看,撤销'"
ins_open "/"
ab wait --fn "document.querySelectorAll('.himind-save-button').length === 2" >/dev/null
sleep 1
check "Instagram 打开就存：首页刷过去的不存、不出提示" "$ins_quiet"
act click "[data-open=\"$ins_series\"]"
toast_has "此前已保存"
saved_on_backend "$ins_series" <<'PY'
import json, sys
assert json.load(open(sys.argv[1]))[sys.argv[2]]["action"] == "refresh", "防：把存过的那一条当新的又交了一遍、盖掉 himind 里的"
PY
print -r -- "✓ Instagram 打开就存：从首页点开存过的，说「此前已保存」，不重新交"
ins_open "/reels/$ins_reel/"
toast_has "此前已保存"
ab eval "document.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowDown' })); true" >/dev/null
ab wait --fn "document.querySelector('$(ins_reel_button $ins_next)')?.dataset.himindId === '$ins_next'" >/dev/null
ins_state "$(ins_reel_button $ins_next)" saved
toast_has "已保存「虚构的港口」的短视频"
saved_on_backend "$ins_next" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1])).get(sys.argv[2])
assert saved and saved["action"] == "save", "防：往下刷到的那一条没自动存"
PY
print -r -- "✓ Instagram 打开就存：短视频往下刷一条，刷到的那一条不用点也存进${backend_name}"
ins_open "/p/$ins_late/"
sleep 1.5
check "Instagram 打开就存：同一个标签页里再打开，不再存、不出提示（防：每打开一次说一遍）" "$ins_quiet"
auto_save_switch ins false

ab errors --json | python3 -c 'import json,sys; errors=json.load(sys.stdin)["data"]["errors"]; assert not errors, errors'
print -r -- "✓ 仿 Instagram 页面上没有报错"
