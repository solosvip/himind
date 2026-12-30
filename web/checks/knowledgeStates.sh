# 网页检查：知识库每一页在几种情形下的样子（browserCheck.sh 拼进来跑，自己开页）。开页带 ?sources=all，几个来源的收藏都有。
# 后台没开、正在取、还没有内容、原文删了改了、主题不在了：每一页都走到那种情形里看一眼；画着内容时后台断了，页面一个像素不动。
# 图顺手存一份（HIMIND_KN_SHOTS 指到哪就存哪）。每个 ✓ 后面写着它防什么问题。
shots=${HIMIND_KN_SHOTS:-$HIMIND_WEB_SHOTS}
mkdir -p $shots
source $here/lib/knowledgePages.zsh

# 打开窗口，停在知识库外面；$1 是页面地址里多带的参数
at_door() {
  open_shell "?sources=all${1:-}"
  ab wait --fn "!!document.querySelector('.sb-nav [data-kb]')" >/dev/null 2>&1 || true
}
# 点 $1（选择器里头一个）；记下这一下拍没拍旧页的画（走动的过渡，walk 模块）
tap() {
  ab wait --fn "!!document.querySelector('$1')" >/dev/null 2>&1 || true
  ab eval "document.querySelector('$1').click(); window.__walked = !!document.querySelector('.kb-walk')" >/dev/null
}
# 每一页画出来以后都有的东西
tree=.kt-trunk
level='.kt-limb .kt-row'
topic='.tp-art h1'
entry='.kb-en h1'
original=.or-sheet
list=.kb-lib
waiting=.kb-wts
recent=.kb-feed
line=".kt-limb .kt-row:not([data-soft]):not(.kt-more)"
door='.sb-nav [data-kb]'

# 后台停着时点 $2 去 $1 那一页：说清连不上，能重试；后台起来以后自己画出 $3，不用点。$4 写了的，点下去时拍过一张旧页的画
gone_then_back() {
  # 一帧一帧盯着：那句话出来了，旧页的画还盖在上面的有几帧
  ab eval "window.__fakeShell.setOnline(false); window.__mixed = 0; window.__look = true; (function look() {
    if (document.querySelector('.list-pane .empty-state') && document.querySelector('.kb-walk')) window.__mixed++;
    if (window.__look) requestAnimationFrame(look); })()" >/dev/null
  tap "$2"
  expect "后台没开时进$1：说清连不上、之后会怎样，能重试，同一句话只说一遍，读屏念得到（防：空白一片，或说成「暂无内容」；上下两处说一样的话）" "$cut_off"
  check "后台没开时进$1：旧的那一页当场撤掉（防：旧页的树和线压在那句话上）" \
    "(() => { window.__look = false; return window.__mixed === 0 && (window.__walked || !'${4:-}'); })()"
  ab screenshot "$shots/情形-后台没开-$1.png" >/dev/null 2>&1
  ab eval "window.__sent = window.__fakeShell.sent.length; document.querySelector('.list-pane .empty-state button').click()" >/dev/null
  expect "后台没开时进$1，点「重试」：真的再问一回，没问到还是那句话（防：按钮是摆设）" \
    "window.__fakeShell.sent.slice(window.__sent).some((m) => m.type === 'request' && m.path.startsWith('/v1/knowledge')) && $cut_off"
  ab eval "window.__fakeShell.setOnline(true)" >/dev/null
  expect "后台起来以后：$1自己画出来了，不用点（防：写着会自动重新连接，其实一直停在那里）" "!!document.querySelector('$3') && !document.querySelector('.list-pane .empty-state')"
}
# 页面自己说清了连不上，顶上平常那一行提示就收着
cut_off="(() => { const e = document.querySelector('.list-pane .empty-state'), line = document.querySelector('.app-offline');
    return !!e?.closest('[role=status]') && ['无法连接后台', '后台恢复后会自动重新连接'].every((said) => e.textContent.split(said).length === 2)
      && [...e.querySelectorAll('button')].some((b) => b.textContent === '重试') && !line?.checkVisibility(); })()"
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

# 现在开着的这一页叫 $1：大窗口、最小窗口里各断一回再接上
steady_offline() {
  local size
  for size in 1440x900 520x400; do
    ab set viewport ${size%x*} ${size#*x} >/dev/null
    check "$1（$size）：看着时后台断了，那一行提示不压着字，底下的框整个露着，它来了走了别的一个像素不动（防：整页往下一跳，底下的框被挤出窗口）" "window.__text.offline()"
    [[ -n ${HIMIND_KN_SHOTS:-} ]] || continue
    ab eval "window.__fakeShell.setOnline(false)" >/dev/null
    ab wait --fn "!!document.querySelector('.app-offline')" >/dev/null 2>&1 || true
    ab screenshot "$shots/断开-$1-$size.png" >/dev/null 2>&1
    ab eval "window.__fakeShell.setOnline(true)" >/dev/null
    ab wait --fn "!document.querySelector('.app-offline')" >/dev/null 2>&1 || true
  done
  ab set viewport 1440 900 >/dev/null
}

if section 1 后台没开时的树和主题; then
ab set viewport 1440 900 >/dev/null
at_door
gone_then_back 整棵树 "$door" "$tree"
gone_then_back 一个主干 "$tree" "$level" 走
gone_then_back 一个主题 "$line" "$topic" 走
gone_then_back 一条收藏的原文 '.tp-src button.tp-from' "$original"
no_page_errors "知识库：后台没开时的树和主题"
fi

if section 2 后台没开时的列表; then
ab set viewport 1440 900 >/dev/null
at_door
tap "$door"
gone_then_back 列表 '[data-kb-row=d0000000005]' "$list"
gone_then_back 一份条目 .kb-tool-open "$entry"
gone_then_back 待归类 '[data-kb-row=waiting]' "$waiting"
gone_then_back 最近更新 '[data-kb-row=recent]' "$recent"
# 这两种要人去做点什么、或者说的是另一件事，页面自己没说，照旧写在顶上
ab eval "window.__fakeShell.setOnline(false)" >/dev/null
tap '[data-kb-row=d0000000003]'
expect "后台没开时换一张没取过的列表" "$cut_off"
for how in approval:登录项与扩展 restarting:正在重新启动; do
  ab eval "window.__fakeShell.setOnline(false, '${how%:*}')" >/dev/null
  expect "页面上说着连不上时，「${how#*:}」那一行照旧写着（防：连带藏掉，不知道要去系统设置里允许）" \
    "!!document.querySelector('.app-offline[data-${how%:*}]')?.checkVisibility() && document.querySelector('.app-offline').textContent.includes('${how#*:}')"
done
no_page_errors "知识库：后台没开时的列表"
fi

if section 3 正在取; then
ab set viewport 1440 900 >/dev/null
at_door
held_then_here 整棵树 "$door" "$tree"
held_then_here 一个主干 "$tree" "$level"
held_then_here 一个主题 "$line" "$topic"
held_then_here 一条收藏的原文 '.tp-src button.tp-from' "$original"
held_then_here 列表 '[data-kb-row=d0000000003]' .kb-op
held_then_here 一份条目 .kb-op-open "$entry"
held_then_here 待归类 '[data-kb-row=waiting]' "$waiting"
held_then_here 最近更新 '[data-kb-row=recent]' "$recent"
no_page_errors "知识库：正在取"
fi

if section 4 空着和原文变了; then
ab set viewport 1440 900 >/dev/null
at_door '&kbtree=none'
ab eval "$(cat $here/knowledgeTextHelpers.js)" >/dev/null
tap "$door"
expect "一个主题都没有：树那一页写着怎么开始（防：空白一片，不知道从哪来；细的在 knowledgeFirst.sh）" \
  "!!document.querySelector('.kt-first .kt-intro li') && !!document.querySelector('.kt-first .kt-next') && !document.querySelector('$tree')"
ab screenshot "$shots/情形-空的知识树.png" >/dev/null 2>&1
ab wait --fn "!document.querySelector('[data-playing]')" >/dev/null 2>&1 || true
steady_offline 空知识树
at_door '&kbquotes=old'
tap "$door"
tap "$tree"
tap "$line"
# 有两处依据的那一句：头一处的原文改过，第二处找不到了
tap '.tp-say[data-claim~=sk3m7qz0001]'
expect "收藏删了的来源：左边写着「原文已删」，照样点得开，去看当时存下的原话（防：以为什么都没留下；点开什么样在 knowledgeOriginal.sh）" \
  "[...document.querySelectorAll('.tp-src .tp-from[data-gone]')].some((el) => el.textContent.includes('原文已删') && el.tagName === 'BUTTON')"
expect "原文后来改过的那句：写着「原文已修改」，还点得过去（防：看着像原话，其实已经不是了）" \
  "[...document.querySelectorAll('.tp-proof blockquote')].some((el) => el.textContent.includes('原文已修改') && !!el.querySelector('p .tp-go'))"
expect "原文里找不到的那句：写明找不到，不给点（防：点过去落在不相干的地方）" \
  "[...document.querySelectorAll('.tp-proof blockquote')].some((el) => el.textContent.includes('原文中找不到此句') && !el.querySelector('p .tp-go'))"
ab screenshot "$shots/情形-原文变了.png" >/dev/null 2>&1
tap '.tp-say[data-claim~=sk3m7qz0004]'
expect "移出知识库的那一份：写着「已移出知识库」，标题点不动，字没有变淡（防：点进去是空的；整块变淡，字读不清）" \
  "(() => { const one = document.querySelector('.tp-proof blockquote[data-removed]');
     return !!one && one.textContent.includes('已移出知识库') && !one.querySelector('.tp-entry button') && getComputedStyle(one).opacity === '1'; })()"
check "「已移出知识库」几个字在一行里（防：折成两行，第二行缩在半当中）" "(() => {
  const tag = document.querySelector('.tp-proof blockquote[data-removed] small');
  return tag.getBoundingClientRect().height < 1.5 * parseFloat(getComputedStyle(tag).lineHeight); })()"
ab screenshot "$shots/情形-移出知识库.png" >/dev/null 2>&1
no_page_errors "知识库：空着和原文变了"
fi

if section 5 走到一半; then
to_kb
ab eval "window.__fakeShell.pause()" >/dev/null
tap "$tree"
check "走进一个主干，后台还没回话：点下去时拍了一张旧页的画（下一条才查得出东西）" "window.__walked"
tap '[data-kb-row=waiting]'
check "还没取到就换去别的页：旧页那张画当场撤掉（防：树压在新页上）" "!window.__walked && !document.querySelector('.kb-walk')"
ab eval "window.__fakeShell.resume()" >/dev/null
expect "回话到了：画出来的是后点的那一页" "!!document.querySelector('$waiting') && !document.querySelector('$level') && !document.querySelector('.kb-walk')"
to_page "$door" "$tree"
ab set media light reduced-motion >/dev/null
expect "后台浏览器照系统开了「减少动态效果」来" "matchMedia('(prefers-reduced-motion: reduce)').matches"
tap "$tree"
check "开了「减少动态效果」：直接换页，不拍旧页（防：关了动效还是有一张画盖着）" "!window.__walked"
expect "开了「减少动态效果」：那一页照样画得出来" "document.querySelectorAll('$level').length > 3 && !document.querySelector('.kb-walk')"
ab set media light >/dev/null
expect "检查完关掉「减少动态效果」" "!matchMedia('(prefers-reduced-motion: reduce)').matches"
no_page_errors "知识库：走到一半"
fi

if section 6 看着时断开的树、分支和找到的; then
to_kb "" knowledgeTextHelpers.js
steady_offline 知识树
to_page "$tree" "$level"
steady_offline 分支页
ab eval "document.querySelector('$tree') || document.querySelector('$door').click()" >/dev/null
ab wait --fn "!!document.querySelector('$tree') && !document.querySelector('.kb-walk')" >/dev/null 2>&1 || true
ab eval "$S.ask()" >/dev/null
ab wait --fn "document.activeElement === document.querySelector('.askbar[data-on] input')" >/dev/null 2>&1 || true
ab keyboard type 豆子 >/dev/null
to_page '.askbar-go' '.kb-fd-side [data-row]'
steady_offline 找到的
no_page_errors "知识库：看着时断开的树、分支和找到的"
fi

if section 7 看着时断开的更新和待归类; then
to_kb "" knowledgeTextHelpers.js
to_page '[data-kb-row=recent]' "$recent"
steady_offline 最近更新
to_page '[data-kb-row=waiting]' "$waiting"
steady_offline 待归类
no_page_errors "知识库：看着时断开的更新和待归类"
fi

# 查阅那一种看用户自己建的「小窍门」（地址带 &kbown）：自带的「知识点」没有自己的列表和条目页
if section 8 看着时断开的主题和小窍门; then
to_kb '&kbown' knowledgeTextHelpers.js
to_page "$tree" "$level"
to_page "$line" "$topic"
steady_offline 主题页
to_page '[data-kb-row=d0000000006]' .kb-wv
steady_offline 小窍门
no_page_errors "知识库：看着时断开的主题和小窍门"
fi

if section 9 看着时断开的条目页和提示词; then
to_kb '&kbown' knowledgeTextHelpers.js
to_page '[data-kb-row=d0000000006]' .kb-wv
to_page .kb-wv-src "$entry"
steady_offline 条目页
to_page '[data-kb-row=d0000000002]' .kb-card
steady_offline 提示词
no_page_errors "知识库：看着时断开的条目页和提示词"
fi
