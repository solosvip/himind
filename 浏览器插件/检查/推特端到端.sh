# 插件检查的推特那一段（跑检查.sh 最先 source 进来，用它的浏览器、后台和 check、act、toast_has、saved_on_backend 这些小函数）：
# 首页、推文串、长文页、详情页上真点；已存过、存不成、himind 没开时的样子；直接打开一条推文。
ab wait --fn "window.homeReady === true && document.querySelectorAll('.himind-save-button').length >= 6" >/dev/null
check "首页：每条普通推文一个按钮，广告没有" "document.querySelectorAll('article .himind-save-button').length === 6 && !$(button 900) \
  && [...document.querySelectorAll('article')].every((a) => a.querySelectorAll('.himind-save-button').length <= 1)"
check "转推卡按原文编号存；引用卡里的时间不被误认成本条" "$(button 301)?.dataset.himindId === '301' && $(button 600)?.dataset.himindId === '600'"
check "普通操作栏：跟在分享后面占一格，和分享图标竖直居中、隔一格、在最右边" "$(aligned "[data-case='100'] .bar" 20 36)"
act hover "[data-case='100'] .himind-save-button"
ab wait --fn "document.getElementById('himind-tooltip')?.style.visibility === 'visible'" >/dev/null
check "悬停说明完整显示在最上层，不被下一条推文盖住、不出窗口（v0.3.0 被切掉）" "(() => {
  const tip=document.getElementById('himind-tooltip'); const r=tip.getBoundingClientRect();
  tip.style.pointerEvents='auto'; const hit=document.elementFromPoint(r.left+r.width/2, r.top+r.height/2); tip.style.pointerEvents='none';
  return hit===tip && tip.textContent==='保存到 himind' && r.left>=0 && r.right<=innerWidth && r.top>=0 && r.bottom<=innerHeight; })()"
# 底色有 0.2 秒渐变；刚启动的浏览器偶尔在渐变走完前就被取值（五遍里见过一遍），所以等它到位。
expect "悬停有推特那样的淡蓝圆底" "(() => { const b=$(button 100); const bg=getComputedStyle(b).backgroundColor;
  return bg === 'rgba(29, 155, 240, 0.1)' || JSON.stringify({bg, hover: b.matches(':hover'),
    animations: b.getAnimations().map((a) => a.playState + '@' + a.currentTime),
    clock: document.timeline.currentTime, visibility: document.visibilityState}); })()"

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
soon ab tab t1 >/dev/null
act click "[data-case='102'] .himind-save-button"
state_is 102 saved
soon ab tab t2 >/dev/null
ab wait --fn "$(button 102)?.dataset.state === 'saved'" >/dev/null
print -r -- "✓ 一个标签页存好，另一个标签页同一条立刻变蓝勾"
ab tab close >/dev/null
soon ab tab t1 >/dev/null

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
check "推特把卡片换成别的推文后，按钮跟着换成新编号，旧按钮不残留" "$(button 201).dataset.himindId === '201' \
  && document.querySelectorAll(\"[data-case='201'] .himind-save-button\").length === 1"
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
ab eval "(() => { const b = $(button 500); window.__himindSpin = null;
  new MutationObserver((_, watcher) => {
    if (b.dataset.state !== 'loading') return;
    window.__himindSpin = getComputedStyle(b.querySelector('svg')).animationName; watcher.disconnect();
  }).observe(b, { attributes: true, attributeFilter: ['data-state'] }); })()" >/dev/null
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
check "himind 没开：红感叹号，提示带一个点得到的「打开 himind」，提示别处照样点得穿（防：只说连不上，用户不知道怎么办；整条提示挡住底下的推文）" "(() => {
  const b = document.querySelector('#himind-toast button');
  return b?.textContent === '打开 himind' && getComputedStyle(b).pointerEvents === 'auto'
    && getComputedStyle(document.getElementById('himind-toast')).pointerEvents === 'none'; })()"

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
