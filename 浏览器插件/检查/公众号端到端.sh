# 插件检查的公众号那一段（跑检查.sh 最后 source 进来，用它的浏览器、后台和 check、act、toast_has、saved_on_backend 这些小函数）。
# 公众号文章页（公众号这条线第 02 张）：插件在标题下面那一行的最后放保存按钮，这里真点（推特那一段最后把后台停了，这里再开）。
# 插件读页面的几个脚本另外直接装进页面，在真浏览器里读一遍、核对读出来的（正文要靠浏览器整理成 XHTML，单元测试里查不了）。
# 页面只许从本机拿图，假数据里的微信地址不真去连。
node "$here/仿公众号页面.mjs" "$wechat_port" >"$work/wechat-page.log" 2>&1 &
wechat_pid=$!
wait_url "http://127.0.0.1:$wechat_port/s/NoBody" 仿公众号页面 "$work/wechat-page.log"
start_backend
wechat_key="MzkxMjM0NTY3OA==_2247480001_1"
wechat_button="#meta_content > .himind-save-button"
# 打开仿公众号页面的一页，装上 公众号页面检查.js 里的检查（一条一个函数，页面里调）
wechat_open() {
  ab open "http://127.0.0.1:$wechat_port$1" >/dev/null
  ab wait --fn "document.readyState === 'complete' && !!globalThis.HimindWechatPage" >/dev/null
  ab eval --stdin <"$here/公众号页面检查.js" >/dev/null
}
wechat_state() {
  local now="document.querySelector('$wechat_button')?.dataset.state"
  ab wait --fn "$now === '$1'" >/dev/null && return
  print -r -- "✗ 公众号的按钮等 $1 超时，实际：$(ab eval "$now + ' / ' + document.getElementById('himind-toast')?.textContent")"
  return 1
}
wechat_open /s/Redesign
wechat_state default
check "公众号（微信新版排法）：按钮是标题下面那一行的最后一项，图标离时间的字 12px（和各项之间一样）、和字的中线对齐，这一行不变高（防：只对老排法）" \
  "HimindWechatChecks.placed()"
# 打开的地址带着微信电脑版「在浏览器打开」那样的登录凭据：交给 himind 的不能带
wechat_open "/s/FakeShortLink01?scene=1&key=SECRET&pass_ticket=SECRET&uin=SECRET"
wechat_state default
if [[ -z $real ]]; then  # 假后台记下问的时候带的地址（按钮放好约 0.2 秒后才问，等它最多 5 秒）
  checked_page="http://127.0.0.1:$wechat_port/s/FakeShortLink01"
  for _ in {1..50}; do
    checked=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))[-1])' "$data_dir/checked_pages.json" 2>&1 || true)
    [[ $checked == "$checked_page" ]] && break
    sleep 0.1
  done
  [[ $checked == "$checked_page" ]] || { print -r -- "✗ 问存过没有时带的这一页的地址不对：$checked"; exit 1; }
  print -r -- "✓ 公众号：问「存过没有」时带上这一页的地址、登录凭据剥掉（防：手机发来的名单划不掉；凭据交给 himind）"
fi
placed_note="公众号：保存按钮是标题下面那一行（原创 · 署名 · 公众号名 · 时间）的最后一项，图标离时间的字 10px（和各项之间一样）、和字的中线对齐，"
placed_note+="这一行不变高（防：按钮挤到别处、和字高低不齐、把这一行撑开；2026-12-05 用户在小样里定的位置）"
check "$placed_note" "HimindWechatChecks.placed()"
# 微信自己的脚本晚一点往这一行里加项：按钮挪回最后（页面里替微信加一项，看完拿掉，后面量的、存的不受它影响）
ab eval "(() => { const late = document.createElement('span'); late.id = 'late_item'; late.className = 'rich_media_meta rich_media_meta_text';
  late.textContent = '晚到的一项'; document.getElementById('meta_content').append(late); return true; })()" >/dev/null
expect "公众号：微信的脚本晚一点往那一行里加了一项，按钮还是最后一项（防：按钮被挤到中间）" \
  "document.getElementById('meta_content').lastElementChild?.classList.contains('himind-save-button')"
ab eval "document.getElementById('late_item').remove(); true" >/dev/null
act hover "$wechat_button"
ab wait --fn "document.getElementById('himind-tooltip')?.style.visibility === 'visible'" >/dev/null
check "公众号：悬停说明「保存到 himind」（防：悬停说明框挂不上、被微信的样式盖掉）" "document.getElementById('himind-tooltip').textContent === '保存到 himind'"
sleep 0.5  # 页面自己的图（被安全规则拦下的）都记完了再数
ab eval "window.__seen = window.__blocked.length; window.__page = HimindWechatPage.readDocument(document, location.href); true" >/dev/null
sleep 0.5
quiet="window.__seen > 0 && window.__blocked.length === window.__seen"
check "公众号：整理正文时不向微信要图（防：用户还没滚到的图被插件全下一遍）" \
  "$quiet ? true : JSON.stringify({ seen: window.__seen, after: window.__blocked.slice(window.__seen) })"
wechat_read="HimindWechatArticle.fromPage(window.__page)"
# 读出来的那一包逐条核对（公众号页面检查.js，打开这一页时装上了）；这里给每条起说明（分几段写，接起来就是一句）
wechat_check() {
  local name=$1
  shift
  check "${(j::)@}" "HimindWechatChecks.$name($wechat_read, window.__page)"
}
wechat_check fields "公众号：标题、公众号名、署名、摘要、短链接、封面、头像、原创标从页面读到，前后空白去掉、http 换成 https；登录凭据不交出去" \
  "（防：交给 himind 的缺东西、存成两份，凭据存进资料库）"
wechat_check xhtml "公众号整页：整理成浏览器写的 XHTML，照 XML 读得通；Word 粘来的标签、乱写的属性名、控制字符去掉，字留着；不换行空格是字不是记号" \
  "（防：后台照 XML 读不懂整篇拒收）"
wechat_check images "公众号正文：懒加载的图换成真实地址，http 的图换成 https，懒加载的背景写进样式，背景图、SVG 里的图都在；正文字里写的地址不改" \
  "（防：内容.md 丢图、原文被改）"
wechat_check clean "公众号正文：去掉藏正文的样式、夹带的脚本、点击事件，网页本身原样不动" \
  "（防：存下来的正文看不见、带着能运行的东西；整理时把用户正看的网页改坏）"
wechat_check outer "公众号整页：只剥外层——标题、作者那一行、正文和套着它们的那几层原样在（id、class 都在），底栏、二维码、小说卡片、弹窗剥掉；" \
  "head 只留样式，样式表地址写全，样式里的 > 照字存；插件自己加的按钮、悬停说明、样式不进原版" \
  "（防：外层跟着存进来；外面那几层丢了，微信的样式套不上；样式表在 himind 里找不到；himind 里的原版多出一个保存按钮）"
wechat_check widgets "公众号整页：卡片的隐藏层照浏览器认得的写法一起存（自己的样式、套着的一层都在，省掉协议的图补成 https）；" \
  "微信的小部件记下存的时候多宽；视频播放器的封面图换成 https，外部框去掉（防：视频号、商品卡片存下来是空的；himind 里地方窄了没法照比例缩）"
act click "$wechat_button"
wechat_state saved
toast_has "已保存「虚构公众号」的文章"
saved_on_backend "$wechat_key" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))[sys.argv[2]]
assert saved["source"] == "wechat" and saved["action"] == "save" and saved["root"]["id"] == sys.argv[2], ("防：按钮问存没存和存的时候编号对不上", saved["root"])
assert saved["raw"]["title"] == "虚构的公众号文章" and saved["raw"]["account"]["name"] == "虚构公众号", ("防：交上去的是别的、缺东西", saved["raw"]["title"])
assert "SECRET" not in json.dumps(saved, ensure_ascii=False), "微信电脑版带过来的登录凭据交给了 himind"
PY
print -r -- "✓ 公众号：点保存，转圈变蓝勾，提示带公众号名；${backend_name}收到这一篇（编号、标题、公众号都对，登录凭据没带）"
if [[ -n $real ]]; then
  # 真浏览器里真点存下的：浏览器写的 XHTML 后台照 XML 读得通，内容.md 正文、图都在
  python3 - "$library" <<'PY'
import sys
from pathlib import Path
folders = list(Path(sys.argv[1]).glob("收藏/公众号/@虚构公众号/*/"))
assert len(folders) == 1, folders
text = (folders[0] / "内容.md").read_text(encoding="utf-8")
for line in ["# 虚构的公众号文章", "第一段讲**重点**。", "![](https://mmbiz.qpic.cn/fake/body-1.jpg)", "![](https://mmbiz.qpic.cn/fake/body-2.jpg)",
             "![](https://mmbiz.qpic.cn/fake/bg-lazy.png)", "![](https://mmbiz.qpic.cn/fake/bg.png)", "![](https://mmbiz.qpic.cn/fake/svg.png)",
             "### 小标题", "第二段有[链接](https://example.com/more) 和不换行空格。",
             "Word 粘来的一段，夹着退格的字，提到 http://mmbiz.qpic.cn/text 这个地址。"]:
    assert line in text, (line, text)
assert "injected" not in text and "alert" not in text, text
assert "重播" not in text and "已关注" not in text, ("视频播放器里藏着的按钮字进了 内容.md（公众号这条线第 14 张）", text)
assert "SECRET" not in (folders[0] / ".原始数据.json").read_text(encoding="utf-8"), "登录凭据存进了原始数据"
# 原版（公众号这条线第 03 张，整页留下、只剥外层）：标题、作者那一行、正文和套着它们的那几层原样在，外层没进来；
# 卡片的隐藏层、小部件的宽度、视频封面都在；正文的图都在；脚本、点击事件、外部框、登录凭据都没进来，换行没写成两次；
# 不是微信放样式的网站的样式表（检查页自己的）不认，页面自己的样式照字留着
page = (folders[0] / "原版.html").read_text(encoding="utf-8")
for part in ['<h1 class="rich_media_title" id="activity-name">', 'id="meta_content"', '<div id="page-content" class="rich_media_area_primary">',
             '<template shadowrootmode="open"><style>.card > span { color: rgb(1, 2, 3); }</style>', '<b class="inner">套着的一层</b>',
             'data-himind-width="300"', 'poster="https://mmbiz.qpic.cn/fake/poster.jpg"', "#js_content p > span { letter-spacing: 1px; }"]:
    assert part in page, (part, page)
for name in ["body-1.jpg", "body-2.jpg", "bg-lazy.png", "bg.png", "svg.png"]:
    assert f"https://mmbiz.qpic.cn/fake/{name}" in page, (name, page)
for bad in ["<script", "onclick", "injected", "SECRET", "</br>", "</img>", "<iframe", "外层：", "wx.css", "himind-title", 'class="himind-', 'id="himind-']:
    assert bad not in page, (bad, page)
assert "Word 粘来的一段，夹着退格的字" in page, page
PY
  print -r -- "✓ 真后台收下真浏览器读的公众号文章：照 XML 读得通，内容.md 里正文、每张图都在；原版.html 是剥掉外层的整页，卡片隐藏层、小部件宽度、图都在；播放器里藏着的按钮字、夹带的脚本没进 内容.md，登录凭据没存"
fi
wechat_open /s/FakeShortLink01
wechat_state saved
print -r -- "✓ 公众号：存过的再打开，按钮一出来就是蓝勾（打开时问过 himind）"
act click "$wechat_button"
toast_has "已重新抓取这篇文章"
wechat_state saved
saved_on_backend "$wechat_key" <<'PY'
import json, sys
assert json.load(open(sys.argv[1]))[sys.argv[2]]["action"] == "refresh", "防：蓝勾再点又当成新存一份"
PY
print -r -- "✓ 公众号：蓝勾再点是重新抓取，${backend_name}收到的是重新抓取，还是那一篇"
check "公众号：提示条还在的时候再点保存，原版里也没有提示条（防：存好的提示还没消失就点重新抓取，提示条跟着进了原版）" \
  "HimindWechatChecks.toastGone(HimindWechatArticle.fromPage(HimindWechatPage.readDocument(document, location.href)))"
wechat_open /s/NoBody
wechat_state saved
act click "$wechat_button"
toast_has "没找到文章正文"
check "公众号：页面上没有正文区的点了不发，说没找到正文，蓝勾不变（防：存一篇空文章，或者把存好的那篇标成失败）" \
  "document.querySelector('$wechat_button').dataset.state === 'saved'"
# 不是文章的页、付费文章（第 07 张）：照开源项目存下的真页面的结构仿的，在真浏览器里读一遍，核对插件说的话
wechat_said="HimindWechatArticle.fromPage(HimindWechatPage.readDocument(document, location.href))"
wechat_open /s/Deleted
check "公众号：没有标题下面那一行的页（被删的文章）不放保存按钮（防：按钮挂到页面别处、点了只能说存不了）" "!document.querySelector('.himind-save-button')"
check "公众号：被删的文章不发，照微信的原话说（防：说「请刷新页面后重试」，让人白刷新）" \
  "$wechat_said.problem === HimindWechatArticle.TEXT.notArticle + '，微信提示「该内容已被发布者删除」' || $wechat_said.problem"
wechat_open /s/Violation
check "公众号：因违规看不了的不发，只抄微信的标题那一句（防：把下面的规则说明也塞进提示）" \
  "$wechat_said.problem === HimindWechatArticle.TEXT.notArticle + '，微信提示「此内容因违规无法查看」' || $wechat_said.problem"
wechat_open /s/Unavailable
check "公众号：暂时看不了的（另一种排法）不发，照微信的原话说" \
  "$wechat_said.problem === HimindWechatArticle.TEXT.notArticle + '，微信提示「该内容暂时无法查看」' || $wechat_said.problem"
wechat_open "/mp/wappoc_appmsgcaptcha?poc_token=fake&target_url=x"
check "公众号：验证页不发、不绕，请用户先在页面上验证（防：说「不是文章」，用户不知道验证以后就能存）" \
  "$wechat_said.problem === HimindWechatArticle.TEXT.verify || $wechat_said.problem"
wechat_open /s/Paid
check "公众号：没买的付费文章照常读出来，标明只存了试读部分（防：只存了一截却当成全文）" \
  "$wechat_said.raw?.trial === true || JSON.stringify($wechat_said.problem ?? $wechat_said.raw?.trial)"
source "$here/公众号短文.sh"
source "$here/公众号小绿书.sh"
# 自动保存（第 05 张）：himind 设置里「公众号自动保存」开着，打开文章就存；关着只有按钮。每回开一篇没存过的（/s/Auto<消息编号>，算另一篇）。
# 开关：假后台照资料目录里的 auto_save.json，真后台照设置接口拨
auto_save() {
  if [[ -z $real ]]; then print -r -- "{\"wechat\": $1}" >"$data_dir/auto_save.json"; return; fi
  local code=$(curl -s -o "$work/拨开关.txt" -w '%{http_code}' -X PUT -H 'Content-Type: application/json' \
    --data "{\"wechat_auto_save\": $1}" "http://127.0.0.1:$backend_port/v1/settings")
  [[ $code == 200 ]] || { print -r -- "✗ 真后台拨自动保存开关没成（$code）：$(cat "$work/拨开关.txt")"; return 1; }
}
auto_saved() {  # 后台收到的这一篇是「保存」：auto_saved 消息编号
  saved_on_backend "MzkxMjM0NTY3OA==_$1_1" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1])).get(sys.argv[2])
assert saved and saved["action"] == "save" and saved["raw"]["title"] == "虚构的公众号文章", ("防：自动存的没到后台、或当成重新抓取", saved and saved["action"])
PY
}
quiet="!document.getElementById('himind-toast')"  # 这一页一条提示都没出过（提示条第一次提示时才放上页面）
auto_save true
[[ -n $real ]] || start_fake --delay-ms 1500  # 假后台存得慢一点，好看见「正在保存」
wechat_open /s/Auto2247481001
if [[ -z $real ]]; then
  toast_has "正在保存"
  check "公众号自动保存：打开文章不用点就存，存的时候提示「正在保存」、按钮转圈（防：自动存的时候页面上没动静）" \
    "himindSeen.states.includes('loading') || JSON.stringify(himindSeen.states)"
fi
wechat_state saved
toast_has "已保存「虚构公众号」的文章"
auto_saved 2247481001
print -r -- "✓ 公众号自动保存：开着，打开就存进${backend_name}，按钮变蓝勾，提示「已保存「虚构公众号」的文章」"
# 不在检查里点它：点了会把这台电脑上真的 himind 打开（点了打开 himind://open?source=wechat&item=<编号>，单元测试里查）
view_button="(() => { const b = document.querySelector('#himind-toast button');
  return b?.textContent === '在 himind 里看' && getComputedStyle(b).pointerEvents === 'auto'; })()"
check "公众号自动保存：存好的提示带一个点得到的「在 himind 里看」（防：自动存好了，想看还得自己去 himind 里找）" "$view_button"
sleep 4.5
check "公众号自动保存：带按钮的提示 4 秒多以后还在（防：只显示 3.5 秒，鼠标还没挪过去就没了）" \
  "document.getElementById('himind-toast').style.visibility === 'visible' && $view_button"
wechat_open /s/Auto2247481001
wechat_state saved
sleep 1
check "公众号自动保存：同一个标签页刷新，不再存、不出提示，按钮照样是蓝勾（防：刷一下存一遍、提示一遍）" "$quiet"
[[ -n $real ]] || start_fake
ab tab new >/dev/null
wechat_open /s/Auto2247481001
toast_has "此前已保存"
check "公众号自动保存：换个标签页再打开存过的，说「此前已保存」、带「在 himind 里看」，按钮蓝勾（防：存过的再打开当成新存、或重新抓取把 himind 里的覆盖掉）" \
  "document.querySelector('$wechat_button').dataset.state === 'saved' && $view_button"
ab tab close >/dev/null
auto_save false
wechat_open /s/Auto2247481002
wechat_state default
sleep 1
check "公众号自动保存：关着，打开文章不存、不出提示，只有保存按钮（防：关了还自动存）" "$quiet"
saved_on_backend "MzkxMjM0NTY3OA==_2247481002_1" <<'PY'
import json, sys
assert sys.argv[2] not in json.load(open(sys.argv[1])), "关着自动保存，打开的文章进了后台"
PY
auto_save true
wechat_open /s/Auto2247481003
wechat_state saved
auto_saved 2247481003
print -r -- "✓ 公众号自动保存：在 himind 里关了又开，插件跟着又开始自动存（插件每回打开文章都问一次，不只认头一回问到的）"
check "公众号自动保存：存好的提示上是「在 himind 里看」「撤销」两个按钮，照小样的先后（防：少了撤销、或两个按钮排反）" \
  "[...document.querySelectorAll('#himind-toast button')].map((one) => one.textContent).join() === '在 himind 里看,撤销'"
act click "#himind-toast button:last-of-type"
toast_has "已撤销，移到了 himind 的废纸篓"
wechat_state default
saved_on_backend "MzkxMjM0NTY3OA==_2247481003_1" "MzkxMjM0NTY3OA==_2247481001_1" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))
assert saved[sys.argv[2]].get("trashed") is True, "防：点了撤销，这一篇没进废纸篓"
assert not saved[sys.argv[3]].get("trashed"), "防：撤到了别的一篇（先前自动存的那篇也进了废纸篓）"
PY
print -r -- "✓ 公众号自动保存：点提示上的「撤销」，这一篇进了${backend_name}的废纸篓、别的不动，提示「已撤销，移到了 himind 的废纸篓」，按钮变回没存的"
stop_backend
wechat_open /s/Auto2247481004
wechat_state failed
toast_has "无法连接 himind"
# 不在检查里点「打开 himind」：点了会把这台电脑上真的 himind 打开（点了以后等它起来再存，单元测试里查）
check "公众号自动保存：himind 没开照上回问到的（开着）去存，红叹号，提示带「打开 himind」（防：himind 一关自动保存就不灵；连不上不知道怎么办）" \
  "document.querySelector('#himind-toast button')?.textContent === '打开 himind'"
start_backend
ab errors --json | python3 -c 'import json,sys; errors=json.load(sys.stdin)["data"]["errors"]; assert not errors, errors'
print -r -- "✓ 仿公众号页面读的时候没有报错"
