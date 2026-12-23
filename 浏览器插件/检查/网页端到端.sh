# 普通网页（网页这条线第 02 张）：由 跑检查.sh 引进来，用它的浏览器、后台和核对的几个小函数。
# 小圆钮装在关着的一层里，网页和检查都看不进去；检查用的插件副本把那一层改成看得进去的（跑检查.sh 造副本那一段），别的和正式的一样。
web_base="http://127.0.0.1:$web_port"
web_root="document.querySelector('himind-dot').shadowRoot"
web_button="$web_root.querySelector('.himind-save-button')"
web_key="127.0.0.1:$web_port"
node "$here/仿网页.mjs" "$web_port" >"$work/web.log" 2>&1 &
web_pid=$!
wait_url "$web_base/post" "仿网页" "$work/web.log"
# 点小圆钮的正中（它在隔开的那一层里，按选择器点不到）
web_click() {
  local at n
  # 鼠标真停在它上面了再按：刚打开的网页，底下是别家的框时，头一下会落进框里，按了没反应（2026-12-23）。来回挪 1 像素，挪动了才重新算停在谁上面
  for n in {1..50}; do
    at=$(ab eval "((r) => Math.round(r.left + r.width / 2 + $(( n % 2 ))) + ' ' + Math.round(r.top + r.height / 2))($web_button.getBoundingClientRect())")
    at=${at//\"/}
    ab mouse move ${=at} >/dev/null
    [[ $(ab eval "$web_button.matches(':hover')") != true ]] || break
    sleep 0.1
  done
  ab mouse down >/dev/null
  ab mouse up >/dev/null
}
web_text="($web_root.getElementById('himind-toast')?.textContent || '')"
web_state() {
  ab wait --fn "$web_button?.dataset.state === '$1'" >/dev/null && return
  print -r -- "✗ 小圆钮没变成 $1：$(ab eval "$web_button?.dataset.state + ' ' + $web_text")"
  return 1
}
web_toast() {
  ab wait --fn "$web_text.includes('$1')" >/dev/null && return
  print -r -- "✗ 提示不是「$1」：$(ab eval "$web_text")"
  return 1
}

ab open "$web_base/post?utm_source=mail#why" >/dev/null
ab wait --fn "!!$web_button" >/dev/null
check "网页：右下角一颗小圆钮，40 的白圆、离右边 20、离底 132，图标 24；网页自己霸道的样式改不到它（防：网页把所有按钮改宽改粉，它跟着变）" \
  "(() => { const b = $web_button, r = b.getBoundingClientRect(), s = getComputedStyle(b), i = b.querySelector('svg').getBoundingClientRect();
    const got = { size: [r.width, r.height], right: document.documentElement.clientWidth - r.right, bottom: innerHeight - r.bottom, icon: i.width,
      fill: s.backgroundColor, border: s.borderTopWidth, spacing: s.letterSpacing, opacity: getComputedStyle(document.querySelector('himind-dot')).opacity };
    const want = { size: [40, 40], right: 20, bottom: 132, icon: 24, fill: 'rgb(255, 255, 255)', border: '0px', spacing: 'normal', opacity: '1' };
    return JSON.stringify(got) === JSON.stringify(want) || JSON.stringify(got); })()"
check "网页：只多了自己那一个标签，没往网页里加样式、没读正文（防：取正文的那一份平时就在网页里）" \
  "document.querySelectorAll('himind-dot').length === 1 && !document.querySelector('[id^=himind-], [class^=himind-]') && window.changes === 0"
web_click
web_state saved
web_toast "已保存「编的博客」的网页"
if [[ -n $real ]]; then  # 假后台不回这一条的编号，出不来这颗
  check "网页：存好了提示里带「在 himind 里看」" \
    "[...$web_root.querySelectorAll('.himind-toast-action')].map((one) => one.textContent).join() === '在 himind 里看'"
fi
check "网页：取正文没改动用户正看的网页，也没点到网页自己的按钮" "window.changes === 0 && !window.siteClicks"
saved_on_backend "$web_key" <<'PY'
import json, sys
saved, site = json.load(open(sys.argv[1])), sys.argv[2]
assert list(key for key in saved if key.startswith(site)) == [site + "/post"], list(saved)
one = saved[site + "/post"]
raw = one["raw"]
assert one["source"] == "web" and one["root"].get("kind", "article") == "article" and raw["url"] == f"http://{site}/post", one["root"]
assert raw["title"] == "编的一篇：笔记写短一点" and raw["site"] == "编的博客" and raw["author"] == "张三", raw
assert raw["published"] == 1797336000 and raw["description"] == "一句话说说为什么要写短" and raw["recognized"] is True, raw
assert raw["icon"] == f"http://{site}/touch.png" and raw["cover"] == f"http://{site}/cover.png", raw
body = raw["content"]
assert f'src="http://{site}/photo.png"' in body and f'href="http://{site}/more"' in body and "找得到" in body and "最后一段" in body, body
assert "笔记写短一点" not in body and "smile.png" not in body, body
assert not any(word in body for word in ("推荐阅读", "页脚", "关于这个网站", "回到顶部", "HIMIND", "data:image")), body
PY
print -r -- "✓ ${backend_name}收到一篇网页：标题去掉了后面的网站名，正文里不再重复；还没滚到的图是真地址、小表情不要；「如下：」后面的短列表在（防：取正文的那一份把它们当没用的丢了）；导航、推荐、页脚没进来，网址去掉了跟踪的尾巴"

# 原版（网页这条线第 03 张）：蓝勾出来的时候整页打包已经交到了。真后台看拆出来的那一份，假后台看收到的那个包
if [[ -n $real ]]; then
  python3 - "$library" <<'PY'
import sys
from pathlib import Path
page = next(Path(sys.argv[1]).glob("收藏/网页/*/*/原版.html"))
text, parts = page.read_text(encoding="utf-8"), [one.name for one in (page.parent / "原版").iterdir()]
assert "笔记写短一点" in text and "推荐阅读" in text and 'data-himind-original="' in text, text[:600]
assert "himind-dot" not in text and "himind-save" not in text and "<script" not in text and "onclick" not in text, text
assert any(name.endswith(".css") for name in parts), parts
PY
  print -r -- "✓ 真后台存下了原版：整页都在（推荐、页脚也在），样式拆成了文件；小圆钮、脚本不在里面"
else
  python3 - "$data_dir" <<'PY'
import json, sys
from pathlib import Path
folder = Path(sys.argv[1])
[query] = json.loads((folder / "pages.json").read_text())
assert query["item"].isdigit() and int(query["width"]) > 300 and int(query["height"]) > 300, query
assert b"Snapshot-Content-Location: http://127.0.0.1" in (folder / "page.mhtml").read_bytes()
PY
  print -r -- "✓ 存好正文以后接着交了原版：Chrome 的整页打包，带着收件回的编号、网页当时多宽多高"
fi

ab open "$web_base/post#other" >/dev/null
web_state saved
print -r -- "✓ 再打开存过的网页，小圆钮就是蓝勾（带着别的锚点也认得）"
web_click
web_toast "已重新抓取此网页"

ab eval "document.getElementById('next').click()" >/dev/null
web_state default
web_click
web_state saved
saved_on_backend "$web_key" <<'PY'
import json, sys
saved, site = json.load(open(sys.argv[1])), sys.argv[2]
assert saved[site + "/next"]["raw"]["title"] == "下一篇", saved[site + "/next"]["raw"]["title"]
PY
print -r -- "✓ 站内跳转不刷新页面：小圆钮跟着换成新那一篇的，存下的是新那一篇"

ab open "$web_base/board" >/dev/null
ab wait --fn "!!$web_button" >/dev/null
web_click
web_state saved
saved_on_backend "$web_key" <<'PY'
import json, sys
raw = json.load(open(sys.argv[1]))[sys.argv[2] + "/board"]["raw"]
assert raw["recognized"] is False and "已完成 12" in raw["content"] and raw["title"] == "今天的看板", raw
PY
print -r -- "✓ 没有正文的看板：照存，存的是整页看得见的字，注明没认出正文"

# 会动的网页（网页这条线第 09 张）：动的是框里那一页，取的是它的源代码。真后台还在看不见的窗口里断网试放，放得动才留下
ab open "$web_base/framed" >/dev/null
ab wait --fn "!!$web_button" >/dev/null
web_asked=$(curl -fsS "$web_base/asked")
web_click
web_state saved
if [[ -n $real && -z $apple ]]; then
  print -r -- "· 这台机器没有苹果的网页引擎：真后台断网试放、照原版拍封面这两步不查，Mac 上查（全链路「会动的网页」、HiddenPageTests、WebCoverShotTests）"
else
python3 - "$([[ -n $real ]] && print -r -- "$library" || print -r -- "$data_dir/live.json")" "$web_port" <<'PY'
import json, sys, time
from pathlib import Path
place, port = Path(sys.argv[1]), sys.argv[2]
def found():
    if place.suffix == ".json":
        return json.loads(place.read_text()) if place.exists() else None
    return next((json.loads(one.read_text()) for one in place.glob("收藏/网页/*/*/源代码/目录.json")), None)
for _ in range(120):
    if head := found():
        break
    time.sleep(0.5)
assert head, "一分钟了，会动的网页的源代码还没留下"
files = [one.get("url", one.get("place", "")).removeprefix("http://") for one in head["files"]]
home = f"localhost:{port}"
assert head["at"].removeprefix("http://") == home + "/inside" and files[0] == home + "/inside" and head["words"] > 100, head
assert home + "/move.js" in files and home + "/steps.json" in files, files
assert not [one for one in files if "/api/" in one or "127.0.0.1" in one], files
PY
fi
[[ $(curl -fsS "$web_base/asked") == "$web_asked" ]] || { print -r -- "✗ 网页向网站要数据的那个接口，保存时又替用户请求了一回"; exit 1; }
[[ -n $real && -z $apple ]] || \
  print -r -- "✓ 会动的网页：框里那一页的源代码、脚本、数据文件交到了，向网站要数据的接口没有重新请求$([[ -n $real ]] && print -r -- "；${backend_name}断网试放，会动，留下了")"

for framed in framed ad; do
  ab open "$web_base/$framed" >/dev/null
  ab wait --fn "!!$web_button" >/dev/null
  web_click
  web_state saved
done
saved_on_backend "$web_key" <<'PY'
import json, sys
saved, site = json.load(open(sys.argv[1])), sys.argv[2]
raw, ad = saved[site + "/framed"]["raw"], saved[site + "/ad"]["raw"]
assert raw["title"] == "编的示意图" and raw["site"] == "" and raw["description"] == "", raw
assert "框里第一段" in raw["content"] and "框里第二段" in raw["content"] and "未经核实" not in raw["content"] and raw["recognized"] is True, raw
assert "frame" not in raw and raw["cover"] == "", raw
assert "未经核实" in ad["content"] and "框里第一段" not in ad["content"], ad
PY
print -r -- "✓ 内容在另一个来源的框里：正文读框里的；分享用的标题、简介、封面全站一个样的不用，标题照标签页上的；自称广告的框不读"
if [[ -n $real && -n $apple ]]; then
  # 网页没给封面：真后台照存下的原版，在看不见的窗口里拍一张。后台挂主线程的办法改回 dispatchMain()，这里一开窗口它就崩
  # 拍一张一两秒；检查用的后台没优化过，电脑忙时转成 WebP 要几十秒，没画出来的隔 1 分钟再拍：最多等两分钟
  for i in {1..600}; do
    shot=("$library"/收藏/网页/*/*编的示意图*/图片/*.webp(N))
    (( $#shot )) && break
    kill -0 "$backend_pid" 2>/dev/null || break
    sleep 0.2
  done
  (( $#shot )) && kill -0 "$backend_pid" || { print -r -- "✗ 真后台没拍出原版的封面"; cat "$work/backend.log"; return 1; }
  print -r -- "✓ 网页没给封面：真后台照原版拍了一张当封面，拍完还开着（防：一开看不见的窗口后台就崩）"
fi

ab eval "document.querySelector('himind-dot').remove()" >/dev/null
ab wait --fn "!!document.querySelector('himind-dot')" >/dev/null
print -r -- "✓ 网页重画时把小圆钮去掉了，它自己回来"

# 不碍事（网页这条线第 04 张）：让到网站自己的按钮上面、上下拖、右键关掉、在 himind 里恢复
web_spot="$web_root.querySelector('.spot')"
web_bottom="Math.round(innerHeight - $web_button.getBoundingClientRect().bottom)"
web_bottom_is() {
  ab wait --fn "!!$web_button && $web_bottom === $1" >/dev/null && return
  print -r -- "✗ $2：小圆钮离底 $(ab eval "$web_button ? $web_bottom : '没有'")，该是 $1"
  return 1
}
# 小圆钮正中在哪；$1 是往下挪多少（负的是往上）
web_middle() {
  local at
  at=$(ab eval "((r) => Math.round(r.left + r.width / 2) + ' ' + Math.round(r.top + r.height / 2 + ($1)))($web_button.getBoundingClientRect())")
  print -r -- "${at//\"/}"
}
web_drag() {
  local from to
  from=$(web_middle 0) to=$(web_middle "$1")
  ab mouse move ${=from} >/dev/null
  ab mouse down >/dev/null
  ab mouse move ${=$(web_middle "$1 / 2")} >/dev/null
  ab mouse move ${=to} >/dev/null
  ab mouse up >/dev/null
}
# 在 himind 设置里改（真后台走设置那条路，假后台改它那份文件），再回到网页
web_dot_set() {
  if [[ -n $real ]]; then
    curl -fsS -X PUT -H 'Content-Type: application/json' -d "$1" "http://127.0.0.1:$backend_port/v1/settings" >/dev/null
  else
    print -r -- "$2" >"$data_dir/web_dot.json"
  fi
  ab eval "window.dispatchEvent(new Event('focus'))" >/dev/null
}
# 看得见一颗（关掉了的网站整颗都不放进网页）
web_seen="(document.querySelector('himind-dot')?.shadowRoot.querySelector('.himind-save-button')?.getClientRects().length === 1)"
web_gone() {
  ab wait --fn "!$web_seen" >/dev/null && return
  print -r -- "✗ $1：小圆钮还在"
  return 1
}

ab open "$web_base/corner" >/dev/null
web_bottom_is 172 "网站右下角有一列按钮，要让到它们上面"
ab eval "late(176)" >/dev/null
web_bottom_is 228 "后来又冒出来一颗，要再往上让"
print -r -- "✓ 网站自己右下角的按钮不压住：让到它们上面、隔 12；后来才冒出来的也让开"
web_drag -100
web_bottom_is 328 "往上拖 100"
check "拖完松手不当成点击：没存进去，也没有提示" "$web_button.dataset.state === 'default' && $web_text === '' && !$web_spot.hasAttribute('data-dragging')"
ab eval "late(320)" >/dev/null
sleep 0.6
web_bottom_is 328 "用户拖过的，不再自动挪"
ab open "$web_base/corner?again=1" >/dev/null
web_bottom_is 328 "这个网站拖到哪记着，再打开还在那里"
web_drag 2000
web_bottom_is 12 "往下拖出窗口，要整颗留在窗口里"
print -r -- "✓ 按住能上下拖：松手不会存进去；拖过的不再自动挪，这个网站下回打开还在那里；拖不出窗口"

web_drag -300
web_menu() {
  ab mouse move ${=$(web_middle 0)} >/dev/null
  ab mouse down right >/dev/null
  ab mouse up right >/dev/null
  # 按下时小圆钮缩一点、松手 0.22 秒弹回来：等它停稳再量离菜单多远（机器闲的时候检查跑得快，正好量在半路上，多出 1 像素）
  ab wait --fn "!!$web_root.querySelector('.menu') && $web_button.getAnimations({ subtree: true }).every((one) => one.playState !== 'running')" >/dev/null
}
web_menu
check "右键小圆钮：只有一项「在『网站』上不再显示」，在它左边、整个在窗口里；没存进去，网页自己的右键也没动" \
  "(() => { const m = $web_root.querySelector('.menu'), r = m.getBoundingClientRect(), b = $web_button.getBoundingClientRect();
    const got = [m.innerText.trim(), Math.round(b.left - r.right), Math.abs(r.top + r.height / 2 - b.top - b.height / 2) <= 1, r.left > 0, window.menus,
      $web_button.dataset.state];
    return JSON.stringify(got) === JSON.stringify(['在「127.0.0.1」上不再显示', 8, true, true, 0, 'default']) || JSON.stringify(got); })()"
[[ -z ${HIMIND_SHOT:-} ]] || ab screenshot "$HIMIND_SHOT" >/dev/null
ab press Escape >/dev/null
check "按 Esc 菜单收起，小圆钮还在" "!$web_root.querySelector('.menu') && $web_button.getClientRects().length === 1"
web_menu
web_item=$(ab eval "((r) => Math.round(r.left + r.width / 2) + ' ' + Math.round(r.top + r.height / 2))( \
  $web_root.querySelector('.menu button').getBoundingClientRect())")
ab mouse move ${=web_item//\"/} >/dev/null
ab mouse down >/dev/null
ab mouse up >/dev/null
web_gone "点了不再显示"
web_toast "已在「127.0.0.1」上隐藏"
ab open "$web_base/post" >/dev/null
sleep 0.8
web_gone "关掉以后打开这个网站别的网页"
web_dot_set '{"web_dot_restore":"127.0.0.1"}' '{"on":true,"hidden":[]}'
ab wait --fn "$web_seen" >/dev/null
web_state saved
print -r -- "✓ 右键关掉：当场不见，这个网站别的网页也没有；在 himind 里恢复，开着的网页不用刷新就回来，存过的还是蓝勾"
web_dot_set '{"web_dot":false}' '{"on":false,"hidden":[]}'
web_gone "总开关关掉"
web_dot_set '{"web_dot":true}' '{"on":true,"hidden":[]}'
ab wait --fn "$web_seen" >/dev/null
print -r -- "✓ 总开关关掉、打开，开着的网页都当场跟着变"

ab open "$web_base/feed.xml" >/dev/null
sleep 0.5
check "不是网页的（订阅源、图片）没有小圆钮" "!document.querySelector('himind-dot')"
ab errors --json | python3 -c 'import json,sys; errors=json.load(sys.stdin)["data"]["errors"]; assert not errors, errors'
