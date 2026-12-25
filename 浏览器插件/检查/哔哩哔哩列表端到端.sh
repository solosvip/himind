# 插件检查的哔哩哔哩动态列表那一段（哔哩哔哩这条线第 12 张；跑检查.sh source 进来，用它的浏览器、后台和 check、act、toast_has、saved_on_backend 这些小函数）。
# 仿的动态首页上真点：每条底下那一排第四格「保存」，和「转发、评论、点赞」一样大、几格分匀；不点进去就存下全文，视频动态存成那条视频；
# 直播、番剧更新的不放；全文要不到的说清怎么办；往下滚加出来的每条都有、不重复；开着自动保存时，列表里路过的也不存。
node "$here/仿哔哩哔哩页面.mjs" "$bili_port" >"$work/bili-page.log" 2>&1 &
bili_pid=$!
wait_url "http://127.0.0.1:$bili_port/" 仿哔哩哔哩页面 "$work/bili-page.log"
bili_samples="$repo/app/Tests/Samples/BiliCollect.json"
feed_draw=900000000000000011
feed_column=900000000000000012
feed_forward=900000000000000014
feed_lost=900000000000000017
feed_bvid=BV1Feed00001
feed_open() {
  ab open "http://127.0.0.1:$bili_port/feed" >/dev/null
  ab wait --fn "window.biliReady === true && document.querySelectorAll('.himind-save-button').length >= 5" >/dev/null
}
feed_button() { print -r -- ".bili-dyn-item__footer > .himind-save-button[data-place=foot][data-himind-id=\"$1\"]"; }
feed_still() { ab wait --fn "document.querySelector('$(feed_button $1)').getAnimations({ subtree: true }).length === 0" >/dev/null; }
feed_state() {
  ab wait --fn "document.querySelector('$(feed_button $1)')?.dataset.state === '$2'" >/dev/null && return
  print -r -- "✗ 等列表里的按钮（$1）变成 $2 超时，实际：$(look "document.querySelector('$(feed_button $1)')?.dataset.state
    + ' / ' + document.getElementById('himind-toast')?.textContent")"
  return 1
}
feed_asked="fetch('/asked').then((reply) => reply.json())"
# 图文、专栏、转发、视频各一颗，编号对得上那一条；直播、番剧更新的没有
feed_right="(() => { const got = [...document.querySelectorAll('.bili-dyn-item')].map((item) => { const { id_str, type, modules } = item.__vue__.data;
    const want = type.endsWith('_AV') ? modules.module_dynamic.major.archive.bvid : /_(LIVE_RCMD|PGC_UNION)$/.test(type) ? '' : id_str;
    return [...item.querySelectorAll('.himind-save-button')].map((one) => one.dataset.himindId).join() === want; });
  return (got.length >= 7 && got.every(Boolean)) || JSON.stringify(got); })()"
# 一颗按钮和同一排的三格：一样大、几格之间一样宽；图标、字离得一样远、一样高；颜色是 $2
feed_aligned() {
  print -r -- "(() => { const mine = document.querySelector('$(feed_button $1)'), foot = mine.parentElement, box = (one) => one.getBoundingClientRect();
    const words = (one) => { const range = document.createRange(); range.selectNodeContents(one); return box(range); };
    const cells = [...foot.children].map(box), gaps = cells.slice(1).map((one, k) => one.left - cells[k].right);
    const other = foot.querySelector('.bili-dyn-action'), icon = box(mine.querySelector('svg')), its = box(other.querySelector('svg'));
    const text = words(mine.querySelector('.himind-save-caption')), its2 = words(other.lastChild);
    const near = (a, b) => Math.abs(a - b) < 0.6;
    const got = { cells: cells.map((one) => [one.width, one.height, one.top - cells[0].top]), gaps,
      words: mine.textContent, color: getComputedStyle(mine).color, icon: [icon.width, icon.height, icon.left - cells[3].left, icon.top - its.top],
      text: [text.left - icon.right, its2.left - its.right, text.top + text.height / 2 - its2.top - its2.height / 2],
      font: [getComputedStyle(mine).fontFamily === getComputedStyle(other).fontFamily, getComputedStyle(mine).fontSize] };
    return (cells.length === 4 && got.cells.every(([w, h, top]) => w === 104 && h === 50 && top === 0) && gaps.every((one) => near(one, gaps[0]) && one > 0)
      && got.icon.join() === '18,18,0,0' && near(got.text[0], got.text[1]) && near(got.text[2], 0) && got.font.join() === 'true,13px' && got.words === '保存'
      && got.color === '$2') || JSON.stringify(got); })()"
}
feed_gray="rgb(97, 102, 109)"
feed_blue="rgb(0, 174, 236)"

# 一、每条一颗，和那一排一样；没点以前没问过哔哩哔哩
ab set viewport 1280 900 >/dev/null
feed_open
check "哔哩哔哩列表：图文、专栏、视频、转发每条一颗，直播、番剧更新的不放" "$feed_right"
check "哔哩哔哩列表：那一排的第四格，几格一样大、之间一样宽，图标和字同「转发」一样大、一样高、一样的灰" "$(feed_aligned $feed_draw "$feed_gray")"
check "哔哩哔哩列表：没点以前一条都没问过哔哩哔哩（防：一露出来就挨个去要全文）" "$feed_asked.then((asked) => asked.length === 0 || JSON.stringify(asked))"
act hover "$(feed_button $feed_draw)"
ab wait --fn "document.getElementById('himind-tooltip')?.style.visibility === 'visible'" >/dev/null
feed_still $feed_draw
check "哔哩哔哩列表：指上去图标和字都变哔哩哔哩的蓝，悬停说明「保存到 himind」" \
  "$(feed_aligned $feed_draw "$feed_blue") === true && document.getElementById('himind-tooltip').textContent === '保存到 himind'"

# 二、图文：列表里只有开头一截，存下的是全文；只为点的这一条问了一次
act click "$(feed_button $feed_draw)"
feed_state $feed_draw saved
toast_has "已保存「虚构的观星人」的动态"
check "哔哩哔哩列表：只为点的这一条问了一次全文" \
  "$feed_asked.then((asked) => (asked.length === 1 && asked[0].includes('/opus/detail?id=$feed_draw&')) || JSON.stringify(asked))"
saved_on_backend "$feed_draw" "$bili_samples" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))[sys.argv[2]]
want = json.load(open(sys.argv[3]))["dynamic"]["raw"]["opus"]
want = {**want, "id_str": sys.argv[2], "basic": {**want["basic"], "comment_id_str": sys.argv[2]}}
assert saved["raw"] == {"opus": want}, ("防：存下的只有列表里那一截", saved["raw"])
if "page_url" in saved:
    assert saved["page_url"] == "https://www.bilibili.com/opus/" + sys.argv[2], ("防：网址记成了动态首页", saved["page_url"])
PY
ab eval "document.activeElement?.blur(); true" >/dev/null
ab mouse move 1 1 >/dev/null
feed_still $feed_draw
check "哔哩哔哩列表：存好了，鼠标移开整格还是蓝的，圆里是勾，别的几条不变" \
  "$(feed_aligned $feed_draw "$feed_blue") === true && getComputedStyle(document.querySelector('$(feed_button $feed_draw) circle')).fill === '$feed_blue'
    && document.querySelectorAll('.himind-save-button[data-state=saved]').length === 1"

# 三、专栏存下全文；转发的连原动态一起；视频动态存成那条视频
act click "$(feed_button $feed_column)"
feed_state $feed_column saved
toast_has "已保存「虚构的观星人」的专栏"
saved_on_backend "$feed_column" "$bili_samples" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))[sys.argv[2]]
want = json.load(open(sys.argv[3]))["column"]["raw"]["opus"]
assert saved["raw"]["opus"]["modules"] == want["modules"], ("防：专栏只存下列表里那一截", saved["raw"])
PY
act click "$(feed_button $feed_forward)"
feed_state $feed_forward saved
toast_has "已保存「虚构的望远镜店」的动态"
saved_on_backend "$feed_forward" "$bili_samples" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))[sys.argv[2]]
want = json.load(open(sys.argv[3]))["forward"]["raw"]
want["opus"]["id_str"] = sys.argv[2]
assert saved["raw"] == want, ("防：转发的话、原动态少带了一样，或者存成了列表里别的一条", saved["raw"])
if "page_url" in saved:
    assert saved["page_url"] == "https://t.bilibili.com/" + sys.argv[2], ("防：转发的动态没有 /opus/ 页，网址打不开", saved["page_url"])
PY
act click "$(feed_button $feed_bvid)"
feed_state $feed_bvid saved
toast_has "已保存「虚构的观星人」的视频"
saved_on_backend "$feed_bvid" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))[sys.argv[2]]
raw = saved["raw"]
assert saved["root"].get("kind", "video") == "video" and raw["videoData"]["bvid"] == sys.argv[2] and "page" not in raw, ("防：视频动态没存成那条视频", saved)
PY
print -r -- "✓ 哔哩哔哩列表：专栏是全文，转发的连原动态一起，视频动态是那条视频"

# 四、全文要不到：说清怎么办，不存半截
act click "$(feed_button $feed_lost)"
toast_has "这一条的全文还没读到"
feed_state $feed_lost default
check "哔哩哔哩列表：全文要不到的回到没存过的样子，能再点；没有因此多存一条（防：悄悄存下半截）" \
  "document.querySelectorAll('.himind-save-button[data-state=saved]').length === 4 && document.querySelector('$(feed_button $feed_lost)').disabled === false
    && $feed_right"

# 五、往下滚：加出来的一百条每条都有、不重复；存过的那条再出现直接是蓝勾；网页拿下又放回来的还是一颗
ab eval "window.biliMore(60, 1) && window.biliMore(40, 61) && window.biliPut('$feed_draw')" >/dev/null
expect "哔哩哔哩列表：往下滚一百条，每条都有一颗、不重复" "document.querySelectorAll('.bili-dyn-item').length === 108 && $feed_right"
expect "哔哩哔哩列表：存过的那条再出现，直接是蓝勾" \
  "[...document.querySelectorAll('$(feed_button $feed_draw)')].map((one) => one.dataset.state).join() === 'saved,saved'"
check "哔哩哔哩列表：一百条时问一遍每条是什么不到 20 毫秒（防：越滚越卡）" "(() => { let n = 0;
  const once = () => { const from = performance.now(); document.addEventListener('himind-bili-answer', () => { n += 1; }, { once: true });
    document.dispatchEvent(new CustomEvent('himind-bili-ask', { detail: JSON.stringify({ ask: -1, feed: true }) })); return performance.now() - from; };
  const took = Math.min(once(), once(), once(), once(), once()); return (n === 5 && took < 20) || JSON.stringify([n, took]); })()"
ab eval "window.biliAway()" >/dev/null
ab eval "window.biliBack()" >/dev/null
expect "哔哩哔哩列表：网页拿下又放回来的，还是一颗、还是蓝勾" \
  "$feed_right && document.querySelector('.bili-dyn-item .himind-save-button').dataset.state === 'saved'"
ab eval "window.biliReuse()" >/dev/null
expect "哔哩哔哩列表：同一块地方换成了另一条，按钮跟着换、没存过（防：存成上一条）" \
  "$feed_right && [...document.querySelectorAll('.himind-save-button')].at(-1).dataset.state === 'default'"

# 六、开着自动保存时，列表里路过的不存
auto_save_switch bili true
feed_open
sleep 1
check "哔哩哔哩列表：开着「打开就存」，列表里路过的也不自己存（防：滚一遍动态存进来几百条）" \
  "document.querySelector('$(feed_button $feed_lost)').dataset.state === 'default' && !globalThis.himindSeen.said.some((one) => one.includes('保存'))
    && $feed_asked.then((asked) => asked.filter((one) => one.includes('$feed_lost')).length === 1)"
auto_save_switch bili false
ab set viewport 1280 720 >/dev/null
kill "$bili_pid" 2>/dev/null || true
wait "$bili_pid" 2>/dev/null || true
bili_pid=""
