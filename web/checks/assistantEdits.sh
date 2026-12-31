# 网页检查：助手改过的收藏和分类（助手第 07 张；browserCheck.sh 拼进来跑，自己开页，用 open_shell 和 $S）。
# 归过一遍类的那一批：分四格、右边每类几条、撤一处和整批撤、拿不准的点一下放进去、换着看几条（1）；
# 说一句就当场归：换到那一页、一条条长出来不挪、停下、走开了不拽（2）；点名改的一批、只改一条、说过的话里点得过去（3）；窄的、没开的、空着的（4）；
# 指着几处各写一句，一起交回去重做（5），没改成、没看懂、换到别的格子去、点名改的那种和窄窗口里（6）；列在一起的那一页（7）。
# 每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
edit_tools=$(cat <<'JS'
window.__ed = (() => {
  const S = window.__shell, F = window.__fakeShell, squash = (el) => el.textContent.replace(/\s+/g, '');
  const box = (el) => { const r = el.getBoundingClientRect(); return { x: r.left, y: r.top, w: r.width, h: r.height, right: r.right, bottom: r.bottom }; };
  const batches = () => S.$$('.sb-scope [data-edit-row]'), all_row = () => S.$('.sb-scope [data-edits-row]');
  const days = () => S.$$('.ed-list-page h2').map((one) => one.textContent), rows = () => S.$$('.ed-batch');
  const open = (id) => { S.$('.sb-nav [data-assistant]').click(); setTimeout(() => S.$('[data-edit-row="' + id + '"]').click(), 60); };
  const lead = () => S.$('.ed-lead > span')?.textContent ?? null, all = () => S.$('.ed-all')?.textContent ?? null;
  const tabs = () => S.$$('.ed-tabs .segmented-option'), tab = (name) => tabs().find((one) => one.textContent === name).click();
  const here = () => tabs().find((one) => one.getAttribute('aria-checked') === 'true')?.textContent;
  const counts = () => tabs().map((one) => one.textContent + one.dataset.count).join();
  const groups = () => S.$$('.ed-group'), items = () => S.$$('.ed-tab .ed-item'), turn = (row) => row.querySelector('.ed-turn');
  const bars = () => S.$$('.ed-chart li').map((one) => squash(one.querySelector('.ed-bar-name')) + ' ' + squash(one.querySelector('.ed-bar-n')));
  const left = () => S.$('.ed-big')?.textContent ?? null;
  const picks = (row) => [...row.querySelectorAll('.ed-picks .tag')];
  const on = (row) => picks(row).filter((one) => one.getAttribute('aria-pressed') === 'true').map(squash).join();
  // 编的数据里这几条现在真的放在哪、标没标星
  const item = (id) => F.items.find((one) => one.id === id), feet = () => S.$$('.item-row .ed-did');
  const toast = () => S.$('.toast:not([data-leaving])')?.textContent ?? '';
  const say = (text) => {
    const input = S.$('.askbar input');
    // 展开着时 ⌘J 是收起来
    if (S.$('.askbar[data-open]')) input.focus();
    else window.dispatchEvent(new KeyboardEvent('keydown', { key: 'j', code: 'KeyJ', metaKey: true, bubbles: true, cancelable: true }));
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(input, text);
    input.dispatchEvent(new Event('input', { bubbles: true })); };
  const send = () => S.$('.askbar input').dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', bubbles: true, cancelable: true }));
  const grey = () => S.$('.askbar input').placeholder, does = () => S.$('.askbar-does')?.textContent ?? '';
  const go = (source) => S.$('.sb-nav [data-source="' + source + '"]').click();
  // 标注：点那一处的「标注」，写一句
  const note = (row) => row.querySelector('[aria-label=标注]').click(), field = () => S.$('.ed-note input');
  const write = (text, key = 'Enter') => {
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(field(), text);
    field().dispatchEvent(new Event('input', { bubbles: true }));
    if (key) field().dispatchEvent(new KeyboardEvent('keydown', { key, bubbles: true, cancelable: true })); };
  const noted = () => S.$$('.ed-note:not([data-done])').map(squash).join(), redone = () => S.$$('.ed-note[data-done]').map(squash).join();
  const chip = () => S.$('.askbar-line .askbar-noted')?.textContent ?? null, fire = () => S.$('.askbar-go').click();
  // 聊天里我那句列着的几处
  const told = () => S.$$('.ask-notes li').map((one) => squash(one.querySelector('b')) + squash(one.querySelector('span').lastChild)).join();
  const lit = () => S.$$('[data-edit-lit]').map((one) => Number(one.dataset.editItem)).join();
  return { S, F, squash, box, batches, all_row, days, rows, open, lead, all, tabs, tab, here, counts, groups, items, turn, bars, left, picks, on, item, feet,
    toast, say, send, grey, does, go, note, field, write, noted, redone, chip, fire, told, lit };
})();
true
JS
)
E=window.__ed
open_edits() {
  open_shell "$1"
  ab eval "$edit_tools; $E.F.ai.uses.assistant = 'm00000002'" >/dev/null
}

if section 1 归过一遍类的; then
open_edits "?sources=all&projects=12&prompts=12&films=6"
ab eval "$E.open(3)" >/dev/null
expect "侧栏「改动」列着改过的几批，打开归过类的：四格各写几条，照分类一组一组列（防：改了什么没处看）" "$S.title() === '整理尚未归类的和放错的' && $E.batches().length === 3
  && $E.counts() === '归好的18,新建的9,放错的5,拿不准7'
  && $E.groups().length === 3 && $S.detail() === 'split' && !$S.animating() || JSON.stringify([$E.counts(), $E.groups().length])"
check "右边写每一类原来几条、现在几条，新建的在最上面，写明是新建的（防：归完了，不知道哪一类多了多少）" "$E.left() === '尚未归类347' \
  && $E.bars().join() === '写作方法新建 09,生图提示词 411,AI工具 813,一人公司 27,Skill 34' || JSON.stringify([$E.left(), $E.bars()])"
check "条数、撤销、名字右边都对齐；每组先列三条（防：十几条全摊开，后面几类看不到）" "(() => {
  const first = $E.groups()[0], end = Math.round($E.box(first.querySelector('.ed-n')).right), row = first.querySelector('.ed-item');
  return $E.groups().every((one) => one.querySelectorAll('.ed-item').length === 3 && Math.round($E.box(one.querySelector('.ed-n')).right) === end)
    && Math.abs($E.box($E.turn(row).querySelector('.icon')).right - end) <= 1 && Math.abs($E.box($S.\$('.ed-lead')).right - end) <= 1 || end; })()"
ab eval "$E.groups()[0].querySelector('.ed-more').click()" >/dev/null
expect "点「还有 6 条」全列出来，再点收起" "$E.groups()[0].querySelectorAll('.ed-item').length === 9 && $S.\$('.ed-more').textContent === '收起'"
ab eval "window.__first = Number($E.items()[0].dataset.editItem); window.__had = $E.item(window.__first).categories.length" >/dev/null
ab eval "$E.turn($E.items()[0]).click()" >/dev/null
expect "撤一处：真的从那一类拿出来，这一行变淡、写着「没分类」留在原处，右边跟着退一条，几条的先后不变（防：撤完那一行没了，想再放回去找不到）" "(() => {
  const row = $E.items()[0];
  return Number(row.dataset.editItem) === window.__first && 'off' in row.dataset && row.textContent.includes('没分类') && $E.left() === '尚未归类348'
    && $E.item(window.__first).categories.length === window.__had - 1 && $E.bars()[1] === '生图提示词 410' && $E.bars()[2] === 'AI工具 813'
    && $E.lead() === '51 条都看过了，这 17 条放进了现有的分类；撤销了 1 条。' || JSON.stringify([$E.lead(), $E.bars()]); })()"
ab eval "$E.turn($E.items()[0]).click()" >/dev/null
expect "再点一下又放回去" "!('off' in $E.items()[0].dataset) && $E.left() === '尚未归类347' && $E.item(window.__first).categories.length === window.__had"
ab eval "$S.\$('.ed-all').click()" >/dev/null
expect "全部撤销：一处不剩，新建的那一类也没了，那颗变成「全部再改一次」（防：撤完留下一个空分类）" "$E.all() === '全部再改一次' && $E.left() === '尚未归类3434' \
  && !$E.F.categories.some((one) => one.name === '写作方法') && $E.bars()[0] === '写作方法 0' || JSON.stringify([$E.all(), $E.left(), $E.bars()])"
ab eval "$S.\$('.ed-all').click()" >/dev/null
expect "全部再改一次：和撤以前一样" "$E.all() === '全部撤销' && $E.left() === '尚未归类347' && $E.bars()[0] === '写作方法新建 09' && $E.F.categories.some((one) => one.name === '写作方法')"

# 换一格
ab eval "$E.tab('新建的')" >/dev/null
expect "新建的：写着为什么建，一条一格图，没有图的写原文头几行（防：没图的那几格是空的）" "$S.\$\$('.ed-card').length === 9 && $S.\$('.ed-made h2').textContent === '写作方法'
  && $S.\$\$('.ed-shot').every((one) => one.querySelector('.picture, img') || one.textContent.trim().length > 3) && $E.lead().startsWith('这 9 条现有的分类都放不进')"
ab eval "$E.tab('放错的')" >/dev/null
expect "放错的：写从哪一类挪到哪一类，用户自己放的另列（防：动了他自己放的，他不知道）" "$E.items().length === 5 && $S.\$('.ed-h').textContent === '你自己放的'
  && $S.\$('.ed-way').textContent === '生图提示词AI 工具' && $S.\$('.ed-way s').textContent === '生图提示词' || $S.\$('.ed-way')?.textContent"
ab eval "$E.tab('拿不准')" >/dev/null
expect "拿不准的：一条都没动，列着像的那几类" "$E.lead() === '这 7 条拿不准，没有动。点一下放进哪一类。' && $E.picks($E.items()[0]).map($E.squash).join() === '生图提示词,Skill,别的'"
ab eval "window.__ask = Number($E.items()[0].dataset.editItem); $E.picks($E.items()[0])[0].click()" >/dev/null
expect "点一颗就放进那一类，上面跟着少一条，右边也动（防：点了没反应、上面还写着 7 条）" "$E.on($E.items()[0]) === '生图提示词' && $E.item(window.__ask).categories.length === 1 \
  && $E.lead().startsWith('还有 6 条拿不准') && $E.left() === '尚未归类346'"
ab eval "$E.picks($E.items()[0])[1].click()" >/dev/null
expect "改点另一颗：换过去，不是两类都放" "$E.on($E.items()[0]) === 'Skill' && $E.item(window.__ask).categories.length === 1"
ab eval "$E.picks($E.items()[0])[1].click()" >/dev/null
expect "再点一下拿出来，又是拿不准" "$E.on($E.items()[0]) === '' && !$E.item(window.__ask).categories.length && $E.lead().startsWith('这 7 条拿不准')"
ab eval "$E.picks($E.items()[0]).at(-1).click()" >/dev/null
expect "「别的」：列出全部分类，能打字找" "$S.\$\$('[role=option]').length === 5"
ab eval "[...$S.\$\$('[role=option]')].find((one) => one.textContent.includes('AI 工具')).click()" >/dev/null
expect "挑一个放进去，它多成一颗，亮着" "$E.on($E.items()[0]) === 'AI工具' && $E.picks($E.items()[0]).length === 4"

# 打开几条换着看
ab eval "$E.tab('归好的')" >/dev/null
expect "（回到归好的）" "$E.groups().length === 3"
ab eval "$E.items()[0].querySelector('.ed-open').click()" >/dev/null
expect "点一条：右边打开它，那一行亮着，左边还是这一批（防：跳到那条的来源去，回不来）" "'selected' in $E.items()[0].dataset \
  && $S.title() === '整理尚未归类的和放错的' && !!$S.\$('.detail-pane .detail-body') && !$S.animating()"
ab eval "window.dispatchEvent(new KeyboardEvent('keydown', { key: 'j', code: 'KeyJ', bubbles: true, cancelable: true }))" >/dev/null
expect "J 看下一条，照页上摆着的先后" "'selected' in $E.items()[1].dataset && !('selected' in $E.items()[0].dataset)"
ab eval "$S.press('Escape')" >/dev/null
expect "Esc 关掉那条，右边又是每类几条" "!!$S.\$('.detail-rest:not([inert]) .ed-chart') && !$S.\$('.ed-item[data-selected]')"
no_page_errors "助手改过的：归过一遍类的"
fi

if section 2 说一句就归; then
open_edits "?sources=all&projects=12&prompts=12&films=6"
ab eval "$pace.hold('assistant'); $E.say('把没分类的归一下')" >/dev/null
expect "（打好了，回车是交给助手）" "$E.does() === '交给助手'"
ab eval "$E.send()" >/dev/null
expect "换到那一页看着它归，框里写看到第几条，还没归好的几条灰的在等（防：几百条等几分钟，不知道到哪了）" "$S.title() === '整理尚未归类的' && $E.grey() === '正在整理，看了 0 / 27 条'
  && !!$S.\$('.ed-wait') && $E.lead() === '看了 0 / 27 条' && !$S.\$('.askbar[data-open]') || JSON.stringify([$S.title(), $E.grey()])"
ab eval "$pace.step('assistant')" >/dev/null
expect "看完一趟出来几条，这时还没有撤销、点不了放哪" "$E.items().length === 4 && !$S.\$('.ed-turn') && !$E.all() \
  && !$S.\$('.ed-picks') && $E.left() === '尚未归类2723' || $E.items().length"
ab eval "window.__names = $E.groups().map((one) => one.querySelector('h2').textContent); window.__end = $E.box($S.\$('.ed-item small')).right" >/dev/null
ab eval "$pace.step('assistant')" >/dev/null
expect "再看一趟：新的一组接在下面，不插到上面（防：正看着第一组，它往下跳）" "$E.items().length > 4 && $E.grey() === '正在整理，看了 12 / 27 条' \
  && window.__names.every((one, at) => $E.groups()[at].querySelector('h2').textContent === one)"
ab eval "$pace.release('assistant')" >/dev/null
expect "归完：撤销都出来了，前面的字一点没挪，框里说改好了几处、能整批撤（防：做完那一下整页抖一下）" "$E.all() === '全部撤销' && $E.grey() === '改好了 24 处' && !!$S.\$('.askbar-undo')
  && Math.abs($E.box($S.\$('.ed-item small')).right - window.__end) < 1
  && window.__names.every((one, at) => $E.groups()[at].querySelector('h2').textContent === one)
  || JSON.stringify([$E.all(), $E.grey(), window.__end])"
check "右边：新建的那一类走到最上面" "$E.bars()[0].startsWith('出门走走新建') && $E.left() === '尚未归类274'"
ab eval "$S.\$('.askbar-more').click()" >/dev/null
expect "展开说过的话：下面列着这一批，写着正在看" "$S.\$('.askbar[data-open] .ask-ref')?.textContent === '整理尚未归类的正在看' && !$S.animating() || $S.\$('.ask-ref')?.textContent"
ab eval "$S.\$('.ask-acts .button').click()" >/dev/null
expect "在话里点撤销：整批都撤了，那一页跟着变" "$E.all() === '全部再改一次' && $E.left() === '尚未归类2727' && !$S.\$('.ask-acts .button')"

# 停下、走开
ab eval "$E.go('reddit')" >/dev/null
expect "（到 Reddit）" "$S.title().startsWith('全部帖子') && !$S.animating()"
ab eval "$pace.hold('assistant'); $E.say('再把没分类的归一下')" >/dev/null
expect "（打好了）" "$E.does() === '交给助手'"
ab eval "$E.send()" >/dev/null
expect "（换过去了）" "$S.title() === '整理尚未归类的' && $E.grey().startsWith('正在整理') || JSON.stringify([$S.title(), $E.grey(), $S.\$('.askbar[data-open]') !== null])"
ab eval "$pace.step('assistant')" >/dev/null
expect "（出来几条）" "$E.items().length === 4"
ab eval "$S.\$('.askbar-stop').click()" >/dev/null
expect "停下：归好的留着、一处处撤得了，写明看到第几条（防：停一下，前面归的白归了）" "$E.lead() === '看了 6 / 27 条，已停止。这 4 条放进了现有的分类。' \
  && $E.grey() === '已停止，已改好 4 处' && $S.\$\$('.ed-turn').length === 4 || JSON.stringify([$E.lead(), $E.grey()])"
ab eval "$pace.release('assistant'); $E.go('reddit')" >/dev/null
expect "（回到 Reddit）" "$S.title().startsWith('全部帖子') && !$S.animating()"
ab eval "$pace.hold('assistant'); $E.say('接着把没分类的归一下')" >/dev/null
expect "（打好了）" "$E.does() === '交给助手'"
ab eval "$E.send(); $E.go('wechat')" >/dev/null
expect "（人走开了）" "$S.title().startsWith('全部文章') && !$S.animating()"
ab eval "$pace.release('assistant')" >/dev/null
expect "归的时候人已经走开：不拽回来，框里说改好了几处（防：正看着别的，页面自己跳走）" "$E.grey().startsWith('改好了') && $S.title().startsWith('全部文章') || JSON.stringify([$S.title(), $E.grey()])"
ab eval "$S.\$('.askbar-more').click()" >/dev/null
expect "展开看：归好的那一批列在下面，写着改了几处" "/^整理尚未归类的改了 \d+ 处$/.test($S.\$\$('.askbar[data-open] .ask-ref').at(-1)?.textContent) && !$S.animating()"
ab eval "$S.\$\$('.askbar[data-open] .ask-ref').at(-1).click()" >/dev/null
expect "点它就到那一批" "$S.title() === '整理尚未归类的' && $E.all() === '全部撤销'"
no_page_errors "助手改过的：说一句就归"
fi

if section 3 点名改的; then
open_edits "?sources=all&projects=12&prompts=12&films=6"
ab eval "$E.say('把做菜的都标星')" >/dev/null
expect "（打好了）" "$E.does() === '交给助手'"
ab eval "$E.send()" >/dev/null
expect "改了四条：换到那一批，照平常的列表排，每条底下写着改了什么（防：说一句「都标星」，不知道标了哪几条）" "$S.title() === '标星' && $E.lead() === '改了 4 处。' && $E.feet().length >= 2
  && $E.feet().every((one) => one.textContent === '已标星') && $E.grey() === '改好了，一共 4 条。'
  && $S.detail() === 'none' || JSON.stringify([$S.title(), $E.lead(), $E.grey()])"
check "撤销那颗和上面的日期右边对齐（防：差几像素，一眼看着歪）" "(() => { const row = $S.\$('.item-row:has(.ed-did)');
  return Math.abs($E.box(row.querySelector('.ed-turn .icon')).right - $E.box(row.querySelector('time')).right) <= 1
    || JSON.stringify([$E.box(row.querySelector('.ed-turn .icon')).right, $E.box(row.querySelector('time')).right]); })()"
ab eval "window.__star = $E.F.edits.list[0].rows[0].item; $E.turn($E.feet()[0]).click()" >/dev/null
expect "撤一条：星真的去掉了，底下写「已撤销」，还留在这张单子里" "$E.feet()[0].textContent === '已撤销' && $E.item(window.__star).starred !== true && $E.lead() === '改了 3 处，撤销了 1 处。'"
ab eval "$S.\$('.askbar-undo').click()" >/dev/null
expect "框里的撤销：剩下的一起撤，写明撤了" "$E.lead() === '撤销了 4 处。' && $E.grey() === '已撤销修改' && $E.all() === '全部再改一次'"
ab eval "$S.\$\$('.item-row')[0].click()" >/dev/null
expect "点一条照旧在右边打开" "$S.detail() === 'split' && $S.title() === '标星' && !$S.animating()"
ab eval "$S.press('Escape'); $E.open(1)" >/dev/null
expect "放进一类的那一批：底下是那一类的名字" "$S.title() === '放进「AI 工具」' && $E.feet().length === 3 && $E.feet().every((one) => one.textContent === 'AI 工具') && !$S.animating()"
ab eval "$E.go('x')" >/dev/null
expect "（回到 X）" "$S.title() === '全部推文' && !$S.animating()"
ab eval "$E.say('给这条标星')" >/dev/null
expect "几个字的吩咐也认得是交给助手（防：说「给这条标星」，它去搜这几个字）" "$E.does() === '交给助手'"
ab eval "$E.send()" >/dev/null
expect "只改一条：不换页，框里说改好了、能撤（防：标一颗星，整页跳走）" "$E.grey() === '改好了，一共 1 条。' && $S.title() === '全部推文' && !!$S.\$('.askbar-undo')"
no_page_errors "助手改过的：点名改的"
fi

if section 4 窄的、没开的、空着的; then
open_edits "?sources=all&projects=12&prompts=12&films=6"
ab eval "$E.open(3)" >/dev/null
expect "（打开归过类的）" "$E.groups().length === 3 && !$S.animating()"
for width in 1140 760 520; do
  ab set viewport $width 800 >/dev/null
  for name in 归好的 新建的 放错的 拿不准; do
    ab eval "$E.tab('$name')" >/dev/null
    expect "$width 宽、$name：没有东西出这一栏，工具栏上题目至少露三个字（防：右边被切掉、题目挤没了）" "(() => {
      const scroller = $S.\$('.list-pane .scroller'), page = $E.box($S.\$('.ed')), title = $S.\$('.list-pane .tb-h');
      const out = [...$S.\$('.ed').querySelectorAll('.ed-item, .tag, .ed-turn, h2, .ed-way, .ed-shot')].filter((one) => $E.box(one).right > page.right + 0.5);
      return $E.tabs().some((one) => one.textContent === '$name' && one.getAttribute('aria-checked') === 'true')
        && scroller.scrollWidth <= scroller.clientWidth && !out.length
        && $E.box(title).w >= 56 || JSON.stringify([scroller.scrollWidth, scroller.clientWidth, out.length, $E.box(title).w]); })()"
  done
done
ab set viewport 1440 900 >/dev/null
ab eval "$E.tab('归好的'); $S.holdToasts(); window.__fakeShell.setOnline(false)" >/dev/null
expect "后台没开：看过的还在，写明连不上，和正文左边对齐（防：一断开整页没了）" "$E.groups().length === 3 && !!$S.\$('.app-offline') \
  && Math.abs(parseFloat(getComputedStyle($S.\$('.app-offline')).paddingLeft) + $E.box($S.\$('.app-offline')).x - $E.box($S.\$('.ed-lead')).x) < 1"
ab eval "$E.turn($E.items()[0]).click()" >/dev/null
expect "这时点撤销：说没撤成，那一行不动（防：看着撤了，其实没有）" "$E.toast().includes('未能撤销：无法连接后台') && !('off' in $E.items()[0].dataset)"
ab eval "window.__fakeShell.setOnline(true); window.__fakeShell.edits.change(3, (was) => ({ ...was, title: '换了名字' }))" >/dev/null
expect "又连上了：自己跟上" "$S.title() === '换了名字' && !$S.\$('.app-offline')"
no_page_errors "助手改过的：窄的、没开的"

open_shell "?empty"
ab eval "$edit_tools; $S.\$('.sb-nav [data-assistant]').click()" >/dev/null
expect "（到助手那一页）" "$S.title() === '写过的报告' && !$E.batches().length"
ab eval "$E.all_row().click()" >/dev/null
expect "什么都没改过：「改动」照旧列着、不写数，点开说清怎么让助手改（防：不知道助手还能改东西）" "$S.title() === '改动' && $E.all_row().textContent === '改动' \
  && $S.\$('.list-pane').textContent.includes('还没有改动') || $S.\$('.list-pane').textContent.slice(0, 80)"
ab eval "$S.\$\$('.list-pane button').find((one) => one.textContent === '告诉助手').click()" >/dev/null
expect "「告诉助手」：底下的框打开，等着打字" "document.activeElement === $S.\$('.askbar input')"
no_page_errors "助手改过的：空着的"
fi

if section 5 指着几处写一句; then
open_edits "?sources=all&projects=12&prompts=12&films=6"
ab eval "$E.open(3); document.documentElement.style.setProperty('--dur-lit', '20000ms')" >/dev/null
expect "（打开归过类的）" "$E.groups().length === 3 && !$S.animating()"
ab eval "window.__two = [$E.items()[0], $E.items()[2]].map((one) => Number(one.dataset.editItem)); $E.note($E.items()[0])" >/dev/null
expect "点「标注」：那一处下面开一格，光标在里面，和题目左右对齐（防：点了还要再点一下才能打字）" "document.activeElement === $E.field() && $E.field().placeholder === '说明哪里不对'
  && Math.abs($E.box($S.\$('.ed-note')).x - $E.box($E.items()[0].querySelector('b')).x) < 1
  && Math.abs($E.box($S.\$('.ed-note')).right - $E.box($S.\$('.ed-lead')).right) <= 1 || JSON.stringify([$E.box($S.\$('.ed-note')), $E.box($S.\$('.ed-lead'))])"
ab eval "$E.write('放进 Skill')" >/dev/null
expect "写好的是蓝底一行，底下的框写着有几处、不用再写字就能发" "$E.noted() === '1放进Skill' && $E.chip() === '1 处标注' && $E.grey() === '可以直接发送' \
  && !$S.\$('.askbar-go').disabled && !$S.\$('.askbar[data-on]') && !$S.\$('.askbar-line .keycap') || JSON.stringify([$E.noted(), $E.chip(), $E.grey()])"
ab eval "$E.note($E.items()[2])" >/dev/null
expect "（第二处开着）" "!!$E.field() && $S.\$('.ed-note[data-writing] b').textContent === '2'"
ab eval "$E.write('拿出来', null); $E.note($E.items()[1])" >/dev/null
expect "没按回车就去写另一处：手上那句收好了（防：刚打的字没了）" "$S.\$\$('.ed-note').length === 3 \
  && $E.noted().includes('2拿出来') && $S.\$('.ed-note[data-writing] b').textContent === '3' || $E.noted()"
ab eval "$E.write('  ')" >/dev/null
expect "什么都没写的不留" "$E.noted() === '1放进Skill,2拿出来'"
ab eval "$S.\$('button.ed-note-text').click()" >/dev/null
expect "点写好的再改：原来的字还在" "$E.field()?.value === '放进 Skill'"
ab eval "$E.write('讲的是怎么做一个 Skill')" >/dev/null
expect "改完还是第 1 处" "$E.noted() === '1讲的是怎么做一个Skill,2拿出来'"
ab eval "$S.ask()" >/dev/null
expect "⌘F 是来搜的：标注先不带，能挑来源（防：想搜几个字，回车把标注发了出去）" "!!$S.\$('.askbar[data-on]') && $E.chip() === null && $S.\$\$('.askbar-adds .tag').length > 0"
ab eval "$S.\$('.askbar input').blur()" >/dev/null
expect "点到别处，标注又在框里等着" "!$S.\$('.askbar[data-on]') && $E.chip() === '2 处标注'"
ab eval "$pace.hold('assistant'); $E.fire()" >/dev/null
expect "发出去：框里写在做哪一步，标注还留在原处（防：发完就没了，不知道改没改）" "$E.grey().startsWith('正在') \
  && $E.chip() === null && $E.noted().startsWith('1讲的是') && !$S.\$('.askbar[data-open]') || $E.grey()"
ab eval "$pace.release('assistant')" >/dev/null
expect "照着改好：一条挪到那一类、一条拿出来，写着照哪句改的，几处都亮一下，框里能一次撤（防：不知道改没改、改了哪）" "(() => {
  const [moved, out] = window.__two, skill = $E.groups().find((one) => one.querySelector('h2').textContent === 'Skill');
  return !!skill.querySelector('[data-edit-item=\"' + moved + '\"]') && $E.item(moved).categories.length === 1 && !$E.item(out).categories.length
    && 'off' in $S.\$('[data-edit-item=\"' + out + '\"]').dataset && $E.noted() === '' && $E.redone() === '拿出来,讲的是怎么做一个Skill'
    && $E.lit().split(',').sort().join() === window.__two.map(String).sort().join() && $E.grey() === '照标注改好了 2 处'
    && $E.chip() === null && !!$S.\$('.askbar-undo') && !$S.\$('.askbar[data-open]') && $S.title() === '整理尚未归类的和放错的'
    || JSON.stringify([$E.redone(), $E.lit(), $E.grey()]); })()"
ab eval "$S.\$('.askbar-more').click()" >/dev/null
expect "展开说过的话：标注的几处一条条列着，号和页面上的一样" "$E.told() === '1讲的是怎么做一个Skill,2拿出来'
  && $S.\$\$('.ask-notes small').every((one) => one.textContent.length > 2) && !$S.\$('.ask-me > p') && !$S.animating() || $S.\$('.ask-me')?.textContent"
ab eval "$S.\$('.ask-acts .button').click()" >/dev/null
expect "撤这一句：只退回这两处，别的没动，照哪句改的那行也没了（防：撤一句，整批都撤了）" "$E.redone() === '' && $E.left() === '尚未归类347' && $E.all() === '全部撤销'
  && $E.lead() === '51 条都看过了，这 18 条放进了现有的分类。' && $E.groups()[0].querySelector('[data-edit-item=\"' + window.__two[0] + '\"]') !== null
  || JSON.stringify([$E.redone(), $E.left(), $E.lead()])"
no_page_errors "助手改过的：指着几处写一句"
fi

if section 6 标注没改成的和别处的; then
open_edits "?sources=all&projects=12&prompts=12&films=6"
ab eval "$E.open(3); document.documentElement.style.setProperty('--dur-lit', '20000ms')" >/dev/null
expect "（打开归过类的）" "$E.groups().length === 3 && !$S.animating()"
ab eval "window.__one = Number($E.items()[0].dataset.editItem); $E.note($E.items()[0])" >/dev/null
expect "（开着一格）" "!!$E.field()"
ab eval "$E.write('放进写作方法'); $E.F.assistant.outcome = { answer: '', state: 'failed', problem: '余额不足' }" >/dev/null
expect "（写好了）" "$E.chip() === '1 处标注'"
ab eval "$E.fire()" >/dev/null
expect "没答成：说为什么，标注还在，能重试（防：没改成，写的几句也没了）" "!!$S.\$('.askbar[data-open] .ask-doing[data-bad]') && $E.noted() === '1放进写作方法' && $E.chip() === '1 处标注'"
ab eval "[...$S.\$\$('.ask-doing button')].at(-1).click()" >/dev/null
expect "重试也带着标注：改好了，那一条换到「新建的」那一格，页面跟过去、亮着（防：挪走了，人还停在原来那一格，以为没改）" "$E.here() === '新建的'
  && $E.lit() === String(window.__one) && $E.redone() === '放进写作方法' && $E.chip() === null || JSON.stringify([$E.lit(), $E.redone(), $E.counts()])"
ab eval "$S.\$('.ask-bar [aria-label=收起]').click(); $E.tab('放错的')" >/dev/null
expect "（换到放错的）" "$E.items().length === 5 && !$S.\$('.askbar[data-open]')"
ab eval "$E.note($E.items()[0])" >/dev/null
expect "（开着一格）" "!!$E.field()"
ab eval "$E.write('不太对')" >/dev/null
expect "（写好了）" "$E.noted() === '1不太对'"
ab eval "$E.fire()" >/dev/null
expect "没看懂的：聊天展开，看得到它怎么说，标注留着再改（防：一声不响，以为改了）" "!!$S.\$('.askbar[data-open]') \
  && $S.\$\$('.ask-ai').at(-1).textContent.startsWith('没有看懂') && $E.noted() === '1不太对'"
ab eval "$S.\$('.ed-note [aria-label=删除标注]').click()" >/dev/null
expect "删掉这句标注，框里也没有了" "$E.noted() === '' && $E.chip() === null"
ab eval "$S.\$('.ask-bar [aria-label=收起]').click(); $E.tab('新建的')" >/dev/null
expect "（换到新建的）" "$S.\$\$('.ed-card').length === 10 && !$S.animating()"
ab eval "$E.note($S.\$('.ed-made > header'))" >/dev/null
expect "新建的那一类自己也能标注（防：名字起得不对，没处说）" "!!$E.field() && $S.\$('.ed-note').previousElementSibling === $S.\$('.ed-made > header')"
ab eval "$E.write('名字改短一点'); $E.note($S.\$\$('.ed-card')[1])" >/dev/null
expect "（格子里也开着一格）" "!!$E.field() && !!$S.\$('.ed-card .ed-note')"
ab eval "$E.write('这一条讲的是怎么把录好的声音整理成一篇能发的稿子，放进 AI 工具那一类')" >/dev/null
for width in 1140 760 520; do
  ab set viewport $width 800 >/dev/null
  expect "$width 宽：长的标注折行，不出那一格；框里还写着有几处（防：窄窗口里字被切掉）" "(() => {
    const scroller = $S.\$('.list-pane .scroller'), notes = $S.\$\$('.ed-note:not([data-done])'), chip = $S.\$('.askbar-line .askbar-noted');
    return scroller.scrollWidth <= scroller.clientWidth && notes.length === 2 && notes.every((one) => one.scrollWidth <= one.clientWidth + 1)
      && $E.box(notes[1]).h > 40 && chip.scrollWidth <= chip.clientWidth + 1 && $E.chip() === '2 处标注'
      && !$S.animating() || JSON.stringify([scroller.scrollWidth, scroller.clientWidth, notes.length]); })()"
done
ab eval "$S.\$('.askbar input').focus()" >/dev/null
expect "520 宽点进框里：写不下的挪到上面那一排，还是能直接发" "$S.\$('.askbar-adds .askbar-noted')?.textContent === '2 处标注' && !$S.\$('.askbar-go').disabled"
ab eval "$S.\$('.askbar input').blur()" >/dev/null
ab set viewport 1440 900 >/dev/null
ab eval "$E.open(1)" >/dev/null
expect "换到另一批：框里不带这一批的标注（防：在这一批里说话，把别的批的几处也交过去）" "$S.title() === '放进「AI 工具」' && $E.chip() === null && $E.feet().length === 3"
ab eval "$E.note($S.\$('.item-row .ed-foot'))" >/dev/null
expect "（那一条底下开着一格）" "!!$E.field() && !!$S.\$('.item-row .ed-note')"
ab eval "$E.write('拿出来')" >/dev/null
expect "（写好了）" "$E.chip() === '1 处标注'"
ab eval "$E.fire()" >/dev/null
expect "点名改的也照着改：这一处撤了，写着照哪句" "$E.lead() === '改了 2 处，撤销了 1 处。' && $E.redone() === '拿出来' && $E.grey() === '照标注改好了 1 处' || JSON.stringify([$E.lead(), $E.grey()])"
ab eval "$E.open(3)" >/dev/null
expect "回到那一批：写好没发的还在" "$S.title() === '整理尚未归类的和放错的' && $E.chip() === '2 处标注'"
no_page_errors "助手改过的：标注没改成的和别处的"
fi

if section 7 列在一起的那一页; then
open_edits "?sources=all&projects=12&prompts=12&films=6&edits=100"
ab eval "$S.\$('.sb-nav [data-assistant]').click()" >/dev/null
expect "侧栏：一共几批、只列最近 8 批（防：改得多了，侧栏一眼望不到头）" "$E.all_row()?.textContent === '改动100' && $E.batches().length === 8 \
  || JSON.stringify([$E.all_row()?.textContent, $E.batches().length])"
ab eval "$E.all_row().click()" >/dev/null
expect "点开：一百批都在，按哪天分开，新的在前（防：只看得到最近几十批，早先改的找不回来）" \
  "$S.title() === '改动' && $E.rows().length === 100 && $E.days()[0] === '昨天' && new Set($E.days()).size === $E.days().length \
  && $E.all_row().hasAttribute('aria-current') || JSON.stringify([$E.rows().length, $E.days().slice(0, 3)])"
check "一批：做了什么、当时说的那句、改了几处、几处待选（防：一排「标星」分不出是哪回）" "(() => {
  const words = [...$E.rows()[0].querySelectorAll('b, small, em')].map((one) => one.textContent);
  return words[0] === '整理尚未归类的和放错的' && words[1] === $E.F.edits.list[0].said && words[2].startsWith('改了 ') && words[2].endsWith(' 处 · 7 处待选')
    || JSON.stringify(words); })()"
ab eval "$E.rows()[90].scrollIntoView({ block: 'center' })" >/dev/null
ab eval "$E.rows()[90].click()" >/dev/null
expect "点一批早先的：是它自己的名字、改了什么，侧栏里也列着、亮着（防：早先的打开，标题只写「改动」）" "$S.title() === $E.F.edits.list[90].title && $E.lead()?.startsWith('改了') === true \
  && $E.batches().length === 9 && $E.batches()[8].hasAttribute('aria-current') || JSON.stringify([$S.title(), $E.lead(), $E.batches().length])"
ab eval "$S.navKey('back')" >/dev/null
expect "「‹」退回来，还在刚才读到的地方（防：每看一批都要从头滚）" "$S.title() === '改动' && $E.box($E.rows()[90]).y > 0 \
  && $E.box($E.rows()[90]).bottom < innerHeight || $E.box($E.rows()[90]).y"
ab set viewport 520 800 >/dev/null
expect "窄了：字都在这一栏里（防：后面那几个字被切掉）" "!$S.animating() && $E.rows().every((one) => $E.box(one).right <= innerWidth && one.scrollWidth <= one.clientWidth)"
ab set viewport 1440 900 >/dev/null
no_page_errors "助手改过的：列在一起的那一页"
fi
