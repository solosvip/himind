# 插件检查的 Reddit 那一段（Reddit这条线第 02 张；跑检查.sh 在 YouTube 那一段后面 source 进来，用它的浏览器、后台和 check、act、toast_has、saved_on_backend 这些小函数）。
# 仿 Reddit 页面上真点：帖子下面那一排「Share」后面一颗 himind 自己的圆钮（黑圆白箭头，不带底色、不写字），第 01 张用户在小样里定的（选了 B）。
# 那一排在 shreddit-post 的 shadow 里，按钮插在 slot[name=share-button] 后面，样式跟着放进 shadow。帖子页那一篇、版块列表里每一篇各一个。
# 点了交给后台的是 { post, comments }：属性里读的标题作者时间，原帖、评论的字是原文（翻译插件「只显示译文」换掉以前记下的、「双语」塞的块去掉），
# 评论照页面先后平铺、写回的是哪条、没展开的几条；列表里的没有评论；图、几张图、视频、链接帖各记各的。
# 转帖、删了的、移除了的、投票帖（第 07 张）在 /r/MadeUpModels/new/ 那一页。
node "$here/仿Reddit页面.mjs" "$reddit_port" >"$work/reddit-page.log" 2>&1 &
reddit_pid=$!
rd_post_path="/r/MadeUpModels/comments/1fake01/a_madeup_post/"
wait_url "http://127.0.0.1:$reddit_port$rd_post_path" 仿Reddit页面 "$work/reddit-page.log"
rd_open() {
  ab open "http://127.0.0.1:$reddit_port$1" >/dev/null
  ab wait --fn "window.rdReady === true" >/dev/null
}
# 某一篇的按钮（在帖子的 shadow 里）。ab 的选择器看不进 shadow：滚到它、量出正中，鼠标真移过去按（悬停、:hover 都是真的）
rd_button() { print -r -- "document.querySelector('shreddit-post[id=t3_$1]')?.shadowRoot?.querySelector('.himind-save-button')"; }
rd_hover() {
  local at=(${(s: :)$(ab eval "(() => { const b = $(rd_button $1); b.scrollIntoView({ block: 'center' }); const r = b.getBoundingClientRect();
    return Math.round(r.left + r.width / 2) + ' ' + Math.round(r.top + r.height / 2); })()" | tr -d '"')})
  ab mouse move $at[1] $at[2] >/dev/null
}
rd_click() { rd_hover $1 && ab mouse down >/dev/null && ab mouse up >/dev/null; }
rd_state() {
  ab wait --fn "$(rd_button $1)?.dataset.state === '$2'" >/dev/null || {
    print -r -- "✗ 等 Reddit 帖子 $1 的按钮变成 $2 超时，实际：$(ab eval "$(rd_button $1)?.dataset.state + ' / ' + document.getElementById('himind-toast')?.textContent")"
    return 1
  }
}
# 按钮紧跟在分享那个槽后面，圆 32（和那一排的胶囊一样高）、和分享竖直居中、离分享 12（那一排自己的间距），图标 20、不写字；
# $2 是要的箭头圆的颜色（浅色黑、深色白）。指上去的淡蓝圆底在帖子页那一段单看（鼠标停在哪说不准，这里不看底色）
rd_aligned() {
  print -r -- "(() => { const root = document.querySelector('shreddit-post[id=t3_$1]').shadowRoot;
  const slot = root.querySelector('slot[name=share-button]'), mine = slot.nextElementSibling;
  if (!mine?.classList.contains('himind-save-button')) return 'not-after-share';
  const share = slot.assignedElements({ flatten: true })[0] ?? slot.firstElementChild;
  const a = share.shadowRoot.querySelector('button').getBoundingClientRect(), b = mine.getBoundingClientRect();
  const got = { gap: b.left - a.right, size: [b.width, b.height], middle: (b.top + b.bottom - a.top - a.bottom) / 2,
    icon: mine.querySelector('svg').getBoundingClientRect().width, words: mine.textContent, badge: mine.querySelector('circle').getAttribute('fill') };
  const near = (x, y) => Math.abs(x - y) < 0.5;
  return (near(got.gap, 12) && got.size.every((one) => one === 32) && a.height === 32 && near(got.middle, 0) && got.icon === 20
    && got.words === '' && got.badge === '$2') || JSON.stringify(got); })()"
}

# 一、帖子页
rd_open "$rd_post_path"
ab wait --fn "$(rd_button 1fake01)?.dataset.himindId === '1fake01'" >/dev/null
check "Reddit：帖子页按钮在帖子下面那一排「Share」后面（帖子的 shadow 里），是这一篇的，只放一个；评论上没有" \
  "document.querySelectorAll('shreddit-post').length === 1
    && document.querySelector('shreddit-post').shadowRoot.querySelectorAll('.himind-save-button').length === 1
    && !document.querySelector('shreddit-comment .himind-save-button')"
check "Reddit：按钮是 himind 的圆钮：32 和胶囊一样高、竖直居中、离 Share 12、图标 20、不写字，浅色是黑圆" "$(rd_aligned 1fake01 '#0F1419')"
rd_hover 1fake01
ab wait --fn "document.getElementById('himind-tooltip')?.style.visibility === 'visible'" >/dev/null
check "Reddit：指上去淡蓝圆底，悬停说明「保存到 himind」（防：shadow 里吃不到样式，指上去没反应）" \
  "getComputedStyle($(rd_button 1fake01)).backgroundColor === 'rgba(29, 155, 240, 0.1)'
    && document.getElementById('himind-tooltip').textContent === '保存到 himind'"
rd_click 1fake01
rd_state 1fake01 saved
toast_has "已保存 r/MadeUpModels 的帖子"
saved_on_backend 1fake01 <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))[sys.argv[2]]
assert saved["source"] == "reddit" and saved["action"] == "save" and saved["root"]["id"] == "1fake01", ("防：按钮问存没存和存的时候编号对不上", saved["root"])
# 假后台记着整个 root（真后台只认编号，地址它自己照 permalink 拼）：地址是帖子的 permalink，不是浏览器地址栏里带 ?、# 的那个
url = "https://www.reddit.com/r/MadeUpModels/comments/1fake01/a_made_up_post_about_small_mod/"
assert saved["root"].get("kind", "post") == "post" and saved["root"].get("url", url) == url, saved["root"]
post = saved["raw"]["post"]
expected = {"id": "1fake01", "title": "A made-up post about small models", "author": "made_up_maker", "created": 1797337091608, "score": 1700,
            "upvote_ratio": 0.95, "comment_count": 610, "subreddit": "r/MadeUpModels", "type": "text", "language": "en", "flair": "Discussion",
            "avatar": "https://styles.redditmedia.com/t5_fake/styles/profileIcon_made_up_maker.png"}
assert all(post.get(key) == value for key, value in expected.items()), ("防：属性读错（时间要规整成毫秒、flair 去掉翻译插件的字）", post)
assert "Small models are <strong>fine</strong>" in post["body"] and "They answer in under a second" in post["body"], ("防：原帖的字没交", post["body"])
assert post["body"].startswith("<div") and "http://www.w3.org/1999/xhtml" in post["body"], ("防：不是后台认的 XHTML", post["body"][:80])
assert "images" not in post and "video" not in post and "link" not in post, "防：文字帖多出图、视频、链接"
comments = saved["raw"]["comments"]
assert [one["id"] for one in comments] == ["c1", "c2", "c3", "c4"], ("防：评论没照页面先后平铺", [one["id"] for one in comments])
assert [one.get("parent") for one in comments] == [None, "c1", "c2", None], ("防：回的是哪条写错，后台挂不回一层层", comments)
assert comments[2]["more"] == 3 and comments[0]["more"] == 0, "防：「3 more replies」没记成 3、别的多记"
assert comments[0]["score"] == 1000 and comments[2]["score"] == -3 and comments[1]["author"] == "made_up_maker", "防：赞数、作者读错"
assert comments[0]["avatar"].endswith("profileIcon_curious_reader.png") and isinstance(comments[0]["created"], int), "防：头像、时间没交"
assert "The <em>tiny</em> one." in comments[1]["body"], ("防：评论的字没交", comments[1]["body"])
PY
print -r -- "✓ Reddit：帖子页点保存，转圈变蓝勾，提示带版块名；${backend_name}收到这一篇（属性、XHTML 原帖、四条评论照先后、回的是哪条、没展开的 3 条都对）"
check "Reddit：存的时候没向 Reddit 要任何东西（防：插件替用户去取图、点开 more replies）" "window.__blocked.length === 0 || JSON.stringify(window.__blocked)"

# 二、翻译插件：「只显示译文」把原文换掉了，存的是页面一开始记下的原文；「双语」塞的块去掉
rd_open "$rd_post_path?translate=only"
ab wait --fn "window.rdTranslated === true" >/dev/null
check "Reddit：仿翻译插件把原帖和第一条评论换成了中文（检查自己的准备）" \
  "document.querySelector('[id=t3_1fake01-post-rtjson-content] p').textContent.startsWith('（译文）')
    && document.querySelector('[id=t1_c1-post-rtjson-content] p').hasAttribute('data-imt-p')"
rd_state 1fake01 saved
rd_click 1fake01
toast_has "已重新抓取这篇帖子"
saved_on_backend 1fake01 <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))[sys.argv[2]]
body, first = saved["raw"]["post"]["body"], saved["raw"]["comments"][0]["body"]
assert saved["action"] == "refresh", "防：存过的再点没走重新抓取"
assert "Small models are <strong>fine</strong>" in body and "译文" not in body and "data-imt" not in body, ("防：存进翻译插件换上的中文", body)
assert "Which one do you use?" in first and "译文" not in first, ("防：评论存成中文", first)
PY
print -r -- "✓ Reddit：翻译插件「只显示译文」以后再存，交的还是页面一开始记下的英文原文（原帖、评论都是），没有 data-imt 记号"
rd_open "$rd_post_path?translate=dual"
ab wait --fn "window.rdTranslated === true" >/dev/null
rd_state 1fake01 saved
rd_click 1fake01
toast_has "已重新抓取这篇帖子"
saved_on_backend 1fake01 <<'PY'
import json, sys
saved = json.load(open(sys.argv[1]))[sys.argv[2]]
for body in [saved["raw"]["post"]["body"]] + [one["body"] for one in saved["raw"]["comments"]]:
    assert "译文" not in body and "immersive-translate" not in body, ("防：双语模式塞的中文块跟着存进去", body)
PY
print -r -- "✓ Reddit：翻译插件「双语」塞在每段后面的中文块存的时候去掉了"

# 三、版块列表：每一篇各一个按钮；图、几张图、视频、链接帖、动图帖各记各的，没有评论
rd_open "/r/MadeUpModels/"
ab wait --fn "[...document.querySelectorAll('shreddit-post')].every((post) => post.shadowRoot?.querySelector('.himind-save-button'))" >/dev/null
check "Reddit：列表里五篇每篇「Share」后面各一个按钮，各管各的那一篇" \
  "[...document.querySelectorAll('shreddit-post')]
    .map((post) => [...post.shadowRoot.querySelectorAll('.himind-save-button')].map((b) => b.dataset.himindId).join())
    .join(' ') === '1fake02 1fake03 1fake04 1fake05 1fake11'"
check "Reddit：列表里的按钮也照帖子页那样对齐" "$(rd_aligned 1fake03 '#0F1419')"
# 深浅色在还没存的这几篇上看（存过的是蓝勾）
ab eval "window.rdTheme(true)" >/dev/null
expect "Reddit：换成深色（整页的底变黑），按钮跟着换：箭头圆变白，别的照旧（防：黑圆贴在黑底上看不见）" "$(rd_aligned 1fake03 '#FFFFFF')"
ab eval "window.rdTheme(false)" >/dev/null
expect "Reddit：换回浅色，箭头圆变回黑的" "$(rd_aligned 1fake03 '#0F1419')"
# 浏览器一载入页面就会去要图里那些 Reddit 的地址（懒加载的、藏着的也要），那是页面自己的；从这里起再记的才算插件要的
ab eval "window.__blocked = []; true" >/dev/null
# 动图帖的宽高照静态图载入后的大小量：等它载入（真页面上看得到帖子时它早载入了）
ab wait --fn "document.querySelector('shreddit-post[id=t3_1fake11] shreddit-player img')?.naturalWidth === 640" >/dev/null
for one in 1fake02 1fake03 1fake04 1fake05 1fake11; do
  rd_click $one
  rd_state $one saved || break
done
saved_on_backend <<'PY'
import json, sys
store = json.load(open(sys.argv[1]))
image, gallery, video, link, gif = (store[key]["raw"] for key in ("1fake02", "1fake03", "1fake04", "1fake05", "1fake11"))
assert image["post"]["images"] == [{"url": "https://i.redd.it/fakeimg0001.png", "width": 640, "height": 480}], ("防：一张图没记原图地址、宽高", image["post"].get("images"))
want = ["https://i.redd.it/fakeimg0002.jpeg", "https://i.redd.it/fakeimg0003.png"]
assert [one["url"] for one in gallery["post"]["images"]] == want, gallery["post"].get("images")
assert [(one["width"], one["height"]) for one in gallery["post"]["images"]] == [(600, 912), (800, 600)], "防：几张图的宽高没照缩略图"
assert video["post"]["video"] == {"id": "fakevid0001", "width": 1276, "height": 720, "poster": "https://external-preview.redd.it/fakeposter.png",
                                  "duration": 10}, ("防：视频编号、最大那一档的宽高、秒数读错（或交了带签名的地址）", video["post"].get("video"))
assert link["post"]["link"] == "https://example.com/article" and link["post"]["type"] == "link", "防：链接帖没记外面的网址"
want = {"url": "https://preview.redd.it/fakegif0001.gif?width=1280&format=mp4&s=signed", "width": 640, "height": 360,
        "poster": "https://preview.redd.it/fakegif0001.gif?width=640&crop=smart&format=png8&s=still"}
assert gif["post"].get("clip") == want and "images" not in gif["post"], ("防：动图帖没记那段 mp4、宽高（存下来只有标题）", gif["post"].get("clip"))
assert all(one["comments"] == [] for one in (image, gallery, video, link, gif)), "防：列表里存的带上了别的评论"
PY
print -r -- "✓ Reddit：列表里一张图、几张图、视频、链接帖、动图帖各点一下都存上：原图地址和宽高、视频编号和大小、外面的网址、动图那段 mp4 都对，没有评论"
check "Reddit：列表里存的时候也没向 Reddit 要东西（几张图没翻、视频没放）" "window.__blocked.length === 0 || JSON.stringify(window.__blocked)"

# 四、不重新载入换到帖子页：按钮跟着换，存过的直接是蓝勾
ab eval "window.rdGo('$rd_post_path')" >/dev/null
rd_state 1fake01 saved
check "Reddit：在列表里点开帖子（不重新载入），帖子页那一篇的按钮放上了、存过的是蓝勾，页面上只有这一个按钮" \
  "document.querySelectorAll('shreddit-post').length === 1
    && document.querySelector('shreddit-post').shadowRoot.querySelectorAll('.himind-save-button').length === 1"

# 五、自动保存（第 05 张）：himind 设置里「Reddit」开着，打开一篇帖子就存（直接打开、在列表里点开都算），列表里刷过的不存；
# 关着只有按钮；同一个标签页里同一篇只自动存一回
rd_quiet="!document.getElementById('himind-toast')"  # 这一页一条提示都没出过
rd_auto_path="/r/MadeUpModels/comments/1fake06/another_post/"
rd_open "$rd_auto_path"
ab wait --fn "$(rd_button 1fake06)?.dataset.himindId === '1fake06'" >/dev/null
sleep 1  # 给插件问开关的时间：这里要的是不存
check "Reddit 自动保存：关着（默认），打开帖子不存、不出提示，只有按钮（防：一装上插件，看过的帖子全存进来）" \
  "$(rd_button 1fake06)?.dataset.state === 'default' && $rd_quiet"
auto_save_switch reddit true
rd_open "/r/MadeUpModels/"
ab wait --fn "[...document.querySelectorAll('shreddit-post')].every((post) => post.shadowRoot?.querySelector('.himind-save-button'))" >/dev/null
sleep 1
check "Reddit 自动保存：开着，版块列表里刷过的不存、不出提示（防：列表里一屏几十篇全存进来）" "$rd_quiet"
ab eval "window.rdGo('$rd_auto_path')" >/dev/null
rd_state 1fake06 saved
toast_has "已保存 r/MadeUpModels 的帖子"
saved_on_backend 1fake06 <<'PY'
import json, sys
saved = json.load(open(sys.argv[1])).get(sys.argv[2])
assert saved and saved["action"] == "save" and saved["raw"]["post"]["id"] == "1fake06", ("防：在列表里点开的那一篇没自动存、或当成重新抓取", saved and saved["action"])
PY
print -r -- "✓ Reddit 自动保存：开着，在列表里点开一篇（不重新载入）不用点就存进${backend_name}，按钮变勾"
rd_open "$rd_auto_path"
ab wait --fn "$(rd_button 1fake06)?.dataset.state === 'saved'" >/dev/null
sleep 1
check "Reddit 自动保存：同一个标签页里再打开这一篇，不再存、不出提示（防：每打开一次存一遍）" "$rd_quiet"
auto_save_switch reddit false

# 六、几种特殊帖子（第 07 张）：作者删了的、版主移除的点了说清是哪一种、不存，按钮照旧（点重试也存不了，不变红）；
# 转帖存成指向原帖的链接帖、记下原帖在哪个版块；投票帖存标题和字
rd_open "/r/MadeUpModels/new/"
ab wait --fn "[...document.querySelectorAll('shreddit-post')].every((post) => post.shadowRoot?.querySelector('.himind-save-button'))" >/dev/null
rd_click 1fake08
toast_has "作者已经删了这篇帖子，存不了"
rd_click 1fake09
toast_has "这篇帖子被版主或 Reddit 移除了，存不了"
check "Reddit：删了的、移除了的点了按钮照旧（防：变红让人点重试，重试也存不了）" \
  "$(rd_button 1fake08)?.dataset.state === 'default' && $(rd_button 1fake09)?.dataset.state === 'default'"
for one in 1fake07 1fake10; do
  rd_click $one
  rd_state $one saved || break
done
saved_on_backend <<'PY'
import json, sys
store = json.load(open(sys.argv[1]))
assert "1fake08" not in store and "1fake09" not in store, ("防：删了的、移除了的也交给后台，存成一篇空帖子", sorted(store))
cross, poll = store["1fake07"]["raw"]["post"], store["1fake10"]["raw"]["post"]
want = "https://www.reddit.com/r/OtherBoard/comments/1orig01/the_original/"
assert cross.get("link") == want and cross.get("crosspost") == "r/OtherBoard", ("防：转帖没记原帖的地址和版块", cross.get("link"), cross.get("crosspost"))
assert poll["type"] == "poll" and "Which size do you run?" in poll["body"], ("防：投票帖的字没存", poll["type"], poll["body"])
PY
print -r -- "✓ Reddit：转帖存成指向原帖的链接帖、记下原帖在 r/OtherBoard；投票帖存了标题和字"
kill "$reddit_pid" 2>/dev/null || true
wait "$reddit_pid" 2>/dev/null || true
reddit_pid=""
