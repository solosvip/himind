# 网页检查：知识库每一页在几种情形下的样子（browserCheck.sh 拼进来跑，自己开页）。正式版里藏着，?sources=all 才露出来。
# 后台没开、正在取、还没有内容、原文删了改了、主题不在了：每一页都走到那种情形里看一眼。
# 图顺手存一份（HIMIND_KN_SHOTS 指到哪就存哪）。每个 ✓ 后面写着它防什么问题。
shots=${HIMIND_KN_SHOTS:-$HIMIND_WEB_SHOTS}
mkdir -p $shots

# 打开窗口，停在知识库外面；$1 是页面地址里多带的参数
at_door() {
  open_shell "?sources=all${1:-}"
  ab wait --fn "!!document.querySelector('.sb-nav [data-kb]')" >/dev/null 2>&1 || true
}
# 点 $1（选择器里头一个）
tap() {
  ab wait --fn "!!document.querySelector('$1')" >/dev/null 2>&1 || true
  ab eval "document.querySelector('$1').click()" >/dev/null
}
# 每一页画出来以后都有的东西
tree=.kt-trunk
level='.kt-limb .kt-row'
topic='.tp-art h1'
entry='.kb-en h1'
list=.kb-lib
waiting=.kb-wts
recent=.kb-feed
line=".kt-limb .kt-row:not([data-soft]):not(.kt-more)"
door='.sb-nav [data-kb]'

# 后台停着时点 $2 去 $1 那一页：说清连不上、有「重试」；后台起来以后再点，画出 $3
gone_then_back() {
  ab eval "window.__fakeShell.setOnline(false)" >/dev/null
  tap "$2"
  expect "后台没开时进$1：说清连不上、能重试（防：空白一片，或说成「暂无内容」）" "(() => { const e = document.querySelector('.list-pane .empty-state');
    return !!e && e.textContent.includes('无法连接后台') && [...e.querySelectorAll('button')].some((b) => b.textContent === '重试'); })()"
  ab screenshot "$shots/情形-后台没开-$1.png" >/dev/null 2>&1
  ab eval "window.__fakeShell.setOnline(true); document.querySelector('.list-pane .empty-state button')?.click()" >/dev/null
  expect "后台起来以后：$1画出来了" "!!document.querySelector('$3') && !document.querySelector('.list-pane .empty-state')"
}
# 回话压着时点 $2 去 $1 那一页：什么都不先说；回话到了画出 $3
held_then_here() {
  ab eval "window.__fakeShell.pause()" >/dev/null
  tap "$2"
  sleep 0.4
  check "正在取$1：先空着，不说「暂无内容」也不报错（防：慢一点就闪一下假的空状态）" \
    "!document.querySelector('.list-pane .empty-state') && !document.querySelector('$3')"
  ab eval "window.__fakeShell.resume()" >/dev/null
  expect "取到了：$1画出来了" "!!document.querySelector('$3')"
}

if section 1 后台没开时的树和主题; then
ab set viewport 1440 900 >/dev/null
at_door
gone_then_back 整棵树 "$door" "$tree"
gone_then_back 一个主干 "$tree" "$level"
gone_then_back 一个主题 "$line" "$topic"
gone_then_back 一份条目 '.tp-proof .tp-entry button' "$entry"
no_page_errors "知识库：后台没开时的树和主题"
fi

if section 2 后台没开时的列表; then
ab set viewport 1440 900 >/dev/null
at_door
tap "$door"
gone_then_back 列表 '[data-kb-row=d0000000001]' "$list"
gone_then_back 待归类 '[data-kb-row=waiting]' "$waiting"
gone_then_back 最近更新 '[data-kb-row=recent]' "$recent"
no_page_errors "知识库：后台没开时的列表"
fi

if section 3 正在取; then
ab set viewport 1440 900 >/dev/null
at_door
held_then_here 整棵树 "$door" "$tree"
held_then_here 一个主干 "$tree" "$level"
held_then_here 一个主题 "$line" "$topic"
held_then_here 一份条目 '.tp-proof .tp-entry button' "$entry"
# 知识点那张表条目页要用来排上一条、下一条，早就取好了，点过去当场就有；换一张没取过的
held_then_here 列表 '[data-kb-row=d0000000003]' .kb-op
held_then_here 待归类 '[data-kb-row=waiting]' "$waiting"
held_then_here 最近更新 '[data-kb-row=recent]' "$recent"
no_page_errors "知识库：正在取"
fi

if section 4 空着和原文变了; then
ab set viewport 1440 900 >/dev/null
at_door '&kbtree=empty'
tap "$door"
expect "一个主题都没有：说清怎么开始（防：空白一片，不知道从哪来）" \
  "document.querySelector('.list-pane .empty-state')?.textContent.includes('知识库暂无内容') && !document.querySelector('$tree')"
ab screenshot "$shots/情形-空的知识树.png" >/dev/null 2>&1
at_door '&kbquotes=old'
tap "$door"
tap "$tree"
tap "$line"
# 有两处依据的那一句：头一处的原文改过，第二处找不到了
tap '.tp-say[data-claim=s0000000001]'
expect "收藏删了的来源：写着「原文已删」，点不动（防：点了没反应，不知道为什么）" \
  "[...document.querySelectorAll('.tp-from[data-gone]')].some((el) => el.textContent.includes('原文已删') && el.tagName !== 'BUTTON')"
expect "原文后来改过的那句：写着「原文已修改」，还点得过去（防：看着像原话，其实已经不是了）" \
  "[...document.querySelectorAll('.tp-proof blockquote')].some((el) => el.textContent.includes('原文已修改') && !!el.querySelector('p .tp-go'))"
expect "原文里找不到的那句：写明找不到，不给点（防：点过去落在不相干的地方）" \
  "[...document.querySelectorAll('.tp-proof blockquote')].some((el) => el.textContent.includes('原文中找不到此句') && !el.querySelector('p .tp-go'))"
ab screenshot "$shots/情形-原文变了.png" >/dev/null 2>&1
tap '.tp-say[data-claim=s0000000004]'
expect "移出知识库的那一份：写着「已移出知识库」，标题点不动，字没有变淡（防：点进去是空的；整块变淡，字读不清）" \
  "(() => { const one = document.querySelector('.tp-proof blockquote[data-removed]');
     return !!one && one.textContent.includes('已移出知识库') && !one.querySelector('.tp-entry button') && getComputedStyle(one).opacity === '1'; })()"
ab screenshot "$shots/情形-移出知识库.png" >/dev/null 2>&1
no_page_errors "知识库：空着和原文变了"
fi
