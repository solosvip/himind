# 网页检查：公众号原版外面那一圈（公众号这条线第 18 张，样子照第 12 张小样；browserCheck.sh 拼进来跑）。
# 没存下原版的先看正文、上面一行写明白、带「打开原文」；付费文章标明只存了试读部分；都有的什么都不写、不占地方；
# 整个详情的底色跟着文章标题背后的颜色（太深的不跟），贴到分隔线为止，换到别的来源换回窗口的纸。
# 存下了什么由假外框答（window.__fakeShell.articles）。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__at = (() => {
  const S = window.__shell, F = () => window.__fakeShell;
  // 换篇时旧的那份在原处淡出（detail-ghost），只认正在用的
  const body = () => S.$('.detail-pane .detail-body:not(.detail-ghost)');
  const one = (selector) => body()?.querySelector(selector) ?? null;
  const all = (selector) => [...(body()?.querySelectorAll(selector) ?? [])];
  const page = () => one('.original-page');
  const opened = () => Number(S.$('.list-pane [data-row=article][data-selected]')?.dataset.itemId ?? 0);
  const item = (id = opened()) => F().items.find((x) => x.id === id);
  const box = (selector) => one(selector).getBoundingClientRect();
  const near = (a, b) => Math.abs(a - b) <= 0.5;
  // 这一篇存下了什么换一种，说它变了（和后台推来的一样），详情重新问
  const save = (saved) => { F().articles.set(opened(), saved); F().refresh(opened(), item().lead); };
  const notes = () => all('.original-note').map((x) => x.textContent.trim());
  // 工具栏两头的按钮：正文左右和它们对齐
  const edges = (e) => {
    const s = getComputedStyle(e), b = e.getBoundingClientRect();
    return { left: b.left + parseFloat(s.paddingLeft), right: b.right - parseFloat(s.paddingRight), bottom: b.bottom };
  };
  const bar = () => edges(S.$('.detail-pane .tb'));
  const inside = (selector) => edges(one(selector));
  // 原版正文那一栏在窗口里的左边
  const column = () => box('.original-page').left + page().contentDocument.getElementById('js_content').getBoundingClientRect().left;
  // 原版换一种底色：真文章的底色一开始就在，这里半路换，让内容高一点点，框才重新报
  let extra = 40;
  const tint = (color) => {
    const d = page().contentDocument;
    d.body.style.background = color;
    d.querySelector('.rich_media_area_primary_inner').style.paddingBottom = `${(extra += 1)}px`;
  };
  const pane = () => S.$('.detail-pane');
  const ground = () => getComputedStyle(pane().querySelector('.scroller')).backgroundColor;
  // 底色往左盖到分隔线底下：多盖多宽
  const bleed = () => getComputedStyle(pane()).boxShadow;
  const plain = () => pane().dataset.kind !== 'page' && ['--page-bg', '--paper-layer'].every((name) => !pane().style.getPropertyValue(name));
  const fits = () => ['.original-above', '.article-text'].every((q) => one(q).scrollWidth <= one(q).clientWidth);
  const picture = new URL('../pages/图片/2.webp', location.href).href;
  const text = `# 正文自己的标题\n\n第一段**重点**。\n\n## 小节\n\n![](${picture})\n\n[一个链接](https://example.com/a)\n`;
  return { one, all, page, opened, item, box, near, save, notes, bar, inside, column, tint, ground, bleed, plain, fits, text };
})();
JS
)" >/dev/null
A=window.__at
expect "侧栏里有公众号（来源名单从后台回来才画，别早点一步）" "!!document.querySelector('.sb-nav [data-source=wechat]')"
ab eval "$S.\$('.sb-nav [data-source=\"wechat\"]').click()" >/dev/null
expect "原版存下了、不是试读：只有原版，上面不多一行、不占地方（防：每篇都空出一条）" \
  "$A.page()?.hasAttribute('data-sized') && !$A.one('.original-above') && !$A.one('.article-text') \
&& $A.near($A.box('.original-page').top, $A.bar().bottom)"

# —— 付费文章只存了试读
ab eval "$A.save({ trial: true })" >/dev/null
expect "付费文章：原版照看，上面一行写明只存了试读部分，带「打开原文」（防：读到一半没了，以为没存全）" \
  "$A.notes().join() === '付费文章，仅保存了试读部分打开原文' && !!$A.page()"
check "那一行的左边和原版的正文对齐（防：和标题错开一两像素）" \
  "$A.near($A.inside('.original-above').left, $A.column())"
ab eval "$A.one('.original-note button').click()" >/dev/null
check "点「打开原文」：交给外框在浏览器打开这一篇（防：按钮点了没反应）" \
  "window.__fakeShell.sent.filter((m) => m.type === 'open').at(-1)?.url === $A.item().url"

# —— 没有原版
ab eval "$A.save({ original: false, text: $A.text })" >/dev/null
expect "没存下原版：换成正文，上面写明白（防：详情一块空白）" \
  "$A.notes().join() === '未保存原版，当前显示正文打开原文' && !$A.page() && $A.one('.article-text .md-img')?.naturalWidth > 0"
check "标题是这一篇的、只写一遍，下面是公众号和时间（防：正文自己的大标题又排一遍）" \
  "$A.one('.article-text-title').textContent === $A.item().article.title && !$A.one('.article-text').textContent.includes('正文自己的标题') \
&& $A.one('.article-text-facts').textContent.startsWith($A.item().author_name + ' · ')"
check "那一行、标题、正文、最底下那一条，左右都和工具栏对齐（防：一块缩进一块不缩进）" \
  "(() => { const b = $A.bar(); return $A.near($A.inside('.original-above').left, b.left) && $A.near($A.box('.article-text-title').left, b.left) \
&& $A.near($A.box('.info-bar').left, b.left) && $A.near($A.box('.info-bar').right, b.right); })()"
ab eval "$A.one('.article-text a').click()" >/dev/null
check "正文里的链接用浏览器打开（防：窗口自己跳走）" "window.__fakeShell.sent.filter((m) => m.type === 'open').at(-1)?.url === 'https://example.com/a'"
ab eval "$A.save({ original: false, trial: true, text: $A.text })" >/dev/null
expect "没有原版、又只有试读：两句都说，「打开原文」只给一个（防：一行里两个一样的按钮）" \
  "$A.notes().length === 2 && $A.all('.original-note button').length === 1"
ab eval "$A.save({ original: false, text: null })" >/dev/null
expect "正文也没有：说清楚两样都没有，标题、最底下那一条还在（防：说「当前显示正文」却什么都没有）" \
  "$A.notes().join() === '未保存原版和正文打开原文' && !!$A.one('.article-text-title').textContent && !!$A.one('.info-bar')"
ab eval "$A.save({})" >/dev/null
expect "插件又存了一回、有原版了：自己换成原版（防：要关掉再点开）" "$A.page()?.hasAttribute('data-sized') && !$A.one('.original-above')"

# —— 铺满：整个详情的底色跟着文章
# 底色换的时候是淡进来的（--dur-swap），等它停稳再比：CI 慢半拍，立刻比正好比到淡了一半的颜色
expect "白底的文章：整个详情是白的" "$A.ground() === 'rgb(255, 255, 255)'"
ab eval "$A.tint('rgb(243, 226, 192)')" >/dev/null
expect "米色的文章：整个详情跟着是米色，左边一直盖到分隔线（防：原版一块米色、四周一圈白）" \
  "$A.ground() === 'rgb(243, 226, 192)' && $A.bleed().startsWith('rgb(243, 226, 192) ' + -$S.px('--block-inset') / 2 + 'px 0px')"
ab eval "$A.tint('rgb(30, 34, 44)')" >/dev/null
expect "深底的文章不跟，照窗口的纸（防：himind 自己的深色字铺在深底上看不见）" "$A.ground() === 'rgba(0, 0, 0, 0)'"
ab eval "$A.tint('rgb(243, 226, 192)')" >/dev/null
expect "换回米色" "$A.ground() === 'rgb(243, 226, 192)'"
ab eval "$S.\$('.sb-nav [data-source=\"x\"]').click()" >/dev/null
expect "换到推文：详情换回窗口的纸（防：推文也染成上一篇的底色）" \
  "$A.plain()"

# —— 窄窗口：那一行放不下就折行，不顶出去
ab eval "$S.\$('.sb-nav [data-source=\"wechat\"]').click()" >/dev/null
expect "回到公众号" "!!$A.page() && $A.opened() > 0"
ab eval "$A.save({ original: false, trial: true, text: $A.text })" >/dev/null
for width in 1100 960; do
  ab set viewport $width 900 >/dev/null
  expect "窗口 $width 宽：那一行、正文都不横着出去（防：窄了字压到窗口边）" \
    "$A.notes().length === 2 && $A.fits() && $A.near($A.inside('.original-above').left, $A.bar().left)"
done
ab set viewport 1440 900 >/dev/null
no_page_errors "公众号正文和说明"
