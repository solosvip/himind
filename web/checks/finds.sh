# 网页检查：新建分类、改了分类说明以后，在「尚未归类」里找可放进去的（browserCheck.sh 拼进来跑，自己开页、用 open_shell 和 $S；快速决策和技能第 15 张）。
# 尚未归类最上面那几块卡片：没给「自动归类」选模型不出现；选了先问一句（不写查几条、发给谁，2026-12-15 用户定），点「查找」才开始；在找写进度、能停、能继续；
# 找到的能「查看」（点一条打开它）、「全部放入」（离开列表，提示条和 ⌘Z 都能撤）；没问通写为什么、能重试；关掉不再出现。
# 一个分类那一页也有这一块，和尚未归类那块是同一件事：一处点了另一处跟着变（2026-12-15 用户定）。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell ""
ab eval "$(cat <<'JS'
window.__fd = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$, $$ = S.$$;
  const row = () => $('.sb [data-scope="尚未归类"]');
  const all = () => $('.sb [data-scope=""]');
  const notes = () => $$('.list-pane .find-card');
  const note = (state) => $(`.list-pane .find-card[data-find="${state}"]`);
  const title = (el) => el?.querySelector('.find-card-title')?.textContent ?? '';
  const count = (el) => el?.querySelector('.find-card-count')?.textContent ?? '';
  const problem = (el) => el?.querySelector('.find-card-problem')?.textContent ?? '';
  const waitNote = (el) => el?.querySelector('.find-card-note')?.textContent ?? '';
  const bar = (el) => el?.querySelector('[role=progressbar]')?.getAttribute('aria-valuenow') ?? '';
  const chips = (el) => [...(el?.querySelectorAll('.find-card-chips .tag-label') ?? [])].map((one) => one.textContent).join(' ');
  const buttons = (el) => [...(el?.querySelectorAll('.find-card-acts button') ?? [])].map((one) => one.textContent);
  const btn = (el, name) => [...(el?.querySelectorAll('.find-card-acts button') ?? [])].find((one) => one.textContent === name);
  const side = (name) => $$('.sb-cat[data-drop^="cat:"]').find((r) => r.querySelector('.nav-row-label')?.textContent === name);
  const openCat = (name) => side(name).querySelector('.nav-row').click();
  const oneLine = (el) => el.getBoundingClientRect().height <= parseFloat(getComputedStyle(el).lineHeight) + 0.5;
  const cat = (name) => F().categories.find((one) => one.name === name).id;
  const loose = () => F().items.filter((i) => i.source === 'x' && !i.trashed && !(i.categories ?? []).length).map((i) => i.id);
  const finds = () => F().filing.finds;
  const calls = () => finds().calls.map((one) => `${one.act}:${one.categories.join()}${one.again ? ':again' : ''}`).join(' ');
  const menu = () => $$('.menu:not([data-leaving]) .menu-name').map((one) => one.textContent);
  const choose = (name) => $$('.menu:not([data-leaving]) .menu-item').find((one) => one.querySelector('.menu-name')?.textContent === name).click();
  const heading = () => $('.menu:not([data-leaving]) .menu-head')?.textContent ?? '';
  const toast = () => $$('.toast:not([data-leaving]) .toast-message').at(-1)?.textContent ?? '';
  const undo = () => $$('.toast:not([data-leaving])').at(-1)?.querySelector('.toast-action');
  const cats = (id) => F().items.find((i) => i.id === id)?.categories ?? [];
  const box = (el) => el.getBoundingClientRect();
  const mid = (el) => box(el).top + box(el).height / 2;
  const cmd = (code, key) => window.dispatchEvent(new KeyboardEvent('keydown', { code, key, metaKey: true, bubbles: true, cancelable: true }));
  return { row, all, notes, note, title, count, problem, waitNote, bar, chips, buttons, btn, side, openCat, oneLine,
    cat, loose, finds, calls, menu, choose, heading, toast, undo, cats, box, mid, cmd };
})(); true
JS
)" >/dev/null
D=window.__fd
ab eval "(() => {
  const F = window.__fakeShell, n = $D.loose().length;
  window.__n = n;
  F.filing.finds.finds = [{ category: $D.cat('写作方法'), state: 'offered', asked: 0, total: n, found: [] }];
  $D.row().click(); return true; })()" >/dev/null
expect "进了尚未归类" "$S.title() === '尚未归类' && $S.rows().length > 0"
check "没给自动归类选模型：那一行不出现（防：点了也找不了，只会报错）" "$D.notes().length === 0"

ab eval "window.__fakeShell.ai.uses.quickDecide = 'm00000001'; $D.all().click(); true" >/dev/null
expect "先离开" "$S.title() !== '尚未归类'"
ab eval "$D.row().click()" >/dev/null
expect "选了模型：最上面一块问要不要找，下面列出找哪个分类" \
  "$D.title($D.note('offered')) === '要不要在尚未归类中查找可放入以下分类的内容？' && $D.chips($D.note('offered')) === '写作方法'"
check "只有问话、分类胶囊、按钮，没有灰字（2026-12-15 用户定：查几条、发给谁都不写）" \
  "$D.note('offered').innerText.split('\\n').filter(Boolean).join('|') === '要不要在尚未归类中查找可放入以下分类的内容？|写作方法|不用|查找'"
check "右边「不用」「查找」，还一条都没发（防：一进来就开始找、花钱）" "$D.buttons($D.note('offered')).join() === '不用,查找' && $D.calls() === ''"
check "在列表最上面，第一条上面（防：插在列表中间、滚走就看不见）" "$D.box($D.note('offered')).bottom <= $D.box($S.rows()[0]).top"
check "和列表对齐：它左右边是每一条灰底的左右边（通栏），圆和头像一样大、在头像那一列，标题、胶囊、灰字和推文的字左边对齐，按钮右边和推文右边的按钮对齐（防：卡片自己一套边，看着歪）" "(() => {
  const el = $D.note('offered'), row = $S.rows()[0], av = row.firstElementChild, body = row.querySelector('.item-row-body');
  const edge = (side) => parseFloat(getComputedStyle(row, '::before')[side]), near = (a, b) => Math.abs(a - b) <= 0.5;
  const badge = el.querySelector('.find-card-badge'), acts = el.querySelector('.find-card-acts');
  const lefts = ['.find-card-title span', '.find-card-chips'].map((one) => $D.box(el.querySelector(one)).left);
  return near($D.box(el).left, $D.box(row).left + edge('left')) && near($D.box(el).right, $D.box(row).right - edge('right'))
    && near($D.box(badge).left, $D.box(av).left) && near($D.box(badge).width, $D.box(av).width)
    && lefts.every((one) => near(one, $D.box(body).left)) && near($D.box(acts).right, $D.box(body).right); })()"
check "推文列表里它也是通栏直角的一条：没有圆角、没有框，贴着工具栏那条线（界面整理第 02 张，防：列表里又冒出一张圆角卡片）" "(() => { const el = $D.note('offered'), s = getComputedStyle(el); \
  return s.borderRadius === '0px' && s.boxShadow === 'none' && Math.abs($D.box(el).top - $D.box($S.\$('.list-pane .edge')).bottom) <= 0.5; })()"
check "一行的标题对着圆心，按钮在卡片竖着的正中（防：按钮歪在上面）" "(() => {
  const el = $D.note('offered'), text = el.querySelector('.find-card-title span');
  return Math.abs($D.mid(text) - $D.mid(el.querySelector('.find-card-badge'))) <= 0.5 && $D.oneLine(text)
    && [...el.querySelectorAll('.find-card-acts button')].every((one) => Math.abs($D.mid(one) - $D.mid(el)) <= 0.5); })()"

# —— 点了才找：进度、停下、继续
ab eval "$D.btn($D.note('offered'), '查找').click()" >/dev/null
expect "点「查找」：叫后台找这个分类，变成在找" "$D.calls() === 'start:' + $D.cat('写作方法') && $D.title($D.note('finding')) === '正在查找可放入「写作方法」的内容'"
check "名字整个写在一行里，不从「「」后面折开（防：「写作方法」断成两行）" "$D.oneLine($D.note('finding').querySelector('.find-card-name'))"
check "进度条从 0 开始，右边写查到第几条，按钮只有「停止」" \
  "$D.count($D.note('finding')) === '0 / ' + window.__n && $D.bar($D.note('finding')) === '0' && $D.buttons($D.note('finding')).join() === '停止'"
check "进度条和条数在一行、竖着居中，条数靠在进度条右边、和推文右边对齐（防：数字掉到下一行）" "(() => {
  const el = $D.note('finding'), bar = el.querySelector('[role=progressbar]'), n = el.querySelector('.find-card-count');
  return Math.abs($D.mid(bar) - $D.mid(n)) <= 0.5 && $D.box(n).left > $D.box(bar).right
    && Math.abs($D.box(n).right - $D.box(el.querySelector('.find-card-main')).right) <= 0.5; })()"
ab eval "$D.finds().progress($D.cat('写作方法'), { asked: 2 }, [$D.loose()[0]]); true" >/dev/null
expect "后台每问完一条说一声：进度跟着走（防：一直停在 0，以为卡住了）" \
  "$D.count($D.note('finding')) === '2 / ' + window.__n && $D.bar($D.note('finding')) === String(Math.round(200 / window.__n))"
# 接口暂时不通，后台正等着自己接着问（第 18 张；2026-12-15 用户：到了限制解除自动续上，这时要有提示）
ab eval "$D.finds().progress($D.cat('写作方法'), { waiting: { until: new Date(Date.now() + 12000).toISOString(), why: 'busy' } }, [$D.loose()[0]]); true" >/dev/null
expect "太频繁、正等着：还在找、进度不动，进度条下面一个小钟写「请求太频繁，稍后自动继续」，不写出错，按钮只有「停止」（防：停在半路要用户点）" \
  "$D.waitNote($D.note('finding')) === '请求太频繁，稍后自动继续' && !!$D.note('finding').querySelector('.find-card-note [data-size]') \
  && $D.count($D.note('finding')) === '2 / ' + window.__n && $D.problem($D.note('finding')) === '' && $D.buttons($D.note('finding')).join() === '停止'"
check "那一句和进度条左边对齐，在进度条下面" "(() => { const el = $D.note('finding');
  const bar = $D.box(el.querySelector('.find-card-progress')), line = $D.box(el.querySelector('.find-card-note'));
  return Math.abs(line.left - bar.left) <= 0.5 && line.top >= bar.bottom; })()"
ab eval "$D.finds().progress($D.cat('写作方法'), { waiting: { until: new Date(Date.now() + 3 * 3600e3).toISOString(), why: 'busy' } }, []); true" >/dev/null
expect "要等几个小时的（一天的额度用完了）：写几点接着找" \
  "/^所选模型的额度暂时用完了，(明天 )?\\d{1,2}:\\d{2} 自动继续$/.test($D.waitNote($D.note('finding')))"
ab eval "$D.finds().progress($D.cat('写作方法'), { waiting: undefined }, []); true" >/dev/null
expect "接着问了：那一句没了" "$D.waitNote($D.note('finding')) === '' && !!$D.note('finding')"
ab eval "$D.btn($D.note('finding'), '停止').click()" >/dev/null
expect "点「停止」：叫后台停下，进度条停在查到的那一条，能关掉、能继续，不写出错" \
  "$D.calls().endsWith('stop:' + $D.cat('写作方法')) && $D.title($D.note('stopped')) === '已停止查找可放入「写作方法」的内容' \
  && $D.count($D.note('stopped')) === '2 / ' + window.__n && $D.problem($D.note('stopped')) === '' && $D.buttons($D.note('stopped')).join() === '关闭,继续'"
ab eval "$D.btn($D.note('stopped'), '继续').click()" >/dev/null
expect "点「继续」：接着找，不从头来（防：查过的又发一遍）" "$D.calls().endsWith('start:' + $D.cat('写作方法')) && $D.count($D.note('finding')) === '2 / ' + window.__n"

# —— 找到了：查看、全部放入、撤销
ab eval "(() => { const [a, b] = $D.loose(); window.__a = a; window.__b = b;
  $D.finds().progress($D.cat('写作方法'), { state: 'done', asked: window.__n, found: [a, b] }, [a, b]); return true; })()" >/dev/null
expect "找完了：写找到几条，没有进度条，右边「关闭」「查看」「全部放入」" \
  "$D.title($D.note('done')) === '找到 2 条可放入「写作方法」的内容' && $D.bar($D.note('done')) === '' \
  && $D.buttons($D.note('done')).join() === '关闭,查看,全部放入'"
check "找到的还在尚未归类里，没被放进去（防：没点就放了）" "$D.cats(window.__a).length === 0 && $D.cats(window.__b).length === 0"
ab eval "$D.btn($D.note('done'), '查看').click()" >/dev/null
expect "点「查看」：列出是哪几条，最后一项是全部放入" "$D.heading() === '可放入「写作方法」的 2 条' && $D.menu().length === 3 && $D.menu().at(-1) === '全部放入「写作方法」'"
ab eval "(() => { const lead = window.__fakeShell.items.find((i) => i.id === window.__b).lead.split('\n')[0].trim();
  $D.choose(lead); return true; })()" >/dev/null
expect "点其中一条：打开它（防：只是关了菜单）" "Number($S.selected()?.dataset.itemId) === window.__b"
ab eval "$D.btn($D.note('done'), '全部放入').click()" >/dev/null
expect "全部放入：两条都放进去，离开尚未归类，那一行没了" \
  "$D.cats(window.__a).includes($D.cat('写作方法')) && $D.cats(window.__b).includes($D.cat('写作方法')) \
  && !$S.rows().some((r) => [window.__a, window.__b].includes(Number(r.dataset.itemId))) && $D.notes().length === 0"
check "提示条说放进了哪个分类、能撤销" "$D.toast().includes('「写作方法」') && !!$D.undo()"
ab eval "$D.undo().click()" >/dev/null
expect "撤销：放回尚未归类，那一行又回来（防：撤了列表回来了、那一行没回来）" \
  "$D.cats(window.__a).length === 0 && $D.cats(window.__b).length === 0 && $D.title($D.note('done')) === '找到 2 条可放入「写作方法」的内容'"
ab eval "$D.btn($D.note('done'), '全部放入').click()" >/dev/null
expect "再放一次" "$D.notes().length === 0"
ab eval "$D.cmd('KeyZ', 'z')" >/dev/null
expect "⌘Z 也撤得回来" "$D.cats(window.__a).length === 0 && !!$D.note('done')"
ab eval "$D.btn($D.note('done'), '关闭').click()" >/dev/null
expect "点「关闭」：叫后台不再列，那一行没了" "$D.calls().endsWith('close:' + $D.cat('写作方法')) && $D.notes().length === 0"

# —— 没问通、好几个等着点
ab eval "(() => { const F = window.__fakeShell.filing.finds;
  F.progress(0, {}, []);
  F.finds = [
    { category: $D.cat('AI 工具'), state: 'stopped', asked: 3, total: window.__n, found: [], problem: '密钥无效或已过期' },
    { category: $D.cat('生图提示词'), state: 'offered', asked: 0, total: window.__n, found: [] },
    { category: $D.cat('一人公司'), state: 'offered', asked: 0, total: window.__n - 1, found: [] },
  ];
  F.progress(0, {}, [$D.loose()[0]]); return true; })()" >/dev/null
expect "没问通：进度条停在第几条，下面写为什么，按钮是「重试」" \
  "$D.count($D.note('stopped')) === '3 / ' + window.__n && $D.problem($D.note('stopped')) === '出错：密钥无效或已过期' \
  && $D.buttons($D.note('stopped')).join() === '关闭,重试'"
check "好几个分类等着点：并成一块，几个名字都列出来（防：一个分类一块堆满列表顶上）" \
  "$D.notes().filter((one) => one.dataset.find === 'offered').length === 1 && $D.chips($D.note('offered')) === '生图提示词 一人公司'"
check "等着点的排在最上面" "$D.notes()[0].dataset.find === 'offered'"
ab eval "$D.btn($D.note('offered'), '不用').click()" >/dev/null
expect "点「不用」：两个一起不找了" "$D.calls().endsWith('close:' + $D.cat('生图提示词') + ',' + $D.cat('一人公司')) && !$D.note('offered')"
ab eval "$D.btn($D.note('stopped'), '重试').click()" >/dev/null
expect "点「重试」：接着找" "$D.calls().endsWith('start:' + $D.cat('AI 工具')) && !!$D.note('finding')"

# —— 一个分类那一页也有这一块，和尚未归类那块是同一件事：一处点了另一处跟着变（2026-12-15 用户定）
ab eval "(() => { const F = window.__fakeShell;
  const made = (id, name, initials) => ({ id, name, initials, icon: null, parent: null });
  F.categoriesOutside((was) => [...was, made(951, '露营', 'ly'), made(952, '徒步', 'tb')]);
  F.filing.finds.finds = [951, 952].map((category) => ({ category, state: 'offered', asked: 0, total: window.__n, found: [] }));
  F.filing.finds.progress(0, {}, []); return true; })()" >/dev/null
expect "侧栏多了两个新分类" "!!$D.side('露营') && !!$D.side('徒步')"
ab eval "$D.openCat('露营')" >/dev/null
expect "进了空着的「露营」那一页：空状态下面一块，只问这一个分类，不列胶囊（防：新分类那一页什么都没有，得回尚未归类才看得到）" \
  "$S.title() === '露营' && $D.notes().length === 1 && $D.title($D.note('offered')) === '要不要在尚未归类中查找可放入此分类的内容？' && $D.chips($D.note('offered')) === ''"
check "那一块在空状态那段话下面、在那一栏正中，一行的标题对着圆心，按钮竖着居中（防：贴在左边、压着说明）" "(() => {
  const el = $D.note('offered'), empty = document.querySelector('.list-pane .empty-state'), said = empty.querySelector('.empty-state-note');
  const mid = (b) => b.left + b.width / 2;
  const text = el.querySelector('.find-card-title span'), acts = el.querySelector('.find-card-acts');
  return $D.box(el).top > $D.box(said).bottom && Math.abs(mid($D.box(el)) - mid($D.box(empty))) <= 0.5 && $D.oneLine(text)
    && Math.abs($D.mid(text) - $D.mid(el.querySelector('.find-card-badge'))) <= 0.5 && Math.abs($D.mid(acts) - $D.mid(el)) <= 0.5; })()"
ab eval "$D.btn($D.note('offered'), '查找').click()" >/dev/null
expect "在「露营」那一页点「查找」：只找这一个，变成在找" "$D.calls().endsWith('start:951') && !!$D.note('finding') && !$D.note('offered')"
ab eval "$D.row().click()" >/dev/null
expect "回到尚未归类：「露营」在找，「徒步」还等着问，胶囊只剩「徒步」（防：两处各管各的，一处点了另一处还在问）" \
  "$S.title() === '尚未归类' && $D.title($D.note('finding')) === '正在查找可放入「露营」的内容' && $D.chips($D.note('offered')) === '徒步'"
ab eval "$D.btn($D.note('offered'), '不用').click()" >/dev/null
expect "在尚未归类点「不用」：「徒步」不问了" "$D.calls().endsWith('close:952') && !$D.note('offered')"
ab eval "$D.openCat('徒步')" >/dev/null
expect "到「徒步」那一页：那一块也没了，只剩空状态（防：一处选了，另一处还显示）" "$S.title() === '徒步' && $D.notes().length === 0 && !!document.querySelector('.list-pane .empty-state')"
ab eval "$D.openCat('露营')" >/dev/null
expect "回到「露营」那一页：跟着在找，进度和尚未归类那边一样" "$D.title($D.note('finding')) === '正在查找可放入「露营」的内容' && $D.count($D.note('finding')) === '0 / ' + window.__n"
ab eval "$D.finds().progress(951, { asked: 5 }, []); true" >/dev/null
expect "后台说问了几条：这一页的进度也跟着走" "$D.count($D.note('finding')) === '5 / ' + window.__n"

# —— 有内容的分类（改了分类说明以后）：那一块在列表最上面，和尚未归类那块一样宽、一样对齐
ab eval "(() => { const F = window.__fakeShell.filing.finds;
  F.finds = [...F.finds, { category: $D.cat('Skill'), state: 'offered', asked: 0, total: window.__n, found: [] }];
  F.progress(0, {}, []); return true; })()" >/dev/null
ab eval "$D.openCat('Skill')" >/dev/null
expect "进了「Skill」那一页：列表最上面一块，问的是这一个分类" "$S.title() === 'Skill' && $S.rows().length > 0 && $D.title($D.note('offered')) === '要不要在尚未归类中查找可放入此分类的内容？'"
check "在第一条上面，左右边是每一条灰块的左右边，圆在头像那一列（防：有内容时也窄窄地居中，和列表对不齐）" "(() => {
  const el = $D.note('offered'), row = $S.rows()[0], near = (a, b) => Math.abs(a - b) <= 0.5;
  const edge = (side) => parseFloat(getComputedStyle(row, '::before')[side]);
  return $D.box(el).bottom <= $D.box(row).top && near($D.box(el).left, $D.box(row).left + edge('left'))
    && near($D.box(el).right, $D.box(row).right - edge('right'))
    && near($D.box(el.querySelector('.find-card-badge')).left, $D.box(row.firstElementChild).left); })()"
