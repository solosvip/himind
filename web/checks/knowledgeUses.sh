# 网页检查：主题页的「相关资源」（browserCheck.sh 拼进来跑，自己开页）。列着哪几样照 fakeKnowledgeUses.ts 数。
# 模板当场复制、工具当场打开、点名字进它自己那一页；不相干的移除，撤得回来；一个都没有时整节不在。
# 图顺手存一份（HIMIND_KN_SHOTS 指到哪就存哪）。每个 ✓ 后面写着它防什么问题。
shots=${HIMIND_KN_SHOTS:-$HIMIND_WEB_SHOTS}
mkdir -p $shots
U=window.__uses
source $here/lib/knowledgePages.zsh

# 走进一个主题，滚到这一节；$1 是窗口多大，$2 是页面地址里再带的参数，$3 是点哪一行（平时点写成了正文的）
to_uses() {
  to_kb "&kbpage=whole${2-}" knowledgeUsesHelpers.js
  ab set viewport ${1%x*} ${1#*x} >/dev/null
  to_page .kt-trunk '.kt-limb .kt-row'
  to_page ".kt-limb .kt-row${3:-:not([data-soft])}:not(.kt-more)" .tp-art
  ab eval "$U.q('.tp-uses') && $U.roll($U.q('.tp-uses'), 40)" >/dev/null
}
sent="window.__fakeShell.sent"
undo="$U.all('.toast-action').find((one) => one.textContent === '撤回')"
tools='冲煮计时小程序、菜谱换算尺、食材保质期看板'

if section 1 拿走就能用; then
for size in 1440x900 1100x700 520x400; do
  to_uses $size
  expect "相关资源（$size）：能照着填的、能打开的、能挑来写的各成一组，每组先列三个（防：看完一页，不知道手边有什么能直接用）" \
    "$U.listed() === '写作方法：一张表撑起一篇、先写读者最怕的那件事｜工具：$tools｜选题：上班前五分钟，冲得好一杯吗、豆子开封以后放哪里' || $U.listed()"
  check "相关资源（$size）：字不钻到按钮底下，右边都到边，没露全的才有「展开全文」（防：窗口一窄就叠在一起）" "$U.fits()"
  ab screenshot "$shots/知识库-相关资源-$size.png" >/dev/null 2>&1
done
to_uses 1440x900
check "目录里有这一节，不再有「知识库里的相关条目」（防：同一批条目在一页上列两遍）" \
  "($U.outline().includes('相关资源') && !$U.outline().includes('相关条目') && !$U.q('.tp-art').textContent.includes('知识库里的相关条目')) || $U.outline()"
ab eval "$U.button('先写读者最怕的那件事', '复制').click()" >/dev/null
expect "没露全的模板，「复制」拿走的是整段，说一句「已复制全文」（防：只复制到露着的那几行）" \
  "(() => { const text = $sent.filter((one) => one.type === 'copy').at(-1)?.text ?? '';
     return (text.startsWith('〔读者最怕的那件事〕') && text.endsWith('有没有变化。') && !!$U.all('.toast').find((one) => one.textContent.includes('已复制全文'))) || text; })()"
ab eval "$U.button('冲煮计时小程序', '打开').click()" >/dev/null
check "「打开」开的就是这样工具的网址，还停在这一页；没有网址的那样没有这颗按钮" \
  "$sent.filter((one) => one.type === 'open').at(-1)?.url === 'https://example.com/tool-0' && !!$U.q('.tp-uses') && !$U.button('食材保质期看板', '打开')"

ab eval "$U.button('先写读者最怕的那件事', '展开全文').click()" >/dev/null
expect "「展开全文」：就在这儿露出整段，按钮换成「收起」" "!!$U.button('先写读者最怕的那件事', '收起') && $U.fits()"
ab eval "$U.roll($U.button('先写读者最怕的那件事', '收起'), 60)" >/dev/null
check "读到底再点「收起」：按钮一直在鼠标底下（防：上面一收，整页跳走，找不到读到哪了）" \
  "$U.still(() => $U.button('先写读者最怕的那件事', '收起').click(), () => $U.q('.tp-tpl-more'))"
ab eval "$U.roll($U.q('.tp-uses'), 40)" >/dev/null
ab eval "$U.q('.tp-use-all').click()" >/dev/null
expect "「全部 5 个」：就地列全，按钮换成「收起」（防：多出来的看不到）" \
  "$U.all('.tp-use[data-use=open] li').length === 5 && $U.q('.tp-use-all').textContent === '收起'"

# 点名字进它自己那一页，再回来
ab eval "$U.roll($U.rowOf('色卡提取器'), 200)
  .then(() => { window.__top = $U.q('.tp-scroll').scrollTop; $U.q('.tp-use-open', $U.rowOf('色卡提取器')).click(); })" >/dev/null
expect "点名字：进它自己那一页（防：想看它是从哪条收藏来的，点了没反应）" \
  "document.querySelector('.kb-en h1')?.textContent.includes('色卡提取器') === true"
ab eval "document.querySelector('.list-pane [data-act=back], .list-pane .tb button[aria-label^=返回]').click()" >/dev/null
expect "按「返回」：还停在刚才那一行，列全的还是列全的（防：回来要从头找）" \
  "$U.all('.tp-use[data-use=open] li').length === 5 && Math.abs($U.q('.tp-scroll').scrollTop - window.__top) < 2"
ab eval "$U.q('.tp-use-all').click()" >/dev/null
expect "再点「收起」，又只列三个" "$U.all('.tp-use[data-use=open] li').length === 3"
no_page_errors "知识库：相关资源"
fi

if section 2 移除和撤回; then
to_uses 1440x900
check "「移除」平时不露出来" "getComputedStyle($U.q('.tp-use-drop', $U.rowOf('菜谱换算尺'))).opacity === '0'"
ab eval "$U.roll($U.rowOf('菜谱换算尺'), 300)" >/dev/null
at=$(ab eval "(() => { const r = $U.rowOf('菜谱换算尺').getBoundingClientRect();
  return Math.round(r.left + 200) + ' ' + Math.round(r.top + r.height / 2); })()" | tr -d '"')
ab mouse move ${=at} >/dev/null
expect "指着一行，它的「移除」出来，别的行没有（防：每行都挂着一颗，满眼都是按钮）" \
  "$U.all('.tp-use-drop').filter((one) => getComputedStyle(one).opacity === '1').map((one) => one.getAttribute('aria-label')).join() === '从相关资源中移除「菜谱换算尺」'"
check "移除一样：它往回收，补上来的同时往外长，底下的只挪一回（防：先往上缩再往下撑，来回跳）" \
  "$U.oneWay(() => $U.button('菜谱换算尺', '移除').click(), () => $U.q('.tp-use[data-use=pick]'))"
expect "它不在了，后面的补上来，「全部」少一个；告诉后台的是这一样、这一页（防：看着没了、其实没记下，下回又在）" \
  "(() => { const said = $sent.filter((one) => one.path === '/v1/knowledge/change').at(-1)?.body ?? '{}', { op, id, to } = JSON.parse(said);
     return ($U.listed().includes('工具：冲煮计时小程序、食材保质期看板、色卡提取器｜') && $U.q('.tp-use-all').textContent === '全部 4 个'
       && op === 'hide' && id.startsWith('e') && to.startsWith('n')) || $U.listed() + said; })()"
expect "更新记录里写着移除了哪一样" "$U.q('.tp-history li').textContent.includes('从「相关资源」移除「菜谱换算尺」')"
ab eval "$undo.click()" >/dev/null
expect "提示里点「撤回」：回到原来的位置（防：手一滑移掉的找不回来）" "$U.listed().includes('工具：$tools｜') && $U.q('.tp-use-all').textContent === '全部 5 个'"

ab eval "window.__fakeShell.online = false; $U.button('菜谱换算尺', '移除').click()" >/dev/null
expect "没存成：说一句，那一行放回来（防：看着没了、其实还在）" \
  "$U.listed().includes('工具：$tools｜') && $U.all('.toast').some((one) => one.textContent.includes('未能保存'))"
ab eval "window.__fakeShell.online = true" >/dev/null

# 一组里都移除了
ab eval "$U.button('上班前五分钟，冲得好一杯吗', '移除').click()" >/dev/null
expect "一组还剩一个时小标题还在" "$U.listed().endsWith('｜选题：豆子开封以后放哪里')"
ab eval "$U.button('豆子开封以后放哪里', '移除').click()" >/dev/null
expect "一组都移除了，小标题跟着走（防：剩一个空的小标题）" "!$U.listed().includes('选题')"
no_page_errors "知识库：移除相关资源"
fi

if section 3 什么时候不列; then
to_uses 1440x900 '&kbuses=one'
check "点了「移除」，一点点收起来才没（防：后台回得快，动作刚开始就被掐断，一整块一下子跳没）" \
  "$U.heights(() => $U.button('冲煮计时小程序', '移除').click(), () => $U.q('.tp-uses')).then((many) => many > 3 || many)"
expect "最后一样也移除了，整节和目录里那一行都没了（防：剩一个空标题）" "!$U.q('.tp-uses') && !$U.outline().includes('相关资源')"
check "撤回来的也是一点点长出来" "$U.heights(() => $undo.click(), () => $U.q('.tp-uses')).then((many) => many > 3 || many)"
expect "整节、目录里那一行都回来了" "$U.listed() === '工具：冲煮计时小程序' && $U.outline().includes('相关资源')"
ab set media light reduced-motion >/dev/null
check "系统开了「减少动态效果」：直接换，不慢慢收" \
  "$U.heights(() => $U.button('冲煮计时小程序', '移除').click(), () => $U.q('.tp-uses')).then((many) => (many === 2 && !$U.q('.tp-uses')) || many)"
ab set media light >/dev/null
expect "检查完关掉「减少动态效果」" "!matchMedia('(prefers-reduced-motion: reduce)').matches"

to_uses 1440x900 '&kbuses=none'
check "一样都没有：没有这一节，目录里也没有" "!$U.q('.tp-uses') && !$U.outline().includes('相关资源')"
to_uses 1440x900 '' '[data-soft]'
expect "还没写成正文的主题，能直接用的照样列着（防：非得等 AI 写完才看得到）" "$U.listed().includes('工具：$tools｜')"
no_page_errors "知识库：什么时候不列相关资源"
fi
