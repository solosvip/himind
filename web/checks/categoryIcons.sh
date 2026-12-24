# 网页检查：分类的图标（browserCheck.sh 拼进来跑，自己开页、用 browserCheck.sh 里的 open_shell 和 $S；待定第 32 张）。
# 侧栏每个分类照名字自动配一个图标；右键（或「⋯」）「更换图标」开一块格子：上面搜索、先一行推荐、再按组排全部，
# 点一个或 ↩ 换上，改名不动自己挑的，「恢复自动选择」回到照名字配；详情里的分类胶囊、放进分类的小面板跟着用分类自己的图标。
# 图标是哪个，比的是画出来的形状（svg 的 path），不看名字。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell ""
ab eval "$(cat <<'JS'
window.__ci = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$, $$ = S.$$;
  const label = (el) => el.querySelector('.nav-row-label')?.textContent ?? '';
  const rows = () => $$('.sb-cat[data-sort]');
  const row = (name) => rows().find((r) => label(r) === name);
  const shape = (el) => el?.querySelector('svg path')?.getAttribute('d') ?? '';
  const rowIcon = (name) => shape(row(name)?.querySelector('.nav-row-lead'));
  const cat = (name) => F().categories.find((c) => c.name === name);
  const pick = () => $('.panel .icon-pick');
  const field = () => pick()?.querySelector('input');
  const list = () => pick()?.querySelector('.icon-pick-list');
  const sections = () => $$('.panel .icon-pick-list section').map((s) => s.getAttribute('aria-label'));
  const cells = (section) => $$(`.panel .icon-pick-list section${section ? `[aria-label="${section}"]` : ''} .icon-cell`);
  const pressed = () => $$('.panel .icon-cell[aria-pressed="true"]');
  const hi = () => $('.panel .icon-cell[data-hi]');
  const foot = () => pick()?.querySelector('.icon-pick-foot');
  const reset = () => [...(foot()?.querySelectorAll('button') ?? [])].find((b) => b.textContent === '恢复自动选择');
  const menu = () => $$('.menu:not([data-leaving]) .menu-item .menu-name').map((one) => one.textContent);
  const choose = (name) => $$('.menu:not([data-leaving]) .menu-item').find((one) => one.querySelector('.menu-name')?.textContent === name)?.click();
  const rightClick = (name) => {
    const r = row(name).getBoundingClientRect();
    return !row(name).dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: r.left + 60, clientY: r.top + 10 }));
  };
  // 叫后台换图标的最后一条（别的请求随时会发，只看这一条路）
  const sent = () => F().sent.filter((m) => m.type === 'request' && m.path === '/v1/categories/icon').at(-1) ?? null;
  const tag = (name) => $$('.info-bar [data-row="categories"] .tag').find((t) => t.querySelector('.tag-label')?.textContent === name);
  // 侧栏各分类画了几种不同的图标
  const kinds = () => new Set(rows().map((r) => shape(r.querySelector('.nav-row-lead'))).filter(Boolean)).size;
  // 现在用的（选中样子的）全是这个形状
  const pressedIs = (d) => pressed().length >= 1 && pressed().every((c) => shape(c) === d);
  // 格子贴着这一行（下面放不下就到上面）、整块在窗口里
  const fits = (name) => {
    const p = S.box(pick().closest('.panel')), r = S.box(row(name));
    const gap = Math.max(p.top - r.bottom, r.top - p.bottom);
    return gap >= -1 && gap <= 12 && p.left >= 0 && p.right <= innerWidth && p.bottom <= innerHeight;
  };
  // 一组里一行八格，格子是一样大的正方形
  const eight = (section) => {
    const c = cells(section), tops = c.slice(0, 9).map((one) => S.box(one).top), b = S.box(c[0]);
    return tops.slice(0, 8).every((t) => t === tops[0]) && tops[8] > tops[0] && b.width === b.height && c.every((one) => S.box(one).width === b.width);
  };
  // 放进分类的小面板：每行前面（勾选框后面）的图标和侧栏那个分类的一样
  const pickRowsMatch = () => {
    const r = $$('.panel .pick-row');
    return r.length === 5 && r.every((one) => shape(one.querySelector(':scope > .icon')) === rowIcon(one.querySelector('.pick-name').textContent));
  };
  return {
    rows, row, label, shape, rowIcon, cat, pick, field, list, sections, cells, pressed, hi, foot, reset, menu, choose, rightClick, sent, tag,
    kinds, pressedIs, fits, eight, pickRowsMatch,
  };
})();
JS
)" >/dev/null
I=window.__ci
expect "外壳画出来了，分类也要到了" "$I.rows().length === 5 && !!$I.row('写作方法')"
check "侧栏的分类不再全是同一个标签：新原型的五个分类照名字配出五个不同的图标（防：分类一多分不出谁是谁）" "$I.kinds() === 5"
check "没挑过的分类后台不记图标（自动配的是网页照名字现算的，改名、名单加词都跟着准）" "window.__fakeShell.categories.every((c) => c.icon === null)"

# —— 右键开菜单，换图标
check "右键一个分类：网页自己接住（不出系统的右键菜单）" "$I.rightClick('写作方法')"
expect "菜单是「重命名」「更换图标」「分类说明」「新建子分类」「移到」「删除分类」，和「⋯」的一样" "JSON.stringify($I.menu()) === JSON.stringify(['重命名', '更换图标', '分类说明', '新建子分类', '移到', '删除分类'])"
ab eval "window.__ci_before = $I.rowIcon('写作方法'); $I.choose('更换图标')" >/dev/null
expect "点「更换图标」：菜单收起，开出图标格子，焦点在上面的搜索框里（直接打字就能搜）" \
  "!document.querySelector('.menu:not([data-leaving])') && !!$I.pick() && document.activeElement === $I.field() && $I.field().placeholder === '搜索图标'"
check "格子贴着这一行、整块在窗口里（防：右键在行尾时面板伸出窗口）" "$I.fits('写作方法')"
check "最上面一组「推荐」（照名字配得上的），再按名单分组排全部" "$I.sections()[0] === '推荐' && $I.sections().length >= 10 && $I.cells('推荐').length >= 1 && $I.cells('推荐').length <= 8"
check "推荐的第一个就是侧栏上现在画的那个，而且是选中的样子（现在用的就这一个）" \
  "$I.shape($I.cells('推荐')[0]) === window.__ci_before && $I.cells('推荐')[0].getAttribute('aria-pressed') === 'true' && $I.pressedIs(window.__ci_before)"
check "一行八格（看推荐下面第一组，推荐可能不满一行），格子是正方形、一样大" "$I.eight($I.sections()[1])"
check "每格悬停写着这个图标是什么（关键词的第一个）" "$I.cells().every((c) => !!c.dataset.tip && c.getAttribute('aria-label') === c.dataset.tip)"
check "没自己挑过：底下写「根据分类名称自动选择」，没有「恢复自动选择」" "$I.foot().textContent.startsWith('根据分类名称自动选择') && !$I.reset()"
check "格子下面还有没露出来的：底边淡出一截（防：滚动条藏着，看上去像只有这么几个）" "$I.list().dataset.more === 'below' && getComputedStyle($I.list()).maskImage.includes('gradient')"
ab eval "$I.list().scrollTop = $I.list().scrollHeight / 2; $I.list().dispatchEvent(new Event('scroll'))" >/dev/null
expect "滚到中间：上下两边都淡出" "$I.list().dataset.more === 'both'"
ab eval "$I.list().scrollTop = $I.list().scrollHeight; $I.list().dispatchEvent(new Event('scroll'))" >/dev/null
expect "滚到底：只有上边淡出" "$I.list().dataset.more === 'above'"

# —— 搜、用键盘挑
ab keyboard type "没有这个词" >/dev/null
expect "搜一个什么都对不上的：写「没有匹配的图标」" "$I.cells().length === 0 && $I.pick().querySelector('.pick-none')?.textContent === '没有匹配的图标'"
ab eval "$I.field().select()" >/dev/null
ab keyboard type "猫" >/dev/null
expect "搜「猫」：只剩搜到的一组，没有分组小标题，第一个亮着、是猫（关键词开头就是的排前面）" \
  "$I.sections().join() === '搜索结果' && !$I.pick().querySelector('.icon-pick-h') && $I.hi() === $I.cells()[0] && $I.cells()[0].dataset.tip === '猫'"
ab eval "window.__ci_cat = $I.shape($I.cells()[0])" >/dev/null
ab press Enter >/dev/null
expect "↩ 换上亮着的：格子收起，侧栏那一行马上是猫" "!$I.pick() && $I.rowIcon('写作方法') === window.__ci_cat && window.__ci_cat !== window.__ci_before"
check "后台记下的是自己挑的那个名字（叫后台的是 /v1/categories/icon，正文写着编号和图标名）" \
  "$I.cat('写作方法').icon === 'cat' && JSON.stringify(JSON.parse($I.sent()?.body ?? '{}')) === JSON.stringify({ id: $I.cat('写作方法').id, icon: 'cat' })"

ab eval "$I.row('写作方法').querySelector('.sb-more').click()" >/dev/null
expect "点「⋯」也是这个菜单" "$I.menu().includes('更换图标')"
ab eval "$I.choose('更换图标')" >/dev/null
expect "再开：底下写「已自选图标」和一颗「恢复自动选择」；选中的是猫" "!!$I.reset() && $I.foot().textContent.startsWith('已自选图标') && $I.pressedIs(window.__ci_cat)"
ab press ArrowDown >/dev/null
ab press ArrowRight >/dev/null
expect "没打字时 ↓ 走进格子、→ 往右一格：亮的是推荐里的第二个" "$I.hi() === $I.cells()[1] && document.activeElement === $I.field()"
ab press Escape >/dev/null
expect "Esc：格子收起，什么都没换" "!$I.pick() && $I.rowIcon('写作方法') === window.__ci_cat && $I.cat('写作方法').icon === 'cat'"

# —— 改名：自己挑过的不动，没挑过的跟着新名字配
ab eval "$I.row('写作方法').querySelector('.sb-more').click()" >/dev/null
expect "「⋯」开了" "$I.menu().includes('重命名')"
ab eval "$I.choose('重命名')" >/dev/null
expect "那一行变成输入框" "!!$S.\$('.sb-edit')"
ab keyboard type "旅行攻略" >/dev/null
ab press Enter >/dev/null
expect "挑过猫的改名成「旅行攻略」：还是猫（防：改名把自己挑的冲掉）" "!!$I.row('旅行攻略') && $I.rowIcon('旅行攻略') === window.__ci_cat && $I.cat('旅行攻略').icon === 'cat'"
ab eval "$I.rightClick('旅行攻略')" >/dev/null
expect "右键改过名的这个" "$I.menu().includes('更换图标')"
ab eval "$I.choose('更换图标')" >/dev/null
expect "格子开了" "!!$I.reset()"
check "推荐照新名字配（第一个是旅行），现在用的猫不在推荐里也照样是选中的样子" "$I.cells('推荐')[0]?.dataset.tip === '旅行' && $I.pressedIs(window.__ci_cat)"
ab eval "window.__ci_trip = $I.shape($I.cells('推荐')[0]); $I.reset().click()" >/dev/null
expect "点「恢复自动选择」：格子收起，侧栏照名字配成旅行；后台不再记图标" \
  "!$I.pick() && $I.rowIcon('旅行攻略') === window.__ci_trip && $I.cat('旅行攻略').icon === null && JSON.parse($I.sent().body).icon === null"

# —— 别处用的也是分类自己的图标
ab eval "$I.row('生图提示词').querySelector('.nav-row').click()" >/dev/null
expect "看「生图提示词」：列表里只有它里面的" "$S.title() === '生图提示词' && $S.rows().length > 0"
ab eval "$S.rows()[0].click()" >/dev/null
expect "打开一条：详情「分类」一行的胶囊前面是「生图提示词」自己的图标，和侧栏的一样（防：别处还是一个个灰标签）" "!!$I.tag('生图提示词') && $I.shape($I.tag('生图提示词')) === $I.rowIcon('生图提示词')"
ab eval "$S.\$('.detail-body [data-act=\"cat\"]').click()" >/dev/null
expect "放进分类的小面板：每个分类前面也是它自己的图标" "$I.pickRowsMatch()"
ab press Escape >/dev/null
expect "Esc 关掉" "!document.querySelector('.panel')"
