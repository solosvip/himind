# 插件检查的抖音那一段（抖音这条线第 02 张；跑检查.sh 在小红书那一段后面 source 进来，用它的浏览器、后台和 check、act、toast_has、saved_on_backend 这些小函数）。
# 仿抖音页面上真点（页面自己用 XMLHttpRequest 去要作品和评论，和真抖音一样）：
# 直接打开的作品页放在视频下面那一横排的最后、图标右边写「保存」；精选点开的那一层、推荐里当前在放的那一条放在右边一竖列的分享下面、图标下面写「保存」
# （第 01 张用户在小样里定的 A）；黑底上是白圆黑箭头。点了交给后台的是页面要来的那一条 { aweme, comments }（展开过的回复也在），不向抖音多要东西；
# 往下刷一条按钮跟着换；页面没拿到的照放，点了说清原因、不存。对着真后台跑时（跑检查.sh 真后台）再核对 内容.md。
# 图文作品（第 06 张）：推荐里刷到的照列表里的交，直接打开的图文页（/note/）作品在页面流里、按钮在图片框那一竖列，都说 note。
# 自动保存（第 04 张）在最后：设置里开着，一打开就存、推荐往下刷到的每一条都存；能撤销；同一个标签页里同一条只自动存一回。
node "$here/仿抖音页面.mjs" "$douyin_port" >"$work/douyin-page.log" 2>&1 &
douyin_pid=$!
wait_url "http://127.0.0.1:$douyin_port/jingxuan" 仿抖音页面 "$work/douyin-page.log"
dy_video=7700000000000000001
dy_second=7700000000000000002
dy_images=7700000000000000003
dy_missing=7700000000000000004
dy_note=7700000000000000007
dy_row='[data-e2e="video-share-icon-container"] + .himind-save-button'
dy_column='[data-e2e="feed-active-video"] .himind-save-button'
dy_state() {
  ab wait --fn "document.querySelector('$1')?.dataset.state === '$2'" >/dev/null || {
    print -r -- "✗ 等抖音的按钮变成 $2 超时，实际：$(ab eval "document.querySelector('$1')?.dataset.state + ' / ' + document.getElementById('himind-toast')?.textContent")"
    return 1
  }
}
dy_open() {
  ab open "http://127.0.0.1:$douyin_port$1" >/dev/null
  ab wait --fn "window.dyReady === true" >/dev/null
}
# 推荐往下刷一条：直接给页面发向下键（仿抖音页面自己听 keydown 换到下一条）。不用 ab press：无界面 Chrome 里按了它，
# 这一页就算「看不见」了，之后连重新打开都不出帧，插件攒到下一帧再放按钮就一直放不上（第 04 张时撞到）
dy_next() { ab eval "document.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowDown' })); true" >/dev/null; }
# 横排：按钮紧跟在分享后面，图标和分享图标竖直居中、一样 28px，「保存」和分享的数在一条线上、离图标 7px，图标离分享那一项 10px，那一排还是 46px 高
dy_row_aligned="(() => { const share = document.querySelector('[data-e2e=\"video-share-icon-container\"]'); const mine = share.nextElementSibling;
  if (!mine?.classList.contains('himind-save-button')) return 'not-after-share';
  const icon = mine.querySelector('svg').getBoundingClientRect(), theirs = share.querySelector('svg').getBoundingClientRect();
  const word = mine.querySelector('.himind-save-caption').getBoundingClientRect(), count = share.lastElementChild.getBoundingClientRect();
  const got = { gap: icon.left - share.getBoundingClientRect().right - parseFloat(getComputedStyle(share).marginRight), size: icon.width,
    middle: (icon.top + icon.bottom - theirs.top - theirs.bottom) / 2, text: (word.top + word.bottom - count.top - count.bottom) / 2,
    after: word.left - icon.right, caption: mine.textContent, row: share.parentElement.getBoundingClientRect().height,
    white: mine.querySelector('circle').getAttribute('fill') };
  const near = (a, b) => Math.abs(a - b) < 0.5;
  return (near(got.gap, 10) && got.size === 28 && near(got.middle, 0) && near(got.text, 0) && near(got.after, 7) && got.caption === '保存'
    && got.row === 46 && got.white === '#FFFFFF') || JSON.stringify(got); })()"
# 竖列：按钮紧跟在分享那一项后面，和那一列一样 53px 宽、居中；图标 32px、离分享那一项 16px，「保存」在图标下面 10px
dy_column_aligned="(() => { const item = document.querySelector('[data-e2e=\"feed-active-video\"] [data-e2e=\"video-player-share\"]').parentElement;
  const mine = item.nextElementSibling;
  if (!mine?.classList.contains('himind-save-button')) return 'not-under-share';
  const box = mine.getBoundingClientRect(), theirs = item.getBoundingClientRect(), icon = mine.querySelector('svg').getBoundingClientRect();
  const word = mine.querySelector('.himind-save-caption').getBoundingClientRect();
  const got = { center: (box.left + box.right - theirs.left - theirs.right) / 2, icon: (icon.left + icon.right - theirs.left - theirs.right) / 2,
    width: box.width, top: icon.top - theirs.bottom, size: icon.width, gap: word.top - icon.bottom, caption: mine.textContent };
  const near = (a, b) => Math.abs(a - b) < 0.5;
  return (near(got.center, 0) && near(got.icon, 0) && got.width === 53 && near(got.top, 16) && got.size === 32 && near(got.gap, 10)
    && got.caption === '保存') || JSON.stringify(got); })()"
# 小一号的那一列：图标 23px、离分享那一项 9px，「保存」12px、离图标 9px，还是居中
dy_column_compact="(() => { const item = document.querySelector('[data-e2e=\"feed-active-video\"] [data-e2e=\"video-player-share\"]').parentElement;
  const mine = item.nextElementSibling, theirs = item.getBoundingClientRect(), icon = mine.querySelector('svg').getBoundingClientRect();
  const word = mine.querySelector('.himind-save-caption');
  const got = { icon: (icon.left + icon.right - theirs.left - theirs.right) / 2, size: icon.width, top: icon.top - theirs.bottom,
    gap: word.getBoundingClientRect().top - icon.bottom, font: getComputedStyle(word).fontSize };
  const near = (a, b) => Math.abs(a - b) < 0.5;
  return (near(got.icon, 0) && got.size === 23 && near(got.top, 9) && near(got.gap, 9) && got.font === '12px') || JSON.stringify(got); })()"
dy_resize() { ab eval "document.documentElement.classList.toggle('compact', $1); window.dispatchEvent(new Event('resize')); true" >/dev/null; }

# 一、直接打开的作品页
dy_open "/video/$dy_video"
ab wait --fn "!!document.querySelector('$dy_row')" >/dev/null
check "抖音：直接打开的作品页，按钮在视频下面那一横排的最后、分享后面，只放一个" "document.querySelectorAll('.himind-save-button').length === 1"
check "抖音：横排的按钮和分享对齐（图标居中、「保存」和数在一条线上、间距照小样），黑底上是白圆黑箭头，那一排不被撑高" "$dy_row_aligned"
act hover "$dy_row"
ab wait --fn "document.getElementById('himind-tooltip')?.style.visibility === 'visible'" >/dev/null
check "抖音：悬停说明「保存到 himind」" "document.getElementById('himind-tooltip').textContent === '保存到 himind'"
act click ".expand"
ab wait --fn "window.repliesLoaded === true" >/dev/null
act click "$dy_row"
dy_state "$dy_row" saved
toast_has "已保存「虚构的博主」的视频"
saved_on_backend "$dy_video" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))[sys.argv[2]]
assert saved["source"] == "douyin" and saved["action"] == "save" and saved["root"]["id"] == sys.argv[2], ("防：按钮问存没存和存的时候编号对不上", saved["root"])
aweme = saved["raw"]["aweme"]
assert aweme["aweme_id"] == sys.argv[2] and aweme["item_title"] == "虚构的山里露营", ("防：交上去的是别的", aweme.get("item_title"))
assert aweme["video"]["play_addr"]["uri"] == "v0200fg10000fake0000000000000001", "防：视频那一块没交"
comments = saved["raw"]["comments"]
assert [c["cid"] for c in comments] == ["c1", "c3"], "防：评论没跟着交"
assert [r["cid"] for r in comments[0]["reply_comment"]] == ["c2", "c4"], "防：展开的回复没跟着交"
PY
print -r -- "✓ 抖音：点保存，转圈变蓝勾，提示带作者名；${backend_name}收到这一条（编号、标题、视频、评论连展开的回复都对）"
check "抖音：存的时候没向抖音要任何东西（防：插件替用户去取封面、视频、别的页面）" "window.__blocked.length === 0 || JSON.stringify(window.__blocked)"

# 二、精选上点开的那一层：换网址、不重新载入
dy_open "/jingxuan"
check "抖音：精选的卡片墙上没有按钮（防：没点开也放）" "!document.querySelector('.himind-save-button')"
act click "a.card[data-id='$dy_video']"
ab wait --fn "window.dyShown === '$dy_video' && document.querySelector('$dy_column')?.dataset.himindId === '$dy_video'" >/dev/null
dy_state "$dy_column" saved
check "抖音：点开的那一层，按钮在右边一竖列的分享下面，是这一条的、存过的直接是蓝勾（问过 himind），只放一个" \
  "document.querySelectorAll('.himind-save-button').length === 1"
check "抖音：竖列的按钮和那一列对齐（一样宽、居中，图标、「保存」的间距照小样）" "$dy_column_aligned"
dy_resize true
ab wait --fn "document.querySelector('$dy_column')?.hasAttribute('data-compact') === true" >/dev/null
check "抖音：窗口矮、抖音换成小一号的那一列，按钮跟着换小一号的（防：一列小图标里夹一个大按钮）" "$dy_column_compact"
dy_resize false
ab wait --fn "document.querySelector('$dy_column')?.hasAttribute('data-compact') === false" >/dev/null
check "抖音：窗口拉高、那一列变回正常，按钮也变回来" "$dy_column_aligned"
act click "$dy_column"
toast_has "已重新抓取这条视频"
saved_on_backend "$dy_video" <<'PY'
import json, sys
assert json.load(open(sys.argv[1]))[sys.argv[2]]["action"] == "refresh", "防：存过的再点没走重新抓取"
PY
print -r -- "✓ 抖音：存过的再点是重新抓取，提示「已重新抓取这条视频」"
act click ".close"
ab wait --fn "!document.querySelector('.mask')" >/dev/null
check "抖音：关掉那一层，按钮跟着没了" "!document.querySelector('.himind-save-button')"
act click "a.card[data-id='$dy_missing']"
ab wait --fn "window.dyShown === '$dy_missing' && !!document.querySelector('$dy_column')" >/dev/null
act click "$dy_column"
toast_has "没有读到这条作品"
print -r -- "✓ 抖音：页面没拿到这一条（被删、要登录、要验证）照放按钮，点了说清原因、不存"

# 三、推荐往下刷
dy_open "/?recommend=1"
ab wait --fn "document.querySelector('$dy_column')?.dataset.himindId === '$dy_second'" >/dev/null
check "抖音：推荐里只给当前在放的那一条放按钮（防：下面没在放的也放）" "document.querySelectorAll('.himind-save-button').length === 1"
act click "$dy_column"
dy_state "$dy_column" saved
saved_on_backend "$dy_second" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1])).get(sys.argv[2])
assert saved and saved["raw"]["aweme"]["aweme_id"] == sys.argv[2], "防：推荐列表里拿到的那一条没存上"
PY
print -r -- "✓ 抖音：推荐里当前在放的那一条点保存，存进${backend_name}（作品是页面要来的推荐列表里的）"
dy_next
ab wait --fn "document.querySelector('$dy_column')?.dataset.himindId === '$dy_images'" >/dev/null
check "抖音：往下刷一条，按钮跟着换到新的那一条，上一条的拿掉、还没存" \
  "document.querySelectorAll('.himind-save-button').length === 1 && document.querySelector('$dy_column').dataset.state === 'default'"
act click "$dy_column"
dy_state "$dy_column" saved
toast_has "已保存「虚构的博主」的图文"
saved_on_backend "$dy_images" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))
mine = saved.get(sys.argv[2])
# 真后台不记交来时说的是哪种（收下了就说明说对了，内容.md 的链接在后面核对），假后台记着
assert mine and mine["root"].get("kind", "note") == "note", ("防：图文作品当视频交、后台拒收", mine and mine["root"])
assert mine["root"].get("url", "/note/" + sys.argv[2]).endswith("/note/" + sys.argv[2]), mine["root"]
assert len(mine["raw"]["aweme"]["images"]) == 2, "防：图没跟着交"
assert "7700000000000000004" not in saved, "防：没读到的也交了"
PY
print -r -- "✓ 抖音：推荐里刷到的图文作品（JSON 字符串里拆出来的那一种）点保存，说 note、两张图一起存进${backend_name}；没读到的没存"

# 四、直接打开的图文作品页：作品在网页自带的页面流里，按钮在图片框里那一竖列（这一页「当前在放」的标记不包着那一列）
dy_note_button='[data-e2e="note-detail"] .himind-save-button'
dy_open "/note/$dy_note"
ab wait --fn "document.querySelector('$dy_note_button')?.dataset.himindId === '$dy_note'" >/dev/null
check "抖音：直接打开的图文页，按钮在图片框那一竖列的分享下面，只放一个（防：照「当前在放」找那一列，放不上）" \
  "document.querySelectorAll('.himind-save-button').length === 1"
check "抖音：图文页那一列的按钮和那一列对齐（一样宽、居中，图标、「保存」的间距照小样）" "${dy_column_aligned//feed-active-video/note-detail}"
act click "$dy_note_button"
dy_state "$dy_note_button" saved
toast_has "已保存「虚构的博主」的图文"
saved_on_backend "$dy_note" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))[sys.argv[2]]
want = {"kind": "note", "id": sys.argv[2], "url": "https://www.douyin.com/note/" + sys.argv[2]}
# 真后台只记编号（收下了就说明说对了是图文作品），假后台三样都记着
assert saved["root"] == {key: want[key] for key in saved["root"]} and "id" in saved["root"], ("防：后台认不出是图文作品", saved["root"])
aweme = saved["raw"]["aweme"]
assert aweme["aweme_id"] == sys.argv[2] and aweme["author"]["nickname"] == "虚构的博主", ("防：页面流里的作品没改回列表那种写法", list(aweme)[:8])
assert [one["url_list"][0].split("fakephoto")[1][:1] for one in aweme["images"]] == ["3", "4", "5"], "防：图没交全"
assert aweme["statistics"]["digg_count"] == 34000 and aweme["music"]["title"] == "虚构的午后", "防：点赞数、背景音乐丢了"
PY
print -r -- "✓ 抖音：直接打开的图文页点保存，页面流里的作品改成列表那种写法、三张图一起存进${backend_name}，提示写「图文」"
check "抖音：存图文作品没向抖音要任何东西（防：插件替用户去取图）" "window.__blocked.length === 0 || JSON.stringify(window.__blocked)"
if [[ -n $real ]]; then
  python3 - "$library" <<'PY'
import sys
from pathlib import Path
texts = {f: (f / "内容.md").read_text(encoding="utf-8") for f in Path(sys.argv[1]).glob("收藏/抖音/@虚构的博主/*/")}
assert len(texts) == 4, list(texts)
note = next(t for t in texts.values() if "# 虚构的周末书店" in t)
for line in ["链接: https://www.douyin.com/note/7700000000000000007", '音乐: "虚构的午后 - 虚构乐队"', "fakephoto3", "fakephoto5"]:
    assert line in note, (line, note)
assert "视频/" not in note and "v0300fg10000fakeslides" not in note, "防：图文作品拼的那段视频当视频存"
PY
  print -r -- "✓ 抖音：真后台存下的图文作品 内容.md 有 /note/ 链接、背景音乐、三张图，没把拼图的那段当视频"
fi
if [[ -n $real ]]; then
  python3 - "$library" <<'PY'
import sys
from pathlib import Path
texts = {f: (f / "内容.md").read_text(encoding="utf-8") for f in Path(sys.argv[1]).glob("收藏/抖音/@虚构的博主/*/")}
text = next(t for t in texts.values() if "# 虚构的山里露营" in t)
for line in ["来源: 抖音", "# 虚构的山里露营", "第一次带猫去露营", "![视频](https://www.douyin.com/aweme/v1/play/?video_id=v0200fg10000fake0000000000000001)",
             "## 评论", "  - **虚构的博主（作者）** · "]:
    assert line in text, (line, text)
# 最后一回是在精选那一层重新抓取的，那里没展开回复：评论照页面那时拿到的换掉（和小红书一样），先前展开的那条不留
assert "谢谢！" not in text, "防：重新抓取没换成页面现在的评论"
PY
  print -r -- "✓ 抖音：真后台存下的 内容.md 有标题、文字、只带视频编号的视频地址、评论，作者回的标出来；重新抓取换成页面那时的评论"
fi
# 五、自动保存（第 04 张）：himind 设置里「抖音」开着，一打开就存，推荐往下刷到的每一条都存；关着只有按钮；同一个标签页里同一条只自动存一回。
dy_auto_save() { auto_save_switch douyin $1; }  # 跑检查.sh 里的：假后台写 auto_save.json，真后台照设置接口拨
dy_quiet="!document.getElementById('himind-toast')"  # 这一页一条提示都没出过
dy_auto_first=7700000000000000005
dy_auto_next=7700000000000000006
dy_auto_open() {
  dy_open "/?recommend=2"
  ab wait --fn "document.querySelector('$dy_column')?.dataset.himindId === '$dy_auto_first'" >/dev/null
}
dy_auto_open
sleep 1  # 给插件问开关的时间：这里要的是不存
check "抖音自动保存：关着（默认），推荐里打开不存、不出提示，只有按钮（防：一装上插件，推荐页刷到的全存进来）" \
  "document.querySelector('$dy_column')?.dataset.state === 'default' && $dy_quiet"
dy_auto_save true
dy_auto_open
dy_state "$dy_column" saved
toast_has "已保存「虚构的博主」的视频"
saved_on_backend "$dy_auto_first" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1])).get(sys.argv[2])
assert saved and saved["action"] == "save" and saved["raw"]["aweme"]["aweme_id"] == sys.argv[2], ("防：自动存的没到后台、或当成重新抓取", saved and saved["action"])
PY
print -r -- "✓ 抖音自动保存：开着，推荐里打开不用点就存进${backend_name}，按钮变勾，提示「已保存「虚构的博主」的视频」"
check "抖音自动保存：存好的提示上是「在 himind 里看」「撤销」两个按钮（防：自动存了想撤没处撤）" \
  "[...document.querySelectorAll('#himind-toast button')].map((one) => one.textContent).join() === '在 himind 里看,撤销'"
act click "#himind-toast button:last-of-type"
toast_has "已撤销，移到了 himind 的废纸篓"
dy_state "$dy_column" default
saved_on_backend "$dy_auto_first" <<'PY'
import json, sys
assert json.load(open(sys.argv[1]))[sys.argv[2]].get("trashed") is True, "防：点了撤销，这一条没进废纸篓"
PY
print -r -- "✓ 抖音自动保存：点提示上的「撤销」，这一条进了${backend_name}的废纸篓，按钮变回没存的"
dy_next
ab wait --fn "document.querySelector('$dy_column')?.dataset.himindId === '$dy_auto_next'" >/dev/null
dy_state "$dy_column" saved
saved_on_backend "$dy_auto_next" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1])).get(sys.argv[2])
assert saved and saved["action"] == "save", "防：推荐往下刷到的那一条没自动存"
PY
print -r -- "✓ 抖音自动保存：推荐往下刷一条，刷到的那一条不用点也存进${backend_name}"
dy_auto_open
sleep 1
check "抖音自动保存：同一个标签页里再打开，撤了的那一条不再存、不出提示（防：每打开一次存一遍；撤了又自己存回来）" \
  "$dy_quiet && document.querySelector('$dy_column')?.dataset.state === 'default'"
dy_auto_save false

ab errors --json | python3 -c 'import json,sys; errors=json.load(sys.stdin)["data"]["errors"]; assert not errors, errors'
print -r -- "✓ 仿抖音页面上没有报错"
