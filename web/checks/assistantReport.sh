# 网页检查：助手写的报告（助手第 06 张；browserCheck.sh 拼进来跑，自己开页，用 open_shell 和 $S）。
# 名单、一份报告、右边那一列来源、点小数字打开那句、换上一处下一处、删掉和撤销（1）；正在写的一步步出来、走开了不拽、停下（2）；
# 窗口窄时来源在最后、图和视频、空着的、后台没开（3）；让助手改一段：只动选中的那一步、一处处撤（4）；
# 改名、废纸篓：放回、彻底删除、清空（5）。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
report_tools=$(cat <<'JS'
window.__rp = (() => {
  const S = window.__shell, F = window.__fakeShell;
  const box = (el) => { const r = el.getBoundingClientRect(); return { x: r.left, y: r.top, w: r.width, h: r.height, right: r.right, bottom: r.bottom }; };
  const side = () => S.$('.sb-nav [data-assistant]').click();
  const rows = () => S.$$('.rp-list-page .rp-row'), recent = () => S.$$('.sb-scope [data-report-row]');
  const page = () => S.$('.rp'), head = () => S.$('.rp > h1')?.textContent ?? null, meta = () => S.$('.rp-meta')?.textContent ?? '';
  const blocks = () => S.$$('.rp-block').map((one) => one.firstElementChild.tagName.toLowerCase());
  const cites = () => S.$$('.rp-body .rp-cite'), lit = () => S.$('.rp-cite[aria-pressed="true"]')?.dataset.cite ?? null;
  const beside = () => S.$$('.detail-rest:not([inert]) .rp-source'), below = () => S.$$('.rp .rp-source');
  const marked = () => [...(CSS.highlights.get('search-hit') ?? [])].map(String).join('');
  const seat = () => S.$('.detail-pane')?.innerText.match(/\d+ \/ \d+/)?.[0] ?? null;
  const tool = (label) => S.$('.list-pane .tb [aria-label="' + label + '"]');
  const menu = () => S.$$('.menu:not([data-leaving]) .menu-item'), toast = () => S.$$('.toast:not([data-leaving])').at(-1);
  const press = (code, key) => document.activeElement.dispatchEvent(new KeyboardEvent('keydown', { key, code, bubbles: true, cancelable: true }));
  // 在底下的框里说一句
  const say = (text) => {
    const input = S.$('.askbar input');
    // 展开着时 ⌘J 是收起来
    if (S.$('.askbar[data-open]')) input.focus();
    else window.dispatchEvent(new KeyboardEvent('keydown', { key: 'j', code: 'KeyJ', metaKey: true, bubbles: true, cancelable: true }));
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(input, text);
    input.dispatchEvent(new Event('input', { bubbles: true })); };
  const send = () => S.$('.askbar input').dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', bubbles: true, cancelable: true }));
  const grey = () => S.$('.askbar input').placeholder, last = () => F.assistant.talk.at(-1);
  const go = (source) => S.$('.sb-nav [data-source="' + source + '"]').click();
  // 改一段：一步步的字、选中一块开头的几个字、变淡的那几处、这份报告现在的字
  const steps = () => S.$$('.rp-body ol > li').map((one) => one.textContent), faded = () => S.$$('.rp-body [data-changing]');
  const select = (el) => { const range = document.createRange(), node = document.createTreeWalker(el, NodeFilter.SHOW_TEXT).nextNode();
    range.setStart(node, 0); range.setEnd(node, 6); getSelection().removeAllRanges(); getSelection().addRange(range); };
  const pill = () => S.$('.rp-pick'), words = () => S.$('.rp-body').textContent;
  // 改名、废纸篓：在一行上点右键、菜单里点一项、小面板里换个名字、确认框里点一颗；废纸篓里的几行
  const ctx = (el) => { const { x, y } = box(el);
    el.dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: x + 40, clientY: y + 12 })); };
  const pick = (label) => menu().find((one) => one.textContent === label).click(), field = () => S.$('.name-panel input');
  const name = (text) => {
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(field(), text);
    field().dispatchEvent(new Event('input', { bubbles: true })); };
  const save = () => field().dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', bubbles: true, cancelable: true }));
  const answer = (label) => S.$$('.confirm button').find((one) => one.textContent === label).click();
  const names = (all) => all.map((one) => (one.querySelector('b') ?? one).textContent).join(), binned = () => S.$$('[data-binned]');
  const bin = () => S.$('.sb-scope [data-bin-row]'), act = (row, label) => [...row.querySelectorAll('button')].find((one) => one.textContent === label).click();
  return { F, box, side, rows, recent, page, head, meta, blocks, cites, lit, beside, below, marked, seat, tool, menu, toast, press, say, send, grey, last, go,
    steps, faded, select, pill, words, ctx, pick, field, name, save, answer, names, binned, bin, act };
})();
true
JS
)
R=window.__rp
# 打开一页，装上小工具，进助手那一页
open_reports() {
  open_shell "$1"
  ab eval "$report_tools; $R.side()" >/dev/null
  expect "（到助手那一页）" "$S.title() === '写过的报告' && !$S.animating() || $S.title()"
}

if section 1 名单、一份报告; then
open_reports "?sources=all&projects=12&prompts=12&films=6"
check "写过的几份，新的在前：题目、开头那段答、哪天用了几条，停下的写明（防：名单里只有题目，认不出是哪份）" "(() => {
  const rows = $R.rows(), words = rows.map((one) => one.textContent);
  return rows.length === 3 && words[0].includes('把录音交给 AI 整理') && words[0].includes('先看录音拿来做什么') && /用了 9 条/.test(words[0])
    && words[2].includes('写到一半停下了') && !words.join().includes('[[') || JSON.stringify(words); })()"
check "侧栏「助手」亮着，下面写着一共几份、列着这几份（防：找不到以前写的）" "$S.\$('.sb-nav [data-assistant]').hasAttribute('aria-current') \
  && $S.\$('.sb-scope [data-scope=\"\"]:not([data-check-row])').textContent === '写过的报告3' && $R.recent().length === 3"
ab eval "$S.slotKey(4)" >/dev/null
expect "（⌘4 到 GitHub）" "$S.title() === '全部项目'"
ab eval "$S.slotKey(3)" >/dev/null
expect "⌘3 回到助手" "$S.title() === '写过的报告' && !$S.animating()"
ab eval "$R.rows()[0].click()" >/dev/null
expect "点一份：题目、先答、比一比的表、一步步、图、没弄清的，照这个先后" "$R.head() === '把录音交给 AI 整理，有哪几种做法'
  && $R.blocks().join().startsWith('p,h2') && $R.blocks().includes('ol') && !!$S.\$('.rp-body table') && $R.meta().includes('用了 9 条') || $R.blocks().join()"
expect "右边一列是凭哪几条写的，号和正文里的一样，照知识库、收藏、GitHub、提示词分开（防：正文写 2，右边第二条是别的）" "(() => {
  const list = $R.F.reports.list[0].sources, rows = $R.beside();
  return $S.detail() === 'split' && rows.length === 9 && rows.every((row, at) => row.querySelector('.rp-source-n').textContent === String(at + 1))
    && $S.\$\$('.detail-rest h3').map((one) => one.textContent).join() === '知识库,收藏,GitHub,提示词' && $S.\$('.detail-rest .tb').textContent === '来源9'
    && rows[1].textContent.includes(list[1].item.author_name) || rows.length; })()"
check "工具栏上先不写题目（题目就在下面），侧栏里这一份亮着（防：同一个题目上下写两遍）" "$S.\$('.list-pane .tb').dataset.title === 'later' \
  && $R.recent()[0].hasAttribute('aria-current')"
check "小数字和前面的字、后面的标点连着（防：句号、小数字单独落到下一行）" "$S.\$\$('.rp-glue').length > 5 \
  && $S.\$\$('.rp-glue').every((one) => getComputedStyle(one).whiteSpace === 'nowrap' && one.textContent.length > 1)"

# 点小数字
ab eval "$R.cites()[0].click()" >/dev/null
expect "点一颗小数字：右边打开那条收藏、标黄那句原话，这一颗亮着，写着是第几处（防：只打开那条，还要自己找是哪一句）" "(() => {
  const [, key, quote] = $R.F.reports.list[0].blocks[0].text.match(/\[\[([^|]+)\|([^\]]+)\]\]/);
  const source = $R.F.reports.list[0].sources.find((one) => one.key === key);
  return $S.detail() === 'split' && $R.lit() === '0' && $R.marked() === quote && $R.seat() === '1 / 5'
    && $S.\$('.detail-pane').textContent.includes(source.item.author_name) || JSON.stringify([$R.lit(), $R.marked(), quote, $R.seat()]); })()"
check "报告还在左边，读到哪没动" "$R.head() !== null && $S.\$('.list-pane .scroller').scrollTop === 0"
ab eval "$R.press('KeyJ', 'j')" >/dev/null
expect "J：到这一条被引的下一处，亮的那颗跟着换（防：一条被引了五回，只看得到头一回）" "$R.lit() === '2' && $R.seat() === '2 / 5' || JSON.stringify([$R.lit(), $R.seat()])"
ab eval "$R.press('KeyK', 'k')" >/dev/null
expect "K：退回上一处" "$R.lit() === '0' && $R.seat() === '1 / 5'"
ab eval "$S.press('Escape')" >/dev/null
expect "Esc：关掉那条，右边又是来源那一列，报告还在（防：把整份报告关了）" "$R.beside().length === 9 && $R.lit() === null && $R.head() !== null && $S.detail() === 'split'"
ab eval "$R.beside()[1].click()" >/dev/null
expect "从右边那一列点同一条：打开它，没有「第几处」（防：上回点的那颗小数字还亮着，那句话却没标出来）" "!$R.beside().length && $R.seat() === null && $R.lit() === null && !$S.animating()"
ab eval "$S.press('Escape')" >/dev/null
expect "（关掉）" "$R.beside().length === 9 && !$S.animating()"
# 滚完当场就点走：机器一慢，滚动的那一声还没到，页面已经换了
ab eval "$S.\$('.list-pane .scroller').scrollTop = 300; $R.beside()[0].click()" >/dev/null
expect "来源里点知识库的一个主题：到它那一页（防：点了没反应）" "!!$S.\$('.tp-art h1')"
ab eval "$S.navKey('back')" >/dev/null
expect "「‹」退回报告，还在刚才读到的地方（防：看一眼来源，长报告又从头找）" "$R.head() !== null && $R.beside().length === 9 \
  && $S.\$('.list-pane .scroller').scrollTop === 300 || $S.\$('.list-pane .scroller').scrollTop"
ab eval "$S.\$('.list-pane .scroller').scrollTop = 0" >/dev/null

# 复制、移到废纸篓
ab eval "$R.tool('复制全文').click()" >/dev/null
expect "复制全文：出处写成 [2]，最后列着是哪几条（防：粘出去是一堆 [[…]]）" "(() => { const text = $S.sentLast('copy')?.text ?? '';
  return text.startsWith('# 把录音交给 AI 整理') && text.includes('[2]') && text.includes('## 来源') && !text.includes('[[') || text.slice(0, 80); })()"
ab eval "$S.holdToasts(); $R.tool('更多').click()" >/dev/null
expect "（更多里有「移到废纸篓」；没改过的不列撤销）" "$R.menu().map((one) => one.textContent).join() === '重命名,在访达中显示,移到废纸篓'"
ab eval "$R.menu()[2].click()" >/dev/null
expect "移到废纸篓：回到名单，少了这一份，能撤销（防：停在一页打不开的报告上）" "$S.title() === '写过的报告' && $R.rows().length === 2 && $R.recent().length === 2
  && $R.toast()?.textContent.includes('已将报告「把录音交给 AI 整理，有哪几种做法」移到废纸篓') === true || $S.title()"
ab eval "[...$S.\$\$('.toast:not([data-leaving]) button')].find((one) => one.textContent === '撤销').click()" >/dev/null
expect "撤销：又回来了，还在最上面" "$R.rows().length === 3 && $R.rows()[0].textContent.includes('把录音交给 AI 整理')"
ab eval "$S.ask()" >/dev/null
expect "在这一页按 ⌘F：搜全部，不放一颗空的来源（防：框里多一颗「助手」，什么都搜不到）" "!!$S.\$('.askbar[data-on]') && !$S.\$('.askbar-chip')"
ab eval "$S.\$('.askbar input').dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', bubbles: true, cancelable: true }))" >/dev/null
no_page_errors "助手的报告：名单、一份"
fi

if section 2 正在写的; then
open_shell "?sources=all&projects=12&prompts=12&films=6"
ab eval "$report_tools; $R.F.ai.uses.assistant = 'm00000002'; $pace.hold('assistant'); $R.say('把录音怎么整理写成报告')" >/dev/null
expect "（打好了，回车是交给助手）" "$S.\$('.askbar-does')?.textContent === '交给助手'"
ab eval "$R.send()" >/dev/null
expect "（在想，还在原来那一页）" "$R.grey() === '正在思考' && $S.title() === '全部推文'"
ab eval "$pace.step('assistant')" >/dev/null
expect "开始写了：自己换到报告那一页看着它写，框里写着在做什么（防：等上半分钟，不知道写到哪、写完去哪找）" "$R.head() !== null && $R.meta() === '正在撰写'
  && $R.grey() === '正在撰写报告' && !!$S.\$('.rp-wait') && !$S.\$('.askbar[data-open]') || JSON.stringify([$R.meta(), $R.grey()])"
check "正在写的：复制、更多先不出；右边列着找到的全部，不写号（防：号先写了，写完又全变）" "!$R.tool('复制全文') && !$R.tool('更多') && $R.beside().length > 9 \
  && !$S.\$('.detail-rest:not([inert]) .rp-source-n')"
ab eval "$pace.step('assistant'); $pace.step('assistant'); $pace.step('assistant')" >/dev/null
expect "写好一块出一块；出处还没核对，只是一个点，点不了（防：编的话也有个能点的数字）" "$R.blocks().length === 3 && $S.\$\$('.rp-dot').length > 3 && !$R.cites().length || $R.blocks().join()"
check "侧栏最上面多了这一份，前面有颗小点" "$R.recent().length === 4 && !!$R.recent()[0].querySelector('.status-dot') && $R.recent()[0].hasAttribute('aria-current')"
ab eval "$pace.release('assistant')" >/dev/null
expect "写完：小数字能点，右边只留用到的几条，框里说写好了（防：写完了还转着）" "$R.cites().length > 10 && $R.beside().length === 9 && !!$R.tool('复制全文') \
  && $R.meta().includes('用了 9 条') && $R.grey().startsWith('写好了，用了 9 条') || JSON.stringify([$R.meta(), $R.grey()])"

# 走开了不拽
ab eval "$R.go('reddit')" >/dev/null
expect "（到 Reddit）" "$S.title().startsWith('全部帖子') && !$S.animating()"
ab eval "$pace.hold('assistant'); $R.say('写成报告')" >/dev/null
expect "（打好了）" "$S.\$('.askbar-does')?.textContent === '交给助手'"
ab eval "$R.send()" >/dev/null
expect "（在想）" "$R.grey() === '正在思考'"
ab eval "$R.go('wechat')" >/dev/null
expect "（换到公众号）" "$S.title().startsWith('全部文章') && !$S.animating()"
ab eval "$pace.release('assistant')" >/dev/null
expect "写的时候人已经走开：写完也不拽回来，框里说写好了（防：正看着别的，页面自己跳走）" "$R.last().state === 'done' && $S.title().startsWith('全部文章') \
  && $R.grey().startsWith('写好了') || JSON.stringify([$S.title(), $R.grey()])"
ab eval "$S.\$('.askbar-more').click()" >/dev/null
expect "展开看：写好的那份列在下面" "$S.\$\$('.askbar[data-open] .ask-ref').at(-1)?.textContent.includes('把录音交给 AI 整理') === true && !$S.animating()"
ab eval "$S.\$\$('.askbar[data-open] .ask-ref').at(-1).click()" >/dev/null
expect "点它就到那份报告" "$R.head() !== null && $R.recent()[0].hasAttribute('aria-current')"

# 停下
ab eval "$pace.hold('assistant'); $R.say('第三回写成报告')" >/dev/null
expect "（打好了）" "$S.\$('.askbar-does')?.textContent === '交给助手'"
ab eval "$R.send()" >/dev/null
expect "（在想）" "$R.last().said === '第三回写成报告'"
ab eval "$pace.step('assistant'); $pace.step('assistant'); $pace.step('assistant')" >/dev/null
expect "（写了两块）" "$R.blocks().length === 2 && $R.meta() === '正在撰写'"
ab eval "$S.\$('.askbar-stop').click()" >/dev/null
expect "停下：写好的留着，写明写到一半停下了、写好的那些用了几条，能删（防：停一下，写好的也没了）" "$R.meta().includes('用了 2 条 · 写到一半停下了') \
  && $R.blocks().length === 2 && !!$R.tool('更多') || $R.meta()"
ab eval "$pace.release('assistant')" >/dev/null
no_page_errors "助手的报告：正在写的"
fi

if section 3 窄的、空着的、没开的; then
ab set viewport 1000 800 >/dev/null
open_reports "?sources=all&projects=12&prompts=12&films=6"
ab eval "$R.rows()[0].click()" >/dev/null
expect "窗口窄、放不下两栏：来源列在正文最后，正文不挤成一条（防：来源没处看）" "$S.detail() === 'none' && $R.below().length === 9 && $R.box($R.page()).w >= 560 || $R.box($R.page()).w"
ab eval "$R.cites()[0].click()" >/dev/null
expect "点小数字：那条盖上来看" "$S.detail() !== 'none' && $R.seat() === '1 / 5' && $R.marked() !== '' && !$S.animating()"
ab eval "$S.press('Escape')" >/dev/null
expect "Esc 回到报告" "$S.detail() === 'none' && $R.head() !== null"
for width in 1000 760 560; do
  ab set viewport $width 800 >/dev/null
  expect "$width 宽：字、图、表都不出这一栏，表格自己横着滚（防：右边被切掉）" "(() => { const scroller = $S.\$('.list-pane .scroller'), page = $R.box($R.page());
    const out = [...$R.page().querySelectorAll('p, h1, h2, li, figure, .rp-source')].filter((one) => $R.box(one).right > page.right + 0.5);
    return scroller.scrollWidth <= scroller.clientWidth && !out.length || JSON.stringify([scroller.scrollWidth, scroller.clientWidth, out.length]); })()"
done
ab set viewport 1440 900 >/dev/null
expect "（放宽了，右边那一列回来）" "$R.beside().length === 9 && !$R.below().length && !$S.animating()"
ab eval "$S.\$('.rp-play').closest('button').scrollIntoView({ block: 'center' }); true" >/dev/null
expect "（那段视频露出来了，几张图一样高）" "(() => {
  const row = $S.\$('.rp-play').closest('.rp-shots, .rp-figures, figure').parentElement;
  const all = [...row.querySelectorAll('.rp-shot')].map((one) => Math.round($R.box(one).h));
  return all.length === 3 && Math.max(...all) - Math.min(...all) <= 1 || all.join(); })()"
ab eval "$S.\$('.rp-play').closest('button').dispatchEvent(new PointerEvent('pointerover', { bubbles: true }))" >/dev/null
expect "指着视频就放（防：要点开原文才看得到在讲什么）" "!!$S.\$('.rp-live')"
ab eval "$S.\$('.rp-play').closest('button').dispatchEvent(new PointerEvent('pointerout', { bubbles: true }))" >/dev/null
expect "挪开就停" "!$S.\$('.rp-live')"
check "点图是去看它那条，不是放大（念出来写着「打开出处」）" "$S.\$('.rp-play').closest('button').getAttribute('aria-label').endsWith('，打开出处')"

# 短的那份：带一条已经删了的
ab eval "$R.recent()[1].click()" >/dev/null
expect "收藏后来删了：报告还在，那一条写着原内容已删除，点不开（防：点了跳去一页空的）" "$R.head() === '手冲发酸，先改哪一样' && $R.beside().length === 3 \
  && $R.beside()[2].textContent.includes('原内容已删除') && $R.beside()[2].getAttribute('aria-disabled') === 'true' \
  && $R.cites().at(-1).getAttribute('aria-disabled') === 'true'"
ab eval "$R.cites().at(-1).click(); $R.beside()[2].click()" >/dev/null
check "点它没有动静" "$S.detail() === 'split' && $R.beside().length === 3 && $R.lit() === null"

# 后台没开
ab eval "window.__fakeShell.setOnline(false); $R.recent()[2].click()" >/dev/null
expect "后台没开时点一份没看过的：说连不上，只说一遍（防：一页空白）" "$S.\$('.list-pane .scroller').innerText.split('无法连接后台').length === 2 && $R.head() === null && $S.detail() === 'none'"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
expect "又连上了：自己打开" "$R.head() === '出门几天，盆里的花谁来浇' && $R.meta().includes('写到一半停下了')"
no_page_errors "助手的报告：窄的、没开的"

open_shell "?empty"
ab eval "$report_tools; $R.side()" >/dev/null
expect "一份都没写过：说怎么让它写，给一颗按钮（防：一页空白，不知道这一页干什么用）" "$S.\$('.list-pane .empty-state')?.textContent.includes('还没有报告') === true && !$R.rows().length"
ab eval "$S.\$('.list-pane .empty-state button').click()" >/dev/null
expect "点「提问」：光标到底下的框里" "!!$S.\$('.askbar[data-on]') && document.activeElement === $S.\$('.askbar input')"
no_page_errors "助手的报告：空着的"
fi

if section 4 改一段; then
open_reports "?sources=all&projects=12&prompts=12&films=6"
ab eval "$R.F.ai.uses.assistant = 'm00000002'; $R.rows()[0].click()" >/dev/null
expect "（打开一份）" "$R.steps().length === 3 && !$S.animating()"
ab eval "window.__was = $R.steps(); window.__all = $R.words(); $R.select($S.\$\$('.rp-body ol > li')[1])" >/dev/null
expect "选中几个字：旁边浮出「修改这一段」，不压着选中的字，也不出窗口（防：不知道能改、挡住正在看的字）" "(() => {
  const pill = $R.pill() && $R.box($R.pill()), at = getSelection().getRangeAt(0).getBoundingClientRect();
  return !!pill && $R.pill().textContent.startsWith('修改这一段') && (pill.bottom <= at.top || pill.y >= at.bottom)
    && pill.x >= 0 && pill.right <= innerWidth || JSON.stringify(pill); })()"
ab eval "$pace.hold('assistant'); $R.pill().click()" >/dev/null
expect "点了：光标到底下的框里，选中的字成了一颗胶囊，列着几句能说的（防：点了不知道该写什么）" "document.activeElement === $S.\$('.askbar input') \
  && window.__was[1].startsWith($S.\$('.askbar-chip')?.textContent ?? '没有') \
  && $S.\$\$('.askbar-row').map((one) => one.textContent).join() === '这里再细一点,请核对这一段的原文,改得简短一些'"
ab eval "$S.\$\$('.askbar-row')[0].click()" >/dev/null
expect "（在想，正文还没动）" "$R.grey() === '正在思考' && !$R.faded().length"
ab eval "$pace.step('assistant')" >/dev/null
expect "在改：只有选中的那一步变淡，别的几步照看，框里写着在做什么（防：改一步，整串都变淡看不了）" "$R.faded().length === 1 && $R.faded()[0].textContent === window.__was[1] \
  && $R.faded()[0].tagName === 'LI' && $R.grey() === '正在修改报告' || JSON.stringify([$R.faded().length, $R.grey()])"
check "交过去的带着是哪一份、选中的字和那一段（防：别处也有这几个字，改到别处去）" "(() => { const place = $R.F.assistant.places.at(-1);
  return place.report === 3 && window.__was[1].startsWith(place.quote) && window.__was[1].startsWith(place.passage.slice(0, 20)) || JSON.stringify(place); })()"
ab eval "$R.tool('更多').click()" >/dev/null
expect "正在改的时候「更多」里没有撤销" "$R.menu().map((one) => one.textContent).join() === '重命名,在访达中显示,移到废纸篓'"
ab eval "document.activeElement.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', bubbles: true, cancelable: true }))" >/dev/null
expect "（菜单关了）" "!$R.menu().length"
ab eval "$pace.step('assistant')" >/dev/null
expect "改好：只有那一步换了字，框里说改好了、能撤销（防：别的句子也被改了一遍）" "(() => { const now = $R.steps(), was = window.__was;
  return now.length === 3 && now[0] === was[0] && now[2] === was[2] && now[1] !== was[1] && now[1].startsWith(was[1].slice(0, 12)) && !$R.faded().length
    && $R.grey() === '改好了这一段。' && !!$S.\$('.askbar-undo') || JSON.stringify([now, $R.grey()]); })()"
ab eval "$S.\$('.askbar-undo').click()" >/dev/null
expect "撤销：一个字不差地回来，框里写明撤了（防：撤了还少一句，或者不知道撤没撤）" "$R.words() === window.__all && $R.grey() === '已撤销修改' && !$S.\$('.askbar-undo')"

# 右边开着一条收藏时改，接着改第二处，一处处撤
ab eval "$R.cites()[0].click()" >/dev/null
expect "（右边开着一条收藏）" "$S.detail() === 'split' && $R.lit() === '0' && !$S.animating()"
ab eval "$pace.release('assistant'); $R.select($S.\$('.rp-lead')); $R.say('再细一点')" >/dev/null
expect "（打好了）" "$S.\$('.askbar-does')?.textContent === '交给助手'"
ab eval "$R.send()" >/dev/null
expect "右边开着收藏时改：改好了，那条收藏还开着、报告还在左边（防：改一句，正对着看的原文没了）" "$R.grey() === '改好了这一段。' && $S.\$('.rp-lead').textContent.includes('改的只有这一段') \
  && $S.detail() === 'split' && $R.seat() !== null && $R.lit() === '0' || JSON.stringify([$R.grey(), $S.detail(), $R.seat(), $R.lit()])"
ab eval "window.__one = $R.words(); $R.go('reddit')" >/dev/null
expect "（到 Reddit）" "$S.title().startsWith('全部帖子') && !$S.animating()"
ab eval "$R.say('开头再细一点')" >/dev/null
expect "（打好了）" "$S.\$('.askbar-does')?.textContent === '交给助手'"
ab eval "$R.send()" >/dev/null
expect "在别的页说：换到那份报告，看着它改（防：说改好了，不知道改在哪）" "$R.head() !== null \
  && $R.words() !== window.__one && $R.grey() === '改好了这一段。' || JSON.stringify([$S.title(), $R.grey()])"
ab eval "$S.holdToasts(); $R.tool('更多').click()" >/dev/null
expect "「更多」里多了「撤销上一次修改」" "$R.menu().map((one) => one.textContent).join() === '撤销上一次修改,重命名,在访达中显示,移到废纸篓'"
ab eval "$R.menu()[0].click()" >/dev/null
expect "撤一次：只退后改的那一处" "$R.words() === window.__one && $R.toast()?.textContent.includes('已撤销上一次修改') === true"
ab eval "$R.tool('更多').click()" >/dev/null
expect "（还有一处能撤）" "$R.menu()[0]?.textContent === '撤销上一次修改'"
ab eval "$R.menu()[0].click()" >/dev/null
expect "再撤一次：和改以前一样（防：只能撤一步）" "$R.words() === window.__all"
ab eval "$R.tool('更多').click()" >/dev/null
expect "（没有可撤的了）" "$R.menu().map((one) => one.textContent).join() === '重命名,在访达中显示,移到废纸篓'"
ab eval "$R.menu()[1].click()" >/dev/null
expect "在访达中显示：外框收到是哪一份" "$S.sentLast('reveal')?.what === 'report' && $S.sentLast('reveal').item === 3"

# 窄窗口：框、浮出来的那颗都放得下
ab set viewport 520 700 >/dev/null
ab eval "$S.\$\$('.rp-body ol > li')[1].scrollIntoView({ block: 'center' }); $R.select($S.\$\$('.rp-body ol > li')[1])" >/dev/null
expect "窗口很窄：那颗还在窗口里（防：贴着边被切掉）" "(() => { const pill = $R.pill() && $R.box($R.pill());
  return !!pill && pill.x >= 0 && pill.right <= innerWidth && pill.y >= 0 && pill.bottom <= innerHeight || JSON.stringify(pill); })()"
ab set viewport 1440 900 >/dev/null
no_page_errors "助手的报告：改一段"
fi

if section 5 改名、废纸篓; then
open_reports "?sources=all&projects=12&prompts=12&films=6"
ab eval "$S.holdToasts(); $R.ctx($R.rows()[1])" >/dev/null
expect "右键一份：重命名、在访达中显示、移到废纸篓" "$R.menu().map((one) => one.textContent).join() === '重命名,在访达中显示,移到废纸篓'"
ab eval "$R.pick('重命名')" >/dev/null
expect "重命名：原来的名字在框里，光标也在（防：还要自己抄一遍旧的）" "$R.field()?.value === '手冲发酸，先改哪一样' && document.activeElement === $R.field() || String($R.field()?.value)"
ab eval "$R.name('手冲发酸怎么办')" >/dev/null
ab eval "$R.save()" >/dev/null
expect "改好：名单、侧栏都是新名字，先后没变（防：只改了一处）" "!$R.field() && $R.names($R.rows()).includes('做法,手冲发酸怎么办,出门') \
  && $R.names($R.recent()) === $R.names($R.rows()) || $R.names($R.recent())"
ab eval "$R.rows()[1].click()" >/dev/null
expect "（打开它，题目也是新的）" "$R.head() === '手冲发酸怎么办' && !!$R.tool('更多')"
ab eval "$R.tool('更多').click()" >/dev/null
expect "（更多开着）" "$R.menu().length === 3"
ab eval "$R.pick('重命名')" >/dev/null
expect "（小面板开着）" "!!$R.field()"
ab eval "window.__fakeShell.setOnline(false); $R.name('手冲太酸')" >/dev/null
ab eval "$R.save()" >/dev/null
expect "后台没开：说没改成，打的字还在框里（防：白打了）" "$R.toast()?.textContent.startsWith('未能重命名报告：无法连接后台') === true && $R.field()?.value === '手冲太酸' && $R.head() === '手冲发酸怎么办'"
ab eval "window.__fakeShell.setOnline(true); $R.press('Escape', 'Escape')" >/dev/null
expect "Esc：不改" "!$R.field() && $R.head() === '手冲发酸怎么办'"
ab eval "$R.ctx($R.recent()[1])" >/dev/null
expect "（侧栏里也能右键）" "$R.menu().length === 3"
ab eval "$R.pick('移到废纸篓')" >/dev/null
expect "从侧栏移走正看着的：回到名单，废纸篓里有一份，提示条能撤销（防：移走了还停在它那一页）" "$S.title() === '写过的报告' && $R.rows().length === 2 && $R.bin().textContent === '废纸篓1' \
  && $R.toast()?.textContent === '已将报告「手冲发酸怎么办」移到废纸篓撤销' || JSON.stringify([$S.title(), $R.bin().textContent, $R.toast()?.textContent])"
ab eval "$R.ctx($R.rows()[1])" >/dev/null
expect "（再一份）" "$R.menu().length === 3"
ab eval "$R.pick('移到废纸篓')" >/dev/null
expect "（剩一份）" "$R.rows().length === 1 && $R.bin().textContent === '废纸篓2'"
ab eval "$R.bin().click()" >/dev/null
expect "废纸篓：刚移进来的在前，写着不会自动清空，这一行亮着（防：移走了找不回来）" "$S.title() === '废纸篓' && $R.names($R.binned()) === '出门几天，盆里的花谁来浇,手冲发酸怎么办' \
  && $S.\$('.rp-bin-note').textContent.startsWith('废纸篓不会自动清空') \
  && $S.\$\$('.sb-scope [aria-current]').map((one) => one.textContent).join() === '废纸篓2' || $R.names($R.binned())"
ab eval "$R.act($R.binned()[0], '放回')" >/dev/null
expect "放回：回到名单原来的位置" "$R.binned().length === 1 && $R.names($R.recent()).endsWith('出门几天，盆里的花谁来浇')"
ab eval "$R.act($R.binned()[0], '彻底删除')" >/dev/null
expect "彻底删除：先问，写明恢复不了" "$S.\$('.confirm')?.textContent.includes('彻底删除报告「手冲发酸怎么办」？') === true && $S.\$('.confirm').textContent.includes('无法恢复')"
ab eval "$R.answer('取消')" >/dev/null
expect "取消：还在（防：点了取消也删了）" "!$S.\$('.confirm') && $R.binned().length === 1"
ab eval "$S.\$('[data-act=empty-trash]').click()" >/dev/null
expect "清空：先问，写明几份" "$S.\$('.confirm')?.textContent.includes('将彻底删除1 份') === true || $S.\$('.confirm')?.textContent"
ab eval "$R.answer('清空废纸篓')" >/dev/null
expect "清空了：写明为空，侧栏不写数，放回去的那份不受影响" "$S.\$('.list-pane').textContent.includes('废纸篓为空') && $R.bin().textContent === '废纸篓' && $R.recent().length === 2 \
  || JSON.stringify([$S.\$('.list-pane').textContent.slice(0, 60), $R.bin().textContent])"
no_page_errors "助手的报告：改名、废纸篓"
fi
