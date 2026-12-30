# 全链路检查的一段：公众号（公众号这条线第 02、03 张）。跑检查.sh 拼进来跑（source），接在看大图、导出后面，用它的 ev、check、expect、$work、$agent_port。
# 照插件第 2 版发的样子经本地接口存一篇公众号文章（内容是编的，和 app/Tests/AgentTests/Support/FakeWechat.swift 同一套字段），
# 在真窗口里看：侧栏出现「公众号」，列表一行是这一篇（标题、摘要、公众号名），侧栏「公众号作者」一节列着这个公众号、点进去是它的文章，
# 自动打开的详情是原版——
# 原版的框从外框认的 himind://page/<编号>/原版.html 读，外框向后台要；框里 himind 那一小段说了原版多高，框跟着一样高，
# 还说了正文那一栏在哪，原版下面那块 himind 信息照它摆，文件路径那一行写着这一篇的 内容.md。
# 在公众号里搜正文靠下的一个词，点开的原版自己滚到那个词；检查上不了网：整页里不写微信的样式表和图，原版不等网。看完回到 X；
# 再在存下来的原版里加一个一直不回的样式表，打开看它照样画出来，回到 X；最后在设置里换成大图卡片，量封面的高（封面用本机小网页服务给的图），换回列表，后面几段照旧。每个 ✓ 后面写着它防什么问题。
collect_url="http://127.0.0.1:$agent_port/v1/collect"
wechat_saved=$(python3 - "http://127.0.0.1:$media_port/photo.jpg" <<'PY' \
  | tee $work/收件.json | curl -s -o $work/存.txt -w '%{http_code}' -X POST -H 'Content-Type: application/json' --data-binary @- "$collect_url"
import json, sys
biz, mid, idx = "MzkxMjM0NTY3OA==", "2247480001", "1"
page = ('<html xmlns="http://www.w3.org/1999/xhtml"><head><style>.rich_media_title { font-size: 22px; }</style></head>'
        '<body id="activity-detail" class="zh_CN"><div id="img-content" class="rich_media_wrp">'
        '<h1 class="rich_media_title" id="activity-name">全链路检查的公众号文章</h1>'
        '<div id="meta_content" class="rich_media_meta_list"><span class="rich_media_meta rich_media_meta_text">张三</span></div>'
        '<div id="js_content" class="rich_media_content">' + "".join(f"<p>第 {n} 段：全链路检查的正文。</p>" for n in range(1, 31)) + "</div>"
        "</div></body></html>")
raw = {"type": "article", "biz": biz, "mid": mid, "idx": idx, "sn": "0123456789abcdef", "title": "全链路检查的公众号文章",
       "summary": "全链路检查的摘要", "account": {"name": "全链路公众号", "avatar": "https://mmbiz.qpic.cn/fake/avatar.png",
       "user_name": "gh_fake000001", "alias": "fakeaccount"}, "author": "张三", "url": "https://mp.weixin.qq.com/s/FakeShortLink01",
       "cover": sys.argv[1], "original": True, "page": page, "published": 1796176800}
print(json.dumps({"version": 2, "source": "wechat", "action": "save", "page_url": raw["url"],
                  "root": {"kind": "article", "id": f"{biz}_{mid}_{idx}", "url": raw["url"]},
                  "raw": raw, "captured_at": "2026-12-06T01:00:00Z"}, ensure_ascii=False))
PY
)
[[ $wechat_saved == 200 ]] || { print -r -- "✗ 经本地接口存公众号文章没存上（$wechat_saved）：$(cat $work/存.txt)"; exit 1; }

expect "存了一篇公众号文章：侧栏「收藏」里出现「公众号」，排在 X 后面（防：正式版里公众号还藏着，存进去看不到）" \
  "[...document.querySelectorAll('.sb-nav [data-source]')].map((one) => one.dataset.source).join() === 'x,wechat'"
ev "document.querySelector('.sb-nav [data-source=wechat]').click(); true" >/dev/null
article_row="document.querySelector('[data-row=article]')"
expect "点「公众号」：列表一行是这一篇，标题、摘要、公众号名都对（防：后台给的那一行窗口读不成文章行）" \
  "document.querySelectorAll('[data-row=article]').length === 1 && $article_row.querySelector('.item-row-lead')?.textContent === '全链路检查的公众号文章' \
  && $article_row.querySelector('.item-row-rest')?.textContent === '全链路检查的摘要' \
  && $article_row.querySelector('.item-row-head')?.textContent.includes('全链路公众号')"
frame="document.querySelector('.detail-pane iframe.original-page')"
expect "自动打开这一篇：详情是原版的框，地址是外框认的 himind://page/<编号>/原版.html（防：详情里还是推文那一套、打不开）" \
  "!!$frame && $frame.getAttribute('src') === 'himind://page/' + $article_row.dataset.itemId + '/' + encodeURIComponent('原版.html')"
expect "原版画出来了：框里 himind 那一小段说了原版多高，框跟着一样高，比一屏还高（30 段正文）（防：外框没向后台要到原版、框里那一段没放进去，框是空的一小条）" \
  "$frame.hasAttribute('data-sized') && $frame.getBoundingClientRect().height > window.innerHeight"
expect "详情最底下那一条：分类、复制路径、在访达中显示都在，和框里正文那一栏左右对齐，贴着窗口底（防：公众号的详情少了这一条，或者贴在左边）" \
  "(() => { const bar = document.querySelector('.detail-pane .detail-body:not(.detail-ghost) .info-bar'); if (!bar) return false; \
  const b = bar.getBoundingClientRect(), f = $frame.getBoundingClientRect(); \
  return ['cat', 'copy', 'reveal'].every((act) => !!bar.querySelector('[data-act=' + act + ']')) \
  && b.width > 0 && b.left >= f.left - 0.5 && b.right <= f.right + 0.5 && Math.abs(b.bottom - window.innerHeight) <= 0.5; })()"
all_authors="document.querySelector('.sb-scope [data-scope=作者]')"
author_row="document.querySelector('.list-pane .dir-row')"
expect "侧栏有「全部公众号」那一行，写着一共 1 个（防：后台没记作者，侧栏里没处去）" \
  "$all_authors?.querySelector('.nav-row-label')?.textContent === '全部公众号' && $all_authors.querySelector('.nav-row-count')?.textContent === '1'"
ev "$all_authors.click(); true" >/dev/null
expect "点进目录：列着这个公众号、存了 1 篇（防：后台没按公众号记作者，按公众号浏览是空的）" \
  "document.querySelectorAll('.list-pane .dir-row').length === 1 \
  && $author_row.textContent.includes('全链路公众号') && $author_row.textContent.includes('1')"
ev "$author_row.querySelector('.dir-open').click(); true" >/dev/null
expect "点这个公众号：到它的文章，一行是这一篇（防：按公众号浏览去不了、列出来是空的）" \
  "$all_authors.getAttribute('aria-current') === 'page' && document.querySelectorAll('[data-row=article]').length === 1 \
  && $article_row.querySelector('.item-row-lead')?.textContent === '全链路检查的公众号文章'"
# 在这里搜正文靠下的一个词（28 只在第 28 段里有）：标黄归框里那一小段做，它说出在哪，窗口照着滚
ev "($press)('KeyF', 'f'); true" >/dev/null
expect "按 ⌘F：底下的框开了" "!!document.querySelector('.askbar[data-on] input')"
ev "($type_into)('.askbar[data-on] input', '28'); true" >/dev/null
sleep 0.5
ev "document.querySelector('.askbar[data-on] input').dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true, cancelable: true })); \
  true" >/dev/null
expect "从搜索结果点开公众号：原版自己滚到搜的那个词，在工具栏和最底下那一条中间（防：原版装在单独的框里，搜到的词不标、不滚，要自己从头翻）" \
  "(() => { const pane = '.detail-pane .detail-body:not(.detail-ghost) '; \
  const at = document.querySelector(pane + '[data-mark-spot]')?.getBoundingClientRect(); \
  const bar = document.querySelector(pane + '.info-bar')?.getBoundingClientRect(); if (!at || !bar) return 'none'; \
  return document.querySelector(pane + '.scroller').scrollTop > 0 && at.width > 0 && at.top > 60 && at.bottom < bar.top \
    || JSON.stringify([at.left, at.top, at.width, at.height, bar.top]); })()"
ev "document.querySelector('.sb-nav [data-source=x]').click(); true" >/dev/null
expect "回到 X：列表还是那些推文（防：公众号混进推文列表）" "document.querySelectorAll('.item-row').length > 0 && !document.querySelector('[data-row=article]')"

# 原版的样式表一时不回（2026-12-09：微信的服务器对没人要过的样式表，头一回要 8 秒才回「没有」，过一会儿再要才有）：
# 存下来的原版里加一个样式表，指向本机一个一直不回的地址（原版的规定里放行它），再打开这一篇。苹果的内核里样式表没到之前原版不画，
# 框里那一段报原版多高的下一帧也要 5 秒才来（来了也还是空白，等样式表有了结果才画）；
# 框里那一段等 1.5 秒还没到就先不等（original-page 模块的 slowSheets.ts），原版照样画出来、框跟着一样高。
hang_port=$(free_port)
python3 -c "import socket, time; s = socket.socket(); s.bind(('127.0.0.1', $hang_port)); s.listen(8); time.sleep(900)" &
hang_pid=$!
wechat_item=$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["item_id"])' $work/存.txt)
original_file=( $library/收藏/公众号/*/*/原版.html )
python3 - $original_file[1] "http://127.0.0.1:$hang_port" <<'PY'
import sys
path, hang = sys.argv[1:]
page = open(path, encoding="utf-8").read()
policy = "style-src 'unsafe-inline'"
assert page.count(policy) == 1 and page.count("</title>") == 1, "原版的规定、标题和这里预想的不一样"
page = page.replace(policy, f"{policy} {hang}").replace("</title>", f'</title>\n<link rel="stylesheet" href="{hang}/hang.css">')
open(path, "w", encoding="utf-8").write(page)
PY
curl -s "http://127.0.0.1:$agent_port/v1/pages/$wechat_item" | grep -q "$hang_port/hang.css" \
  || { print -r -- "✗ 后台给的原版里没有那个一直不回的样式表，这一步没测到"; exit 1; }
# 从点开算，框里那一段多久报了原版多高（不等的话要 5 秒以上；等 1.5 秒就先不等，报高度和画出来是同一下）
ev "(() => { const t0 = performance.now(); window.__sizedIn = null; \
  const watch = setInterval(() => { if (!document.querySelector('.detail-pane iframe.original-page')?.hasAttribute('data-sized')) return; \
    window.__sizedIn = Math.round(performance.now() - t0); clearInterval(watch); }, 50); \
  document.querySelector('.sb-nav [data-source=wechat]').click(); return true; })()" >/dev/null
expect "原版里有个样式表一直不回：框里那一段照样报了原版多高、框跟着一样高" \
  "window.__sizedIn !== null && $frame.getBoundingClientRect().height > window.innerHeight"
check "……而且点开不到 4 秒就画出来了：等 1.5 秒还没到的样式表先不等（防：微信那边头一回要 8 秒才回的样式表让原版空白那么久；不对时印出用了几毫秒）" \
  "window.__sizedIn < 4000 || window.__sizedIn"
stop $hang_pid; hang_pid=""
ev "document.querySelector('.sb-nav [data-source=x]').click(); true" >/dev/null
expect "再回到 X：列表还是那些推文" "document.querySelectorAll('.item-row').length > 0 && !document.querySelector('[data-row=article]')"

# 大图卡片（2026-12-09 用户截图：封面下面多出一条浅灰）：封面框的高要正好照 2.35:1、图把框铺满。
# 苹果的内核里，卡片左右留着白、封面又写了「宽度占满」，框的高就照卡片连留白的宽算，比图高一截；网页检查的浏览器没这个毛病，只有真窗口看得出
ev "document.querySelector('[data-foot=settings]').click(); true" >/dev/null
expect "打开设置" "!!document.querySelector('.sb [data-tab=\"外观\"]')"
ev "document.querySelector('.sb [data-tab=\"外观\"]').click(); true" >/dev/null
look="(name) => [...document.querySelectorAll('.settings [data-group=\"公众号列表\"] [role=radio]')].find((one) => one.textContent === name)"
expect "外观里有「公众号列表」一组" "!!($look)('大图')"
ev "($look)('大图').click(); true" >/dev/null
expect "「公众号列表」选上大图" "($look)('大图')?.getAttribute('aria-checked') === 'true'"
ev "document.querySelector('.sb [data-leave]').click(); true" >/dev/null
expect "关掉设置" "!!document.querySelector('.sb-nav [data-source=wechat]')"
ev "document.querySelector('.sb-nav [data-source=wechat]').click(); true" >/dev/null
cover="document.querySelector('[data-row=article] .tw-media-cell')"
expect "公众号那一行放上了封面，图画出来了" "!!$cover?.querySelector('img')?.complete && $cover.querySelector('img').naturalWidth > 0"
check "封面占满正文那一栏，图把框铺满，下面不多出一截浅灰（防：苹果的内核照连留白的宽算框的高；不对时印出框和图的宽高）" \
  "(() => { const k = $cover.getBoundingClientRect(), i = $cover.querySelector('img').getBoundingClientRect(), \
  b = $cover.closest('.item-row-body').getBoundingClientRect(); \
  return (Math.abs(k.width - b.width) < 1 && Math.abs(i.height - k.height) < 1) || [k.width, k.height, i.width, i.height, b.width].join(); })()"
check "列表里看得见的、高按比例定的块，高都对得上比例（防：别处也被苹果的内核算错高）" "$ratios_ok"
ev "document.querySelector('[data-foot=settings]').click(); true" >/dev/null
expect "再打开设置" "!!document.querySelector('.sb [data-tab=\"外观\"]')"
ev "document.querySelector('.sb [data-tab=\"外观\"]').click(); true" >/dev/null
expect "「公众号列表」那一组读到了" "!!($look)('列表')"
ev "($look)('列表').click(); true" >/dev/null
expect "换回列表" "($look)('列表')?.getAttribute('aria-checked') === 'true'"
ev "document.querySelector('.sb [data-leave]').click(); true" >/dev/null
expect "再关掉设置" "!!document.querySelector('.sb-nav [data-source=x]')"
ev "document.querySelector('.sb-nav [data-source=x]').click(); true" >/dev/null
expect "回到 X，后面几段照旧" "document.querySelectorAll('.item-row').length > 0 && !document.querySelector('[data-row=article]')"
