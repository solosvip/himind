# 网页检查：分类（browserCheck.sh 拼进来跑，接在 readState.sh 后面、用 browserCheck.sh 里的 open_shell 和 $S；第 1 段第 13 张工单）。
# 新原型的几条改写过来：拖动排序（按住直接拖、别的行让开、按下没挪动还是点开）、拖动的影子（浮起来的那一行用「拖动中」的影子）、
# 分类跟着走（这一段只有 X：点正在看的来源回到它的全部、废纸篓里也一样；换到别的来源时分类、废纸篓跟着走是 nav 的小测试管）、
# 数字跟着变里分类那部分（收进一条带分类的，侧栏分类旁、工具栏的条数一起加）。
# 还有：侧栏的分类和条数、点开一个分类、空着的分类说怎么放进来、放进分类的小面板（勾选、打字筛、新建、T、菜单）、
# 详情里的分类标签（点了去那个分类、有「‹」回来、× 移出）、新建改名删除和撤销、把推文拖进分类和拖到「新建分类」上、Esc 取消。
# 每个 ✓ 后面写着它防什么问题。鼠标拖都用真鼠标（ab mouse），和人拖的一样。
ab set viewport 1440 900 >/dev/null
open_shell ""
ab eval "$(cat <<'JS'
window.__cats = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$, $$ = S.$$;
  const rows = () => $$('.sb-cat[data-sort]');
  const label = (el) => el.querySelector('.nav-row-label')?.textContent ?? '';
  const names = () => rows().map(label);
  const row = (name) => rows().find((r) => label(r) === name);
  const count = (name) => row(name)?.querySelector('.nav-row-count')?.textContent ?? '';
  const cat = (name) => F().categories.find((c) => c.name === name);
  const inside = (name) => F().items.filter((i) => i.source === 'x' && !i.trashed && (i.categories ?? []).includes(cat(name)?.id)).length;
  const item = (id) => F().items.find((i) => i.id === id);
  const has = (id, name) => (item(id)?.categories ?? []).includes(cat(name)?.id);
  const ids = () => S.rows().map((r) => Number(r.dataset.itemId));
  const rowOf = (id) => $(`.item-row[data-item-id="${id}"]`);
  const catBtn = (id) => rowOf(id)?.querySelector('[data-act="cat"]');
  const panel = () => $('.panel');
  const picks = () => $$('.panel .pick-row').map((r) => r.querySelector('.pick-name').textContent);
  const pickRow = (name) => $$('.panel .pick-row').find((r) => r.querySelector('.pick-name').textContent === name);
  const state = (name) => pickRow(name)?.dataset.state;
  const hi = () => $('.panel .pick-row[data-hi] .pick-name')?.textContent ?? '';
  const toasts = () => $$('.toast:not([data-leaving]) .toast-message').map((t) => t.textContent);
  const undo = (text) => { const t = $$('.toast').find((one) => one.querySelector('.toast-message')?.textContent === text); t?.querySelector('.toast-action')?.click(); return !!t; };
  const xy = (el, dx = 0, dy = 0) => { const r = el.getBoundingClientRect(); return `${Math.round(r.left + r.width / 2 + dx)} ${Math.round(r.top + r.height / 2 + dy)}`; };
  const type = (el, text) => { Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(el, text); el.dispatchEvent(new Event('input', { bubbles: true })); return true; };
  const key = (el, k) => el.dispatchEvent(new KeyboardEvent('keydown', { key: k, bubbles: true, cancelable: true }));
  // 只认开着的菜单：关掉的还在淡出（慢的机器上最多留一秒）时点不着它，别点到上一个菜单里的那一项
  const menu = () => $$('.menu:not([data-leaving]) .menu-item .menu-name').map((one) => one.textContent);
  const pick = (name) => $$('.menu:not([data-leaving]) .menu-item').find((one) => one.querySelector('.menu-name')?.textContent === name)?.click();
  const edit = () => $('.sb-edit');
  const tags = () => $$('.info-bar [data-row="categories"] .tag-label').map((t) => t.textContent);
  const addTag = () => $('.info-bar [data-act="cat"]');
  return { rows, names, row, count, cat, inside, item, has, ids, rowOf, catBtn, panel, picks, pickRow, state, hi, toasts, undo, xy, type, key, menu, pick, edit, tags, addTag };
})();
JS
)" >/dev/null
C=window.__cats
expect "外壳画出来了，分类也要到了" "$S.rows().length > 0 && $C.rows().length > 0"
mouse_off() { ab mouse move 700 880 >/dev/null; }
# 点菜单里的一项：先等菜单开出来、有这一项（慢的机器上点了「⋯」菜单晚一点才出来）
menu_pick() { expect "菜单里有「$1」" "$C.menu().includes('$1')" && ab eval "$C.pick('$1')" >/dev/null; }

if section 1 侧栏、放进分类、新建改名删除; then
# —— 侧栏的分类
check "「全部推文」下面是小标题「分类」和各个分类，照后台的顺序（各来源共用一套），再隔开是废纸篓" "$S.\$('.sb-sec-cat')?.textContent === '分类' && JSON.stringify($C.names()) === JSON.stringify(window.__fakeShell.categories.map((c) => c.name)) && $S.scopeRow('').compareDocumentPosition($C.rows()[0]) === Node.DOCUMENT_POSITION_FOLLOWING && $C.rows().at(-1).compareDocumentPosition($S.scopeRow('废纸篓')) === Node.DOCUMENT_POSITION_FOLLOWING"
expect "每个分类右边是这个来源里有几条（条数和分类分开要，晚一点到；防：写的是各来源加起来的，或者全是 0）" "$C.names().every((n) => $C.count(n) === ($C.inside(n) ? String($C.inside(n)) : ''))"
check "分类的图标是灰的（不是来源那种强调色；照名字配的哪个图标见 categoryIcons.sh）" "getComputedStyle($C.rows()[0].querySelector('.nav-row-lead')).color === $S.color('--c-icon')"
check "平时没有「拖到此处新建分类」那一行（只在拖着内容时有）" "!document.querySelector('[data-drop=\"newcat\"]')"
first=$(ab eval "$C.names()[0]"); first=${first//\"/}
ab eval "$C.row('$first').querySelector('.nav-row').click()" >/dev/null
expect "点「$first」：标题换成分类名，工具栏条数是这个分类里几条，列表里只有这个分类里的" "$S.title() === '$first' && $S.\$('.list-pane .tb-count')?.textContent === String($C.inside('$first')) && $C.ids().length > 0 && $C.ids().every((id) => $C.has(id, '$first'))"
check "侧栏里这个分类那一行选着，「全部推文」不再选着" "$C.row('$first').querySelector('.nav-row').hasAttribute('aria-current') && !$S.scopeRow('').hasAttribute('aria-current')"
check "从侧栏点进来的没有「‹」（侧栏是最上一层）" "!document.querySelector('.list-pane [aria-label^=\"返回\"]')"
# 分类跟着走：这一段只有 X，点正在看的来源回到它的全部；废纸篓里也一样
ab eval "$S.\$('[data-source=x]').click()" >/dev/null
expect "在分类里再点一下正在看的来源 X：回到它的全部推文" "$S.title() === '全部推文' && $S.scopeRow('').hasAttribute('aria-current')"
ab eval "$C.row('$first').querySelector('.nav-row').click()" >/dev/null
expect "又进了这个分类" "$S.title() === '$first'"
ab eval "$S.slotKey(1)" >/dev/null
expect "在分类里按 ⌘1（就是 X）：回到 X 的全部推文" "$S.title() === '全部推文'"

# —— 数字跟着变：收进一条带这个分类的，侧栏分类旁、工具栏的条数一起加
ab eval "$C.row('$first').querySelector('.nav-row').click()" >/dev/null
expect "进了「$first」" "$S.title() === '$first' && $S.rows().length > 0"
ab eval "window.__catN = $C.inside('$first'); window.__fakeShell.add({ authorHandle: 'cat_check', lead: '带分类收进来的一条', wire: { categories: [$C.cat('$first').id] } })" >/dev/null
expect "收进一条带「$first」的推文：侧栏这个分类旁加 1，工具栏条数也加 1，它出现在这一页最上面（防：分类的数字要重开才变）" "$C.count('$first') === String(window.__catN + 1) && $S.\$('.list-pane .tb-count')?.textContent === String(window.__catN + 1) && $C.item($C.ids()[0])?.lead === '带分类收进来的一条'"
check "数字不写千位逗号" "!/\\d,\\d{3}/.test($S.\$('.sb').innerText)"

# —— 放进分类的小面板（行上的标签按钮）
ab eval "$S.\$('[data-source=x]').click()" >/dev/null
expect "回到全部推文" "$S.title() === '全部推文' && $S.rows().length > 2"
target=$(ab eval "$C.ids().find((id) => !$C.has(id, 'Skill') && !$C.has(id, 'AI 工具'))")
ab eval "window.__t = $target; $C.rowOf(window.__t).scrollIntoView({ block: 'center' })" >/dev/null
expect "找到一条不在「Skill」「AI 工具」里的" "!!$C.catBtn(window.__t)"
check "行上的标签按钮在星星右边（复制路径、打开原帖在「更多」里，界面整理第 02 张），悬停说明是「放进分类」T" \
  "(() => { const acts = [...$C.rowOf(window.__t).querySelectorAll('[data-act]')].map((b) => b.dataset.act); const b = $C.catBtn(window.__t); \
  return JSON.stringify(acts) === JSON.stringify(['star', 'cat']) && b.dataset.tip === '放进分类' && b.dataset.tipKey === 'T'; })()"
ab eval "window.__open0 = Number($S.selected()?.dataset.itemId ?? 0); $C.catBtn(window.__t).click()" >/dev/null
expect "点它：贴着按钮下面开小面板，搜索框已经聚焦，每个分类一行（防：开在别处、要先点一下才能打字）" "!!$C.panel() && $C.panel().contains(document.activeElement) && document.activeElement.tagName === 'INPUT' && JSON.stringify($C.picks()) === JSON.stringify($C.names()) && $S.box($C.panel()).top >= $S.box($C.catBtn(window.__t)).bottom"
check "面板宽是令牌 panel-w（量排版的宽：打开时那一下放大还在走也不碍事），底下写「勾选立即生效，可放进多个分类」" "$C.panel().offsetWidth === $S.px('--panel-w') && $S.\$('.panel .pick-foot').textContent === '勾选立即生效，可放进多个分类'"
check "点标签按钮不打开这一条" "Number($S.selected()?.dataset.itemId ?? 0) === window.__open0"
check "它不在的分类都没打勾，亮着的是第一行" "$C.state('Skill') === 'off' && $C.state('AI 工具') === 'off' && $C.hi() === $C.names()[0]"
ab eval "window.__skillN = $C.inside('Skill'); window.__fakeShell.pause(); $C.pickRow('Skill').click()" >/dev/null
check "勾「Skill」：后台还没回话，勾已经打上，行上的标签按钮已经是强调色（防：等后台才变，点了像没点）" "$C.state('Skill') === 'on' && $C.catBtn(window.__t).getAttribute('aria-pressed') === 'true'"
ab eval "window.__fakeShell.resume()" >/dev/null
expect "后台那边这条进了「Skill」；面板还开着，可以接着勾" "$C.has(window.__t, 'Skill') && !!$C.panel()"
check "勾选不出提示条（结果就在眼前）" "$C.toasts().length === 0"
expect "侧栏「Skill」旁的数字加 1" "$C.count('Skill') === String(window.__skillN + 1)"
ab eval "$C.pickRow('AI 工具').click()" >/dev/null
expect "再勾「AI 工具」：一条可以在几个分类里" "$C.has(window.__t, 'Skill') && $C.has(window.__t, 'AI 工具') && $C.state('AI 工具') === 'on'"
ab eval "$C.pickRow('AI 工具').click()" >/dev/null
expect "再点一下「AI 工具」：移出来，勾也没了" "!$C.has(window.__t, 'AI 工具') && $C.state('AI 工具') === 'off' && $C.has(window.__t, 'Skill')"
ab eval "window.__fakeShell.setOnline(false)" >/dev/null
expect "后台停了" "!!document.querySelector('[role=status]')"
ab eval "$C.pickRow('写作方法').click()" >/dev/null
expect "后台没开时勾「写作方法」：勾改回去，行上的按钮也改回去，提示条说「放进分类失败：无法连接后台」（防：界面上勾了，其实没放进去）" "$C.state('写作方法') === 'off' && !$C.has(window.__t, '写作方法') && $C.toasts().includes('放进分类失败：无法连接后台')"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
expect "后台起来了，面板还开着" "!document.querySelector('[role=status]') && !!$C.panel()"
# 打字筛、键盘走、新建
ab eval "$C.type(document.activeElement, '写作')" >/dev/null
expect "打「写作」：只留名字里有这两个字的，最后多一行「新建分类「写作」」" "JSON.stringify($C.picks()) === JSON.stringify(['写作方法', '新建分类「写作」'])"
ab eval "$C.type(document.activeElement, '方法')" >/dev/null
expect "打「方法」：只剩「写作方法」，已经有这个名字的不出「新建」（只有名字完全一样才算有）" "JSON.stringify($C.picks()) === JSON.stringify(['写作方法', '新建分类「方法」'])"
ab eval "$C.type(document.activeElement, '读书笔记')" >/dev/null
expect "打一个没有的名字：只剩「新建分类「读书笔记」」，它亮着" "JSON.stringify($C.picks()) === JSON.stringify(['新建分类「读书笔记」']) && $C.hi() === '新建分类「读书笔记」'"
ab eval "$S.holdToasts()" >/dev/null
ab press Enter >/dev/null
expect "按 ↩：新建「读书笔记」并把这条放进去；侧栏最后多出这个分类；搜索框清空，列表里有它、打着勾" "$C.has(window.__t, '读书笔记') && $C.names().at(-1) === '读书笔记' && document.activeElement.value === '' && $C.state('读书笔记') === 'on'"
expect "在面板里新建出提示条「已新建分类「读书笔记」并放入」，带撤销" "$C.toasts().includes('已新建分类「读书笔记」并放入')"
ab press ArrowDown >/dev/null
expect "↓ 往下走一行" "$C.hi() === $C.names()[1]"
ab press Escape >/dev/null
expect "Esc：面板关掉，焦点回到标签按钮，详情没跟着关" "!$C.panel() && document.activeElement === $C.catBtn(window.__t) && !!$S.selected()"
check "点得到提示条上的「撤销」（提示条还没走）" "$C.undo('已新建分类「读书笔记」并放入')"
ab eval "$S.letToastsGo()" >/dev/null
expect "点提示条上的「撤销」：「读书笔记」没了，不再出「已删除」那一条（撤的是刚才那一下新建）" "!$C.names().includes('读书笔记') && !$C.cat('读书笔记') && !$C.toasts().some((t) => t.startsWith('已删除'))"

# —— T、菜单的「放进分类」
ab eval "$C.rowOf(window.__t).click()" >/dev/null
expect "选中这一条" "Number($S.selected()?.dataset.itemId) === window.__t"
ab eval "document.activeElement.blur(); $S.hit('KeyT', 't')" >/dev/null
expect "按 T：给选中的那条开小面板，贴着它那一行的标签按钮" "!!$C.panel() && $S.box($C.panel()).top >= $S.box($C.catBtn(window.__t)).bottom && $C.state('Skill') === 'on'"
ab press Escape >/dev/null
expect "Esc 关掉" "!$C.panel()"
ab eval "$C.rowOf(window.__t).querySelector('.item-row-menu').click()" >/dev/null
expect "「更多」菜单里，「标星」后面是「放进分类」" "(() => { const m = $C.menu(); const i = m.indexOf('放进分类'); return i > 0 && /标星/.test(m[i - 1]); })()"
menu_pick '放进分类'
expect "点它：菜单关掉，开小面板" "!document.querySelector('.menu') && !!$C.panel()"
ab press Escape >/dev/null
expect "Esc 关掉" "!$C.panel()"

# —— 详情里的分类
ab eval "$C.rowOf(window.__t).click()" >/dev/null
expect "打开这一条：最底下一条「分类」写着它在的分类（照侧栏的顺序），后面「＋」悬停说明「放进分类」T" "JSON.stringify($C.tags()) === JSON.stringify($C.names().filter((n) => $C.has(window.__t, \
  n))) && $C.addTag()?.dataset.tip === '放进分类' && $C.addTag().dataset.tipKey === 'T'"
check "顶上工具栏不再放一颗标签按钮（防：同一件事顶上、底下各一颗）" "!$S.\$('.detail-body .tb [data-act=\"cat\"]')"
ab eval "$C.addTag().click()" >/dev/null
expect "点「＋」：小面板贴着它往上开（防：往下开，出了窗口）" "!!$C.panel() && $S.box($C.panel()).bottom <= $S.box($C.addTag()).top + 1"
ab eval "$C.pickRow('写作方法').click()" >/dev/null
expect "勾「写作方法」：详情里马上多一个标签（防：要关了详情再开才看得到）" "$C.tags().includes('写作方法') && $C.has(window.__t, '写作方法')"
ab press Escape >/dev/null
expect "Esc 关掉面板，详情还开着" "!$C.panel() && Number($S.selected()?.dataset.itemId) === window.__t"
ab eval "[...document.querySelectorAll('.info-bar .tag')].find((t) => t.querySelector('.tag-label')?.textContent === '写作方法') \
.querySelector('.tag-x').click()" >/dev/null
expect "点标签上的 ×：从「写作方法」移出，标签没了" "!$C.has(window.__t, '写作方法') && !$C.tags().includes('写作方法')"
check "× 的悬停说明写清移出哪个" "[...document.querySelectorAll('.info-bar [data-row=categories] .tag-x')].every((x) => /^移出「.+」$/.test(x.dataset.tip))"
ab eval "[...document.querySelectorAll('.info-bar .tag-name')].find((t) => t.textContent === 'Skill').click()" >/dev/null
expect "点标签上的名字「Skill」：去看这个分类，标题是「Skill」" "$S.title() === 'Skill' && $C.row('Skill').querySelector('.nav-row').hasAttribute('aria-current')"
check "从内容里点进来的：左上角有「‹」，悬停说明是「返回 全部推文」⌘[" "(() => { const b = $S.\$('.list-pane [aria-label=\"返回 全部推文\"]'); return !!b && b.dataset.tip === '返回 全部推文' && b.dataset.tipKey === '⌘['; })()"
check "「‹」到标题隔 8（DESIGN.md 工具栏）" "Math.round($S.box($S.\$('.list-pane .tb-h')).left - $S.box($S.\$('.list-pane [aria-label=\"返回 全部推文\"]').closest('.capsule')).right) === 8"
ab eval "$S.navKey('back')" >/dev/null
expect "⌘[ 回去：回到全部推文，还开着刚才看的那条" "$S.title() === '全部推文' && Number($S.selected()?.dataset.itemId) === window.__t && !!$S.\$('.detail-body [data-act=\"cat\"]')"

# —— 新建、改名、删除（立即生效，提示条上能撤销）
ab eval "$S.\$('[data-new-category]').click()" >/dev/null
expect "点「分类」旁的「＋」：最后多一行输入框，已经聚焦，占位写「分类名称，回车保存」" "!!$C.edit() && document.activeElement === $C.edit() && $C.edit().placeholder === '分类名称，回车保存'"
ab press Escape >/dev/null
expect "Esc：不建了，输入框没了" "!$C.edit()"
ab eval "$S.\$('[data-new-category]').click()" >/dev/null
expect "再点「＋」" "document.activeElement === $C.edit()"
ab keyboard type "读书" >/dev/null
ab press Enter >/dev/null
expect "打「读书」回车：建好排在最后，马上去看它；后台那边也有了" "$C.names().at(-1) === '读书' && !!$C.cat('读书') && $S.title() === '读书' && !$C.edit()"
expect "新分类里还没有东西：说「X 中尚无「读书」」，教怎么放进来" "$S.\$('.list-pane .empty-state')?.textContent.includes('X 中尚无「读书」') === true && $S.\$('.list-pane .empty-state').textContent.includes('将内容拖到左侧的此分类上，或选中后按 T 放进此分类。')"
at=$(ab eval "$C.xy($C.row('读书'))"); ab mouse move ${=at//\"/} >/dev/null
expect "鼠标停在分类上：数字的位置换成「⋯」" "getComputedStyle($C.row('读书').querySelector('.sb-more')).opacity === '1'"
ab eval "$C.row('读书').querySelector('.sb-more').click()" >/dev/null
expect "点「⋯」：菜单是「重命名」「更换图标」「分类说明」「新建子分类」「移到」「删除分类」（换图标的检查在 categoryIcons.sh）" \
  "JSON.stringify($C.menu()) === JSON.stringify(['重命名', '更换图标', '分类说明', '新建子分类', '移到', '删除分类'])"
menu_pick '重命名'
expect "点「重命名」：那一行原地变成输入框，原来的名字选好了" "!!$C.edit() && $C.edit().value === '读书' && $C.edit().selectionStart === 0 && $C.edit().selectionEnd === 2"
ab keyboard type "读书笔记" >/dev/null
ab press Enter >/dev/null
expect "打新名字回车：侧栏、标题、后台都换成「读书笔记」" "$C.names().at(-1) === '读书笔记' && $S.title() === '读书笔记' && !!$C.cat('读书笔记') && !$C.cat('读书')"
ab eval "$C.row('读书笔记').querySelector('.sb-more').click()" >/dev/null
menu_pick '重命名'
expect "再改名" "!!$C.edit()"
ab keyboard type "Skill" >/dev/null
ab press Enter >/dev/null
expect "改成已经有的名字「Skill」：没改成，提示条说名字重了，还叫「读书笔记」（防：两个分类同名分不清）" "$C.names().includes('读书笔记') && $C.toasts().some((t) => t.startsWith('修改失败') && t.includes('Skill'))"
ab eval "$C.row('读书笔记').querySelector('.sb-more').click()" >/dev/null
menu_pick '删除分类'
expect "删除正看着的分类：不先问，立即没了；回到全部推文；提示条「已删除分类「读书笔记」」带撤销" "!$C.names().includes('读书笔记') && $S.title() === '全部推文' && $C.toasts().includes('已删除分类「读书笔记」')"
ab eval "$S.navKey('back')" >/dev/null
expect "⌘[ 退回删掉的那一页：说「此分类不存在」，不会又被送走" "$S.\$('.list-pane .empty-state')?.textContent.includes('此分类不存在') === true"
ab eval "$S.navKey('forward')" >/dev/null
expect "⌘] 回到全部推文" "$S.title() === '全部推文'"
# 删一个里面有东西的，再撤销：照原来的名字回到原来的位置，里面的回到里面
ab eval "window.__before = JSON.stringify($C.names()); window.__skillIn = window.__fakeShell.items.filter((i) => (i.categories ?? []).includes($C.cat('Skill').id)).map((i) => i.id).sort(); $C.row('Skill').querySelector('.sb-more').click()" >/dev/null
menu_pick '删除分类'
expect "删掉「Skill」：侧栏没了它，原来在里面的那几条还在、只是不在这个分类里了" "!$C.names().includes('Skill') && !$C.cat('Skill') && window.__skillIn.every((id) => !!$C.item(id))"
expect "提示条「已删除分类「Skill」」带撤销" "$C.toasts().includes('已删除分类「Skill」')"
check "点得到提示条上的「撤销」（提示条还没走）" "$C.undo('已删除分类「Skill」')"
expect "点「撤销」：「Skill」回到原来的位置，原来在里面的都回到里面，数字也回来" "JSON.stringify($C.names()) === window.__before && JSON.stringify(window.__fakeShell.items.filter((i) => (i.categories ?? []).includes($C.cat('Skill')?.id)).map((i) => i.id).sort()) === JSON.stringify(window.__skillIn) && $C.count('Skill') === String(window.__skillIn.filter((id) => $C.item(id).source === 'x').length)"
no_page_errors "分类：侧栏、放进分类、新建改名删除"
fi

if section 2 拖动; then
# —— 拖动排序（照新原型 拖动排序.js、拖动的影子.js）
sort_drag() { # 第几个分类，往下拖几像素（负的往上），拖着时要查的（可空）
  local from=$(ab eval "$C.xy($C.rows().at($1), -40)"); from=${from//\"/}
  local x=${from% *} y=${from#* } k
  ab mouse move $x $y >/dev/null; ab mouse down >/dev/null
  for k in 1 2 3 4 5 6 7 8; do ab mouse move $x $(( y + $2 * k / 8 )) >/dev/null; done
  [[ -n ${3:-} ]] && eval "$3"
  ab mouse up >/dev/null
  sleep 0.5
}
ab eval "window.__order = $C.names(); window.__page = $S.title()" >/dev/null
gap=$(ab eval "Math.round($S.box($C.rows()[1]).top - $S.box($C.rows()[0]).top)")
sort_drag 0 $(( gap * 2 )) 'expect "拖着第一个分类：它浮起来跟着手走（只有它一个），别的行让开" "document.querySelectorAll(\".sort-lift\").length === 1 && $C.rows().some((r) => r.classList.contains(\"sort-shift\") && r.style.transform)"; expect "浮起来的那一行用「拖动中」的影子（和拖卡片一样），白底" "getComputedStyle(document.querySelector(\".sort-lift\")).boxShadow === $S.shadow(\"--sh-drag\") && getComputedStyle(document.querySelector(\".sort-lift\")).backgroundColor === $S.color(\"--c-block\")"'
expect "第一个分类往下拖两行高，松手落到第三个；后台存了新顺序（关掉再开还是这个顺序）" "JSON.stringify($C.names()) === JSON.stringify([window.__order[1], window.__order[2], window.__order[0], ...window.__order.slice(3)]) && JSON.stringify(window.__fakeShell.categories.map((c) => c.name)) === JSON.stringify($C.names())"
check "拖完不会顺带点开它" "$S.title() === window.__page"
sort_drag -1 -400
expect "最后一个往上拖过头：落到最上面" "$C.names()[0] === window.__order.at(-1)"
ab eval "window.__order = $C.names()" >/dev/null
sort_drag 1 $gap 'ab press Escape >/dev/null'
expect "拖到一半按 Esc：滑回原处，顺序不变" "JSON.stringify($C.names()) === JSON.stringify(window.__order) && !document.querySelector(\".sort-lift, .sort-settle\")"
sort_drag 0 2
expect "按下只挪了 2 像素就松手：还是点开它" "$S.title() === window.__order[0]"
ab eval "$S.\$('[data-source=x]').click()" >/dev/null
expect "回到全部推文" "$S.title() === '全部推文' && $S.rows().length > 2"

# —— 把推文拖进分类（照新原型 拖放.js）
mouse_off
item_drag() { # 拖哪一条（编号），拖到哪（xy 的式子），拖着时要查的（可空），松手前按的键（可空）
  local from=$(ab eval "$C.xy($C.rowOf($1).querySelector('.item-row-avatar'))"); from=${from//\"/}
  local to=$(ab eval "$2"); to=${to//\"/}
  local x=${from% *} y=${from#* } tx=${to% *} ty=${to#* } k
  ab mouse move $x $y >/dev/null; ab mouse down >/dev/null
  for k in 1 2 3 4 5 6 7 8 9 10; do ab mouse move $(( x + (tx - x) * k / 10 )) $(( y + (ty - y) * k / 10 )) >/dev/null; done
  sleep 0.3
  [[ -n ${3:-} ]] && eval "$3"
  [[ -n ${4:-} ]] && ab press $4 >/dev/null
  ab mouse up >/dev/null
  sleep 0.6
}
ab eval "$S.holdToasts()" >/dev/null
drag_target=$(ab eval "$C.ids().find((id) => !$C.has(id, '一人公司'))")
ab eval "window.__d = $drag_target; window.__oneN = $C.inside('一人公司'); window.__open0 = Number($S.selected()?.dataset.itemId ?? 0); $C.rowOf(window.__d).scrollIntoView({ block: 'center' })" >/dev/null
item_drag window.__d "$C.xy($C.row('一人公司'))" 'expect "拖起来缩成一张小卡片跟着光标走：头像、名字、开头一句；那一行在列表里淡下去" "(() => { const t = document.querySelector(\".drag-token\"); return !!t && t.querySelector(\".drag-card-head b\")?.textContent === $C.item(window.__d).author_name && $C.rowOf(window.__d).hasAttribute(\"data-drag-src\"); })()"; expect "拖到「一人公司」上：那一行出灰块，卡片下面写「放进「一人公司」」" "$C.row(\"一人公司\").hasAttribute(\"data-drop-hover\") && document.querySelector(\".drag-label\")?.textContent === \"放进「一人公司」\" && getComputedStyle(document.querySelector(\".drag-label\")).opacity === \"1\""; expect "拖着的时候分类下面多出「拖到此处新建分类」" "!!document.querySelector(\"[data-drop=newcat]\")"'
expect "松手：这条放进了「一人公司」，侧栏数字加 1，卡片没了、「拖到此处新建分类」也收起来" "$C.has(window.__d, '一人公司') && $C.count('一人公司') === String(window.__oneN + 1) && !document.querySelector('.drag-token') && !document.querySelector('[data-drop=newcat]')"
check "松手这一下不算点开那一条（防：拖完详情换成了它）" "Number($S.selected()?.dataset.itemId ?? 0) === window.__open0"
expect "放进去不在眼前：提示条「已将「…」放进「一人公司」」带撤销" "$C.toasts().some((t) => /^已将「.+」放进「一人公司」$/.test(t))"
check "点得到提示条上的「撤销」（提示条还没走）" "$C.undo($C.toasts().find((t) => t.endsWith('放进「一人公司」')))"
ab eval "$S.letToastsGo()" >/dev/null
expect "点「撤销」：这条又不在「一人公司」里了，数字回去" "!$C.has(window.__d, '一人公司') && $C.count('一人公司') === String(window.__oneN)"
item_drag window.__d "$C.xy($C.row('一人公司'))" '' Escape
expect "拖到一半按 Esc：卡片飞回去，什么都没变" "!$C.has(window.__d, '一人公司') && !document.querySelector('.drag-token') && !$C.rowOf(window.__d).hasAttribute('data-drag-src')"
item_drag window.__d "$C.xy($S.\$('.list-pane .tb-h'))"
expect "松在不是落点的地方：卡片飞回去，什么都没变" "!document.querySelector('.drag-token') && (window.__fakeShell.items.find((i) => i.id === window.__d).categories ?? []).every((id) => window.__fakeShell.categories.some((c) => c.id === id))"
ab eval "window.__catCount = $C.names().length" >/dev/null
item_drag window.__d "$C.xy($C.rows().at(-1), 0, $S.box($C.rows()[1]).top - $S.box($C.rows()[0]).top)" 'expect "拖到「拖到此处新建分类」上：卡片下面写「新建分类并放入」" "document.querySelector(\".drag-label\")?.textContent === \"新建分类并放入\""'
expect "松手：建了一个「新分类」放进去，那一行马上变成输入框让人起名（名字选好了，直接打字就改）" "window.__fakeShell.categories.length === window.__catCount + 1 && $C.edit()?.selectionEnd === 3 && $C.has(window.__d, '新分类') && !!$C.edit() && $C.edit().value === '新分类' && document.activeElement === $C.edit()"
ab press Escape >/dev/null
expect "Esc：就叫「新分类」" "$C.names().at(-1) === '新分类' && !$C.edit()"
other=$(ab eval "$C.ids().find((id) => id !== window.__d)")
ab eval "window.__o = $other; $C.rowOf(window.__o).scrollIntoView({ block: 'center' })" >/dev/null
item_drag window.__o "$C.xy($C.rows().at(-1), 0, $S.box($C.rows()[1]).top - $S.box($C.rows()[0]).top)"
expect "再拖一条到「新建分类」上：起名「新分类 2」，不和已有的重（防：名字重了，拖进来的没放进去）" "$C.has(window.__o, '新分类 2') && !!$C.edit() && $C.edit().value === '新分类 2'"
ab press Escape >/dev/null
# 在正文字上：要先按住一会儿才拖得动（免得和选字冲突）
text_from=$(ab eval "$C.xy($C.rowOf(window.__o).querySelector('.item-row-lead'))"); text_from=${text_from//\"/}
# 按下马上拖：按下和挪动在同一刻送进去（分两条命令送，慢的机器上两条之间就过了按住的那一会儿）
ab eval "window.__press = (sel) => { const el = $C.rowOf(window.__o).querySelector(sel), r = el.getBoundingClientRect(), x = r.left + r.width / 2, y = r.top + r.height / 2;
  const fire = (type, dx, dy) => (type === 'pointerdown' ? el : document).dispatchEvent(new PointerEvent(type, { bubbles: true, cancelable: true, button: 0, buttons: type === 'pointerup' ? 0 : 1, pointerId: 1, isPrimary: true, clientX: x + dx, clientY: y + dy }));
  fire('pointerdown', 0, 0); fire('pointermove', 30, 20); const lifted = 'dragging' in document.documentElement.dataset; fire('pointercancel', 30, 20); return lifted; }; true" >/dev/null
check "对照：在头像上按下马上拖，拖得起来（这样送进去的按下和挪动是认的）" "window.__press('.item-row-avatar') === true"
expect "放掉，卡片飞回去" "!document.querySelector('.drag-token')"
check "在正文字上按下马上拖：不拖起来（是在选字）" "window.__press('.item-row-lead') === false"
expect "什么都没拖起来" "!document.querySelector('.drag-token') && !('dragging' in document.documentElement.dataset)"
ab mouse move ${=text_from} >/dev/null; ab mouse down >/dev/null
sleep 0.45
check "按住一会儿：这一行浮起来，阴影落在灰色圆角块上、四周的白边不浮（待定第 30 张；防：浮起来的是带白边的整行方框）" "(() => { const row = $C.rowOf(window.__o), plate = getComputedStyle(row, '::before'); return 'lifting' in row.dataset && getComputedStyle(row).boxShadow === 'none' && plate.boxShadow !== 'none' && parseFloat(plate.borderTopLeftRadius) === $S.px('--r-row'); })()"
ab mouse move $(( ${text_from% *} + 30 )) $(( ${text_from#* } + 20 )) >/dev/null
expect "在正文字上按住一会儿再拖：拖起来了" "!!document.querySelector('.drag-token')"
ab press Escape >/dev/null
ab mouse up >/dev/null
expect "Esc 放弃" "!document.querySelector('.drag-token')"
mouse_off
# —— 从窗口外面改的（AI 经本地接口、别的窗口），不用重开就看得到（待定第 140 张）
ab eval "window.__names0 = $C.names().join(); true" >/dev/null
ab eval "window.__fakeShell.categoriesOutside((was) => [...was, { id: 901, name: '外面建的', initials: '', icon: null, parent: null }])" >/dev/null
expect "外面建了一个：侧栏马上多一行，排在最后（防：要退出重开才看得到）" "$C.names().join() === window.__names0 + ',外面建的'"
ab eval "window.__fakeShell.categoriesOutside((was) => was.map((one) => (one.id === 901 ? { ...one, name: '外面改的' } : one)))" >/dev/null
expect "外面改了名字：侧栏跟着改" "$C.names().at(-1) === '外面改的'"
ab eval "$S.\$('[data-new-category]').click()" >/dev/null
expect "自己正在写新分类的名字" "document.activeElement === $C.edit()"
ab keyboard type "正在写" >/dev/null
ab eval "window.__fakeShell.categoriesOutside((was) => was.filter((one) => one.id !== 901))" >/dev/null
expect "这时外面删了一个：那一行没了，写到一半的字还在、还能接着写（防：名单一换，输入框跟着没了）" \
  "$C.names().filter((name) => name).join() === window.__names0 && $C.edit()?.value === '正在写' && document.activeElement === $C.edit()"
ab press Enter >/dev/null
expect "回车建好：只多一个，不重复（防：名单变了和新建的回话各加一次）" "$C.names().filter((name) => name === '正在写').length === 1"
no_page_errors "分类：拖动"
fi
