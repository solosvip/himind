# 全链路检查的一段：普通网页的原版（网页这条线第 02、03 张）。跑检查.sh 拼进来跑（source），接在抖音后面，用它的 ev、check、expect、$work、$agent_port。
# 照插件的两步来：先经本地接口存一篇网页的正文，再把一份整页打包交给 /v1/page（内容是编的，写法照 Chrome 打出来的：一份网页、一份样式表、一张图）。
# 在真窗口里看：侧栏出现「网页」；点开先是原版，框从外框认的 himind://page/<编号>/原版.html 读，样式、图在 原版/ 文件夹里，也经外框向后台要。
# 框是另一个来源，窗口看不到里面，照它说的多高、要多宽看：样式表把正文撑到 2000 高、1500 宽，图高 700，贴屏幕底的那条 60 高挪到最后，合起来正好 2760，
# 哪一样没读到数就对不上。再切到正文、切回来。看完回到 X，后面几段照旧。每个 ✓ 后面写着它防什么问题。
web_url="https://blog.example.com/e2e/page"
web_saved=$(python3 - "$web_url" <<'PY' \
  | curl -s -o $work/存-网页.txt -w '%{http_code}' -X POST -H 'Content-Type: application/json' --data-binary @- "http://127.0.0.1:$agent_port/v1/collect"
import json, sys
url = sys.argv[1]
content = '<div xmlns="http://www.w3.org/1999/xhtml"><p>全链路检查的网页正文。</p></div>'
raw = {"url": url, "title": "全链路检查的网页", "site": "全链路博客", "author": "张三", "description": "全链路检查的简介",
       "content": content, "recognized": True}
print(json.dumps({"version": 2, "source": "web", "action": "save", "page_url": url,
                  "root": {"kind": "article", "id": "blog.example.com/e2e/page", "url": url},
                  "raw": raw, "captured_at": "2026-12-21T01:00:00Z"}, ensure_ascii=False))
PY
)
[[ $web_saved == 200 ]] || { print -r -- "✗ 经本地接口存网页没存上（$web_saved）：$(cat $work/存-网页.txt)"; exit 1; }
web_item=$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["item_id"])' $work/存-网页.txt)
web_saved=$(python3 - "$web_url" <<'PY' \
  | curl -s -o $work/存-原版.txt -w '%{http_code}' -X POST -H 'Origin: chrome-extension://himind-check' \
    -H 'Content-Type: application/octet-stream' --data-binary @- "http://127.0.0.1:$agent_port/v1/page?item=$web_item&width=1440&height=900"
import base64, struct, sys, zlib
url, line = sys.argv[1], "----MultipartBoundary--himindEndToEnd----"

def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

picture = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 20, 700, 8, 2, 0, 0, 0)) \
    + chunk(b"IDAT", zlib.compress((b"\0" + b"\x40\x80\xc0" * 20) * 700)) + chunk(b"IEND", b"")
page = ('<!DOCTYPE html><html><head><meta charset="utf-8"><title>全链路检查的网页</title><link rel="stylesheet" href="cid:css-1@mhtml.blink"></head>'
        '<body><script>document.body.remove()</script><div id="tall">原版的字</div>'
        '<img src="https://img.example.com/tall.png"><div id="bar">本站使用 Cookie</div></body></html>')
css = "body { margin: 0 } #tall { width: 1500px; height: 2000px } img { display: block } #bar { position: fixed; left: 0; right: 0; bottom: 0; height: 60px }"
parts = [("text/html", "<frame-1@mhtml.blink>", url, page.encode()), ("text/css", "<css-1@mhtml.blink>", "", css.encode()),
         ("image/png", None, "https://img.example.com/tall.png", picture)]
out = [f"From: <Saved by Blink>\r\nSnapshot-Content-Location: {url}\r\nMIME-Version: 1.0\r\n"
       f'Content-Type: multipart/related;\r\n\ttype="text/html";\r\n\tboundary="{line}"\r\n\r\n']
for kind, ident, place, data in parts:
    out.append(f"\r\n--{line}\r\nContent-Type: {kind}\r\n" + (f"Content-ID: {ident}\r\n" if ident else "")
               + "Content-Transfer-Encoding: base64\r\n" + (f"Content-Location: {place}\r\n" if place else "") + "\r\n" + base64.encodebytes(data).decode())
sys.stdout.write("".join(out) + f"\r\n--{line}--\r\n")
PY
)
[[ $web_saved == 200 ]] || { print -r -- "✗ 交网页的原版没存上（$web_saved）：$(cat $work/存-原版.txt)"; exit 1; }

expect "存了一篇网页：侧栏「收藏」里出现「网页」（防：正式版里网页还藏着，存进去看不到）" "!!document.querySelector('.sb-nav [data-source=web]')"
# 框里那一段量一步说一句：排成一屏高、两屏高、一屏高（screen），量完说总高（height）。打开之前就记着，
# 头一回打开、切回来没过时都印出来，分得清是停在哪一步没说完，还是说了别的数（待定 228）；画：再要一回画面，一秒里画了没有
ev "window.webSaid = []; addEventListener('message', (e) => e.data?.type === 'himind-page' \
  && webSaid.push([Math.round(performance.now()), e.data.kind, e.data.height ?? e.data.width ?? ''].join(' '))); true" >/dev/null
web_stuck() {
  ev "window.webDrawn = false; requestAnimationFrame(() => { webDrawn = true; }); true" >/dev/null || true
  sleep 1
  print -r -- "  框那会儿：$(ev "({ 高: $web_box?.style.getPropertyValue('--web-room'), 露出来了: $web_box?.hasAttribute('data-shown'), \
    框排多高: $web_box?.querySelector('iframe')?.clientHeight, 窗口多高: innerHeight, 现在: Math.round(performance.now()), 说过: webSaid, 画: webDrawn })" 2>&1)"
  # 外框没向后台要到的原版里的东西（图没载入时整页就矮一截）
  grep -F '原版没要到' $work/外框.log 2>/dev/null | tail -5 || true
}
ev "document.querySelector('.sb-nav [data-source=web]').click(); true" >/dev/null
expect "点「网页」：列表一行是这一篇，标题、简介、网站名都对" \
  "document.querySelectorAll('[data-row=article]').length === 1 && document.querySelector('.item-row-lead')?.textContent === '全链路检查的网页' \
  && document.querySelector('.item-row-rest')?.textContent === '全链路检查的简介' && document.querySelector('.item-row-head')?.textContent.includes('全链路博客')"
web_box="document.querySelector('.detail-pane .web-original')"
expect "自动打开这一篇：先看原版，框的地址是外框认的 himind://page/<编号>/原版.html" \
  "$web_box?.querySelector('iframe')?.getAttribute('src') === 'himind://page/$web_item/' + encodeURIComponent('原版.html')"
expect "原版照样排出来、一样高：样式表、图都读到了，贴屏幕底的那条挪到最后（防：外框不认 原版/ 里的东西，网页是光秃秃的字；不对时印出说了多高）" \
  "($web_box.hasAttribute('data-shown') && $web_box.style.getPropertyValue('--web-room') === '2760px') || $web_box.style.getPropertyValue('--web-room')" \
  || { web_stuck; false; }
expect "网页写死 1500 宽，比详情宽：框照 1500 排、整个缩小到放得下（防：右边切掉；不对时印出框排多宽、看得见多宽、详情多宽）" \
  "(() => { const f = $web_box.querySelector('iframe'), seen = f.getBoundingClientRect().width, room = $web_box.clientWidth; \
  return (f.clientWidth === 1500 && room < 1500 && Math.abs(seen - room) <= 1) || [f.clientWidth, seen, room].join(); })()"
web_pick="(name) => [...document.querySelectorAll('.detail-pane .tb .segmented [role=radio]')].find((one) => one.textContent === name)"
ev "($web_pick)('正文').click(); true" >/dev/null
expect "切到「正文」：是存下来的正文" "!$web_box && document.querySelector('.detail-pane .md-body')?.textContent.includes('全链路检查的网页正文')"
ev "webSaid.push(Math.round(performance.now()) + ' 点了原版'); ($web_pick)('原版').click(); true" >/dev/null
expect "切回「原版」：照样画得出" "$web_box?.style.getPropertyValue('--web-room') === '2760px'" || { web_stuck; false; }
ev "document.querySelector('.sb-nav [data-source=x]').click(); true" >/dev/null
expect "回到 X：列表还是那些推文" "document.querySelectorAll('.item-row').length > 0 && !document.querySelector('[data-row=article]')"
