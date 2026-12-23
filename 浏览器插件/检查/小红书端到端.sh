# 插件检查的小红书那一段（小红书这条线第 02 张；跑检查.sh 在公众号那一段后面 source 进来，用它的浏览器、后台和 check、act、toast_has、saved_on_backend 这些小函数）。
# 仿小红书页面上真点：直接打开的笔记页、从发现页点开的那一层（换网址、不重新载入）都放按钮，放在右栏底下那一排的最后、分享后面；
# 点了交给后台的是页面笔记表里这一篇（只带这一篇自己的分享凭证），不向小红书多要东西；换一篇换按钮、关掉那一层按钮跟着没了；视频笔记（第 06 张）一样放、一样存；
# 页面里没有这一篇的数据（被删、要登录、要验证）照放，点了说清原因。对着真后台跑时（跑检查.sh 真后台）再核对 内容.md。
# 自动保存（第 04 张）：himind 设置里「小红书」开着，一点开笔记就存；关着只有按钮；同一个标签页里同一篇只自动存一回。
node "$here/仿小红书页面.mjs" "$xhs_port" >"$work/xhs-page.log" 2>&1 &
xhs_pid=$!
wait_url "http://127.0.0.1:$xhs_port/explore" 仿小红书页面 "$work/xhs-page.log"
xhs_note=6a0000000000000000000001
xhs_second=6a0000000000000000000003
xhs_video=6a0000000000000000000002
xhs_missing=6a0000000000000000000004
xhs_button="#noteContainer .engage-bar .buttons > .himind-save-button"
xhs_now="document.querySelector('$xhs_button')?.dataset.state + ' / ' + document.getElementById('himind-toast')?.textContent"
xhs_state() {
  ab wait --fn "document.querySelector('$xhs_button')?.dataset.state === '$1'" >/dev/null \
    || { print -r -- "✗ 等小红书的按钮变成 $1 超时，实际：$(ab eval "$xhs_now")"; tail -n 8 "$work/backend.log"; return 1; }
}
# 点发现页上的一张卡片（页面自己换网址、盖上那一层），等那一层画好
xhs_card() {
  act click "a.cover[data-note='$1']"
  ab wait --fn "document.querySelector('#noteContainer')?.dataset.note === '$1' && location.pathname === '/explore/$1'" >/dev/null
}
# 按钮和分享图标竖直居中对齐，图标相隔 16px（小红书那排图标之间一样宽），图标右边缘对齐那一排的右边，那一排还是 24px 高（2026-12-16 小样定的）
xhs_aligned="(() => { const row = document.querySelector('#noteContainer .engage-bar .buttons'); const mine = row.lastElementChild;
  if (!mine?.classList.contains('himind-save-button')) return 'not-last';
  const share = row.querySelector('.share-icon').getBoundingClientRect(), icon = mine.querySelector('svg').getBoundingClientRect();
  const box = row.getBoundingClientRect();
  const got = { gap: icon.left - share.right, middle: (icon.top + icon.bottom - share.top - share.bottom) / 2, right: icon.right - box.right,
    height: box.height, size: icon.width };
  const near = (a, b) => Math.abs(a - b) < 0.5;
  return (near(got.gap, 16) && near(got.middle, 0) && near(got.right, 0) && got.height === 24 && got.size === 24) || JSON.stringify(got); })()"

ab open "http://127.0.0.1:$xhs_port/explore/$xhs_note?xsec_token=FAKE-TOKEN" >/dev/null
ab wait --fn "window.xhsReady === true && !!document.querySelector('$xhs_button')" >/dev/null
check "小红书：直接打开的笔记页，按钮在右栏底下那一排的最后、分享后面，只放一个（藏着的那一排不放）" \
  "document.querySelectorAll('.himind-save-button').length === 1 && !document.querySelector('.hidden-copy .himind-save-button')"
check "小红书：按钮和分享图标居中对齐、图标隔 16px，右边对齐那一排，那一排不被撑高（防：歪了、挤了、把那一排撑高）" "$xhs_aligned"
act hover "$xhs_button"
ab wait --fn "document.getElementById('himind-tooltip')?.style.visibility === 'visible'" >/dev/null
check "小红书：悬停说明「保存到 himind」" "document.getElementById('himind-tooltip').textContent === '保存到 himind'"
act click "$xhs_button"
xhs_state saved
toast_has "已保存「虚构的博主」的笔记"
saved_on_backend "$xhs_note" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))[sys.argv[2]]
assert saved["source"] == "xhs" and saved["action"] == "save" and saved["root"]["id"] == sys.argv[2], ("防：按钮问存没存和存的时候编号对不上", saved["root"])
note = saved["raw"]["note"]
assert note["noteId"] == sys.argv[2] and note["title"] == "虚构的海边日落" and len(note["imageList"]) == 2, ("防：交上去的是别的、缺东西", note.get("title"))
assert [c["id"] for c in saved["raw"]["comments"]] == ["c1", "c3"] and saved["raw"]["comments"][0]["subComments"][0]["id"] == "c2", "防：评论、回复没跟着交"
text = json.dumps(saved, ensure_ascii=False)
assert note.get("xsecToken") == "note-token", "防：这一篇的分享凭证没交，原文链接打开要扫码"
assert "secret-token" not in text and "FAKE-TOKEN" not in text, "作者、评论人的分享凭证或地址里的凭证交给了 himind"
PY
print -r -- "✓ 小红书：点保存，转圈变蓝勾，提示带作者名；${backend_name}收到这一篇（编号、标题、图、评论连回复都对，只带这一篇自己的分享凭证）"
check "小红书：存的时候没向小红书要任何东西（防：插件替用户去取图、取别的页面）" "window.__blocked.length === 0 || JSON.stringify(window.__blocked)"

# 从发现页点开的那一层：换网址、不重新载入
ab open "http://127.0.0.1:$xhs_port/explore" >/dev/null
ab wait --fn "window.xhsReady === true" >/dev/null
check "小红书：发现页上没有按钮（防：卡片墙上也放）" "!document.querySelector('.himind-save-button')"
xhs_card "$xhs_second"
ab wait --fn "document.querySelector('$xhs_button')?.dataset.himindId === '$xhs_second'" >/dev/null
check "小红书：点开的那一层也有按钮，是这一篇的、还没存（防：换了网址插件没跟上）" \
  "document.querySelector('$xhs_button')?.dataset.state === 'default' && document.querySelectorAll('.himind-save-button').length === 1"
act click ".close-circle"
ab wait --fn "!document.querySelector('#noteContainer')" >/dev/null
check "小红书：关掉那一层，按钮跟着没了" "!document.querySelector('.himind-save-button')"
xhs_card "$xhs_video"
ab wait --fn "document.querySelector('$xhs_button')?.dataset.himindId === '$xhs_video'" >/dev/null
act click "$xhs_button"
xhs_state saved
saved_on_backend "$xhs_video" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1])).get(sys.argv[2])
assert saved and saved["raw"]["note"]["type"] == "video", "防：视频笔记没存上"
assert saved["raw"]["note"]["video"]["media"]["stream"]["EF5"], "防：视频那一块没交给后台"
PY
print -r -- "✓ 小红书：视频笔记也放按钮，点了存进${backend_name}，视频那一块原样交过去（第 06 张）"
act click ".close-circle"
xhs_card "$xhs_missing"
ab wait --fn "!!document.querySelector('$xhs_button')" >/dev/null
act click "$xhs_button"
toast_has "没有读到这篇笔记"
print -r -- "✓ 小红书：页面里没有这一篇的数据（被删、要登录、要验证）照放按钮，点了说清原因、不存"
act click ".close-circle"
xhs_card "$xhs_note"
xhs_state saved
print -r -- "✓ 小红书：存过的那一篇再点开，按钮直接是蓝勾（问过 himind）"
act click "$xhs_button"
toast_has "已重新抓取这篇笔记"
saved_on_backend "$xhs_note" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))
assert saved[sys.argv[2]]["action"] == "refresh", "防：存过的再点没走重新抓取"
assert "6a0000000000000000000004" not in saved, "防：没读到的也存了"
PY
print -r -- "✓ 小红书：存过的再点是重新抓取，提示「已重新抓取这篇笔记」；没读到的没存"
if [[ -n $real ]]; then
  python3 - "$library" <<'PY'
import sys
from pathlib import Path
texts = {f: (f / "内容.md").read_text(encoding="utf-8") for f in Path(sys.argv[1]).glob("收藏/小红书/@虚构的博主/*/")}
assert len(texts) == 2, list(texts)
text = next(t for t in texts.values() if "# 虚构的海边日落" in t)
for line in ["来源: 小红书", "# 虚构的海边日落", "周末去海边拍日落。", "\\#海边日落",
             "![](https://sns-img-qc.xhscdn.com/notes_pre_post/1040g0000000000000000001?imageView2/2/w/1920/format/jpg)", "## 评论", "  - **虚构的博主（作者）** · "]:
    assert line in text, (line, text)
clip = next(t for t in texts.values() if "# 虚构的视频笔记" in t)
# 新资料库「下载媒体」关着，只记地址：封面写转 JPG 的地址（XhsImageLink），视频写不带签名的那一档（720p 里小的那个，HEVC）
for line in ["![视频封面](https://sns-img-qc.xhscdn.com/notes_pre_post/1040g0000000000000000009?imageView2/2/w/1920/format/jpg)",
             "![视频](https://sns-bak-v1.xhscdn.com/stream/fake/hevc-720.mp4)"]:
    assert line in clip, (line, clip)
PY
  print -r -- "✓ 小红书：真后台存下的 内容.md 有标题、正文、原图转 JPG 的地址、评论，作者回的标出来；视频笔记写封面和挑的那一档视频"
fi

# 自动保存（第 04 张）。开关：假后台照资料目录里的 auto_save.json，真后台照设置接口拨
xhs_auto_save() {
  if [[ -z $real ]]; then print -r -- "{\"xhs\": $1}" >"$data_dir/auto_save.json"; return; fi
  local code=$(curl -s -o "$work/拨开关.txt" -w '%{http_code}' -X PUT -H 'Content-Type: application/json' \
    --data "{\"xhs_auto_save\": $1}" "http://127.0.0.1:$backend_port/v1/settings")
  [[ $code == 200 ]] || { print -r -- "✗ 真后台拨小红书自动保存没成（$code）：$(cat "$work/拨开关.txt")"; return 1; }
}
xhs_quiet="!document.getElementById('himind-toast')"  # 这一页一条提示都没出过
ab open "http://127.0.0.1:$xhs_port/explore/$xhs_second" >/dev/null
ab wait --fn "window.xhsReady === true && !!document.querySelector('$xhs_button')" >/dev/null
sleep 1  # 给插件问开关的时间：这里要的是不存
check "小红书自动保存：关着（默认），打开笔记不存、不出提示，只有按钮（防：一装上插件就把看过的笔记全存进来）" \
  "document.querySelector('$xhs_button')?.dataset.state === 'default' && $xhs_quiet"
xhs_auto_save true
ab open "http://127.0.0.1:$xhs_port/explore/$xhs_second" >/dev/null
xhs_state saved
toast_has "已保存「虚构的博主」的笔记"
saved_on_backend "$xhs_second" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1])).get(sys.argv[2])
assert saved and saved["action"] == "save" and saved["raw"]["note"]["title"] == "虚构的第二篇", ("防：自动存的没到后台、或当成重新抓取", saved and saved["action"])
PY
print -r -- "✓ 小红书自动保存：开着，打开笔记不用点就存进${backend_name}，按钮变蓝勾，提示「已保存「虚构的博主」的笔记」"
check "小红书自动保存：存好的提示上是「在 himind 里看」「撤销」两个按钮（防：自动存了想撤没处撤）" \
  "[...document.querySelectorAll('#himind-toast button')].map((one) => one.textContent).join() === '在 himind 里看,撤销'"
act click "#himind-toast button:last-of-type"
toast_has "已撤销，移到了 himind 的废纸篓"
xhs_state default
saved_on_backend "$xhs_second" "$xhs_note" <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))
assert saved[sys.argv[2]].get("trashed") is True, "防：点了撤销，这一篇没进废纸篓"
assert not saved[sys.argv[3]].get("trashed"), "防：撤到了别的一篇"
PY
print -r -- "✓ 小红书自动保存：点提示上的「撤销」，这一篇进了${backend_name}的废纸篓，按钮变回没存的"
ab open "http://127.0.0.1:$xhs_port/explore" >/dev/null
ab wait --fn "window.xhsReady === true" >/dev/null
xhs_card "$xhs_second"
act click ".close-circle"
xhs_card "$xhs_second"
sleep 1
check "小红书自动保存：同一个标签页里再点开、来回开关那一层，不再存、不出提示，撤了的还是没存（防：每点开一次存一遍；撤了又自己存回来）" \
  "$xhs_quiet && document.querySelector('$xhs_button')?.dataset.state === 'default'"
act click ".close-circle"
xhs_card "$xhs_note"
toast_has "此前已保存"
xhs_state saved
saved_on_backend "$xhs_note" <<'PY'
import json, sys
assert json.load(open(sys.argv[1]))[sys.argv[2]]["action"] == "refresh", "防：自动保存把存过的那一篇当新的又交了一遍、盖掉 himind 里的"
PY
print -r -- "✓ 小红书自动保存：从发现页点开存过的那一篇，说「此前已保存」，不重新交"
xhs_auto_save false
ab errors --json | python3 -c 'import json,sys; errors=json.load(sys.stdin)["data"]["errors"]; assert not errors, errors'
print -r -- "✓ 仿小红书页面上没有报错"
