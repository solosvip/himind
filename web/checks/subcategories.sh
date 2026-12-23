# 网页检查：子分类（browserCheck.sh 拼进来跑，自己开页、用 browserCheck.sh 里的 open_shell 和 $S；快速决策和技能第 09 张）。
# 侧栏里一棵树，打开时都收着，点名字展开、再点收起（第 16 张）；子分类在上一层下面缩一格；拖着内容停在上一层上自己展开；点上一层看到下面全部的；新建、移到、拖着换位置、两种删法和撤销；
# 详情、放进分类的小面板、⌘K 里写「生图提示词 › 人像」。分类图标再宽也不压到名字。鼠标拖用真鼠标（ab mouse）。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 1300 >/dev/null
open_shell ""
ab eval "$(cat <<'JS'
window.__sc = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$, $$ = S.$$;
  const label = (el) => el.querySelector('.nav-row-label')?.textContent ?? '';
  const rows = () => $$('.sb-cat[data-drop^="cat:"]');
  const row = (name) => rows().find((r) => label(r) === name);
  const x = (name) => S.box(row(name).querySelector('.nav-row-label')).left;
  const count = (name) => Number(row(name).querySelector('.nav-row-count')?.textContent || 0);
  const cat = (name) => F().categories.find((c) => c.name === name);
  // 侧栏画出来的：子分类前面写「›」
  const tree = () => named(rows());
  // 眼睛看得到的：收着的那几个子分类不算
  const named = (list) => list.map((r) => (r.dataset.sub === undefined ? '' : '›') + label(r)).join(' ');
  const seen = () => named(rows().filter((r) => S.box(r.closest('.sb-kids') ?? r).height >= 1));
  // 展开着、已经停稳了的：里面几行的高都露出来了
  const settled = (name) => {
    const kids = row(name).nextElementSibling, height = S.box(kids).height;
    return height === S.box(kids.firstElementChild).height && height >= 30 * kids.querySelectorAll('.sb-cat').length;
  };
  // 后台存的：子分类前面写「›」
  const saved = () => F().categories.map((c) => (c.parent === null ? '' : '›') + c.name).join(' ');
  const live = () => F().items.filter((i) => i.source === 'x' && !i.trashed);
  // 这几个分类里一共几条（两处都在的只算一条）
  const inside = (...names) => live().filter((i) => names.some((n) => (i.categories ?? []).includes(cat(n).id))).length;
  const click = (name) => row(name).querySelector('.nav-row').click();
  const menus = () => $$('.menu:not([data-leaving])').map((m) => [...m.querySelectorAll('.menu-item .menu-name')].map((one) => one.textContent));
  const choose = (name) => {
    const all = $$('.menu:not([data-leaving]) .menu-item');
    all.findLast((one) => one.querySelector('.menu-name')?.textContent === name).click();
  };
  const more = (name) => row(name).querySelector('.sb-more').click();
  const edit = () => $('.sb-edit');
  // 输入框里的字从哪儿开始
  const typedAt = () => S.box(edit()).left + parseFloat(getComputedStyle(edit()).paddingLeft) + parseFloat(getComputedStyle(edit()).borderLeftWidth);
  const tag = () => $$('.info-bar [data-row="categories"] .tag-label').map((t) => t.textContent);
  const picks = () => $$('.panel .pick-row').map((r) => ({
    name: r.querySelector('.pick-name').textContent, at: S.box(r.querySelector('.pick-name')).left,
    on: r.getAttribute('aria-checked') === 'true' || r.getAttribute('aria-selected') === 'true',
  }));
  // 小面板里一共八个：第 2～4 个是子分类，同一层的名字左边在一条线上、子分类更靠里
  const picksAligned = () => {
    const p = picks().map((one) => one.at), sub = p.slice(1, 4), top = [p[0], ...p.slice(4)];
    return p.length === 8 && new Set(sub).size === 1 && new Set(top).size === 1 && sub[0] > top[0];
  };
  // 新建子分类的输入框在「产品图」和「Skill」之间，字和子分类的名字对齐
  const editInPlace = () => {
    const top = S.box(edit()).top;
    return document.activeElement === edit() && top > S.box(row('产品图')).top && top < S.box(row('Skill')).top && typedAt() === x('产品图');
  };
  // 拖着的内容现在停在哪一行上
  const under = () => label($('[data-drop-hover]'));
  const lift = () => $('.sort-lift');
  // 拖着子分类时：它停在自己那一组里（不低于「产品图」下面一行），鼠标路过的行没有变亮的
  const keptInside = (gap) => {
    const lit = (r) => getComputedStyle(r.querySelector('.nav-row'), '::before').backgroundColor !== 'rgba(0, 0, 0, 0)';
    const quiet = rows().every((r) => r.closest('.sort-lift') || r.querySelector('[data-selected]') || !lit(r));
    return !!lift() && S.box(lift()).top < S.box(row('产品图')).top + 2 * gap && quiet;
  };
  const at = (name) => { const b = S.box(row(name)); return `${Math.round(b.left + 80)} ${Math.round(b.top + b.height / 2)}`; };
  // 列表里第一条的头像正中（从这儿拖）
  const avatar = () => {
    const b = S.box($('[data-item-id] .item-row-avatar'));
    return `${Math.round(b.left + b.width / 2)} ${Math.round(b.top + b.height / 2)}`;
  };
  return {
    avatar, rows, row, x, count, cat, tree, seen, settled, under, saved, live, inside, click, menus, choose, more,
    edit, editInPlace, tag, picks, picksAligned, lift, keptInside, at,
  };
})();
// 种几个子分类：上一层自己的、子分类的、两处都在的各有几条
(() => {
  const f = window.__fakeShell, mk = (id, name) => ({ id, name, initials: '', icon: null, parent: 1 });
  f.categories = [f.categories[0], mk(901, '人像'), mk(902, '风景'), mk(903, '产品图'), ...f.categories.slice(1)];
  window.__sc.live().forEach((i, n) => { if (n % 3 === 0) i.categories = [1, 901]; else if (n % 5 === 0) i.categories = [902]; });
  f.setOnline(false);
})();
1
JS
)" >/dev/null
C=window.__sc
ab wait 300 >/dev/null; ab eval "window.__fakeShell.setOnline(true)" >/dev/null

# —— 展开、收起
expect "打开时都收着，只看到最上层的" "$C.seen() === '生图提示词 Skill 一人公司 AI 工具 写作方法'"
check "名字后面有小箭头的只有「生图提示词」（防：没有子分类的也画一个，点了什么都不出来）" \
  "$C.rows().filter((r) => r.querySelector('.nav-row-fold')).length === 1 && !!$C.row('生图提示词').querySelector('[aria-expanded=\"false\"] .nav-row-fold')"
ab eval "$C.click('生图提示词')" >/dev/null
expect "点一下名字：看它的内容，子分类也展开了" "$S.title() === '生图提示词' && $C.seen() === $C.tree() && $C.settled('生图提示词')"
ab eval "$C.click('生图提示词')" >/dev/null
expect "再点一下：收起，还在看它的内容" "$S.title() === '生图提示词' && $C.seen() === '生图提示词 Skill 一人公司 AI 工具 写作方法'"
ab eval "$C.click('生图提示词')" >/dev/null; ab eval "$C.click('风景')" >/dev/null; ab eval "$C.click('生图提示词')" >/dev/null
expect "看着子分类时点上一层：收起，看上一层的内容" "$S.title() === '生图提示词' && $C.seen() === '生图提示词 Skill 一人公司 AI 工具 写作方法'"
ab eval "window.dispatchEvent(new KeyboardEvent('keydown', { code: 'BracketLeft', key: '[', metaKey: true, bubbles: true, cancelable: true }))" >/dev/null
expect "退回到「风景」：上一层自己展开（防：正看着的那一行藏在里面，侧栏上哪儿都没亮）" "$S.title() === '风景' && $C.settled('生图提示词')"
ab eval "$S.\$('[data-foot=settings]').click()" >/dev/null
expect "到设置去一趟" "!!document.querySelector('.settings') && !document.querySelector('.sb-kids')"
ab eval "$S.\$('[data-leave]').click()" >/dev/null
expect "回来以后展开着的还展开着" "$S.title() === '风景' && $C.settled('生图提示词')"

# —— 侧栏的样子
expect "子分类摆在上一层下面，别的分类照旧" "$C.tree() === '生图提示词 ›人像 ›风景 ›产品图 Skill 一人公司 AI 工具 写作方法'"
check "子分类的名字都往里缩同样一格，上一层的名字和别的分类对齐" \
  "$C.x('人像') > $C.x('生图提示词') && $C.x('人像') === $C.x('风景') && $C.x('风景') === $C.x('产品图') && $C.x('生图提示词') === $C.x('Skill')"
check "每一行的图标都不比图标那一列宽（防：「风景」配的那座山压到名字上）" \
  "$C.rows().every((r) => $S.box(r.querySelector('.nav-row-lead svg')).width <= $S.box(r.querySelector('.nav-row-lead')).width)"
# 树先照分类名单画出来，数字晚一点才从后台回来（2026-12-14 CI 上快了一步，读到还没数字的侧栏）：等它回来再比
expect "上一层的数连子分类一起算，两处都在的只算一条；子分类只数自己的" \
  "$C.count('生图提示词') === $C.inside('生图提示词', '人像', '风景', '产品图') && $C.count('人像') === $C.inside('人像') && $C.count('风景') === $C.inside('风景')"
ab eval "$C.click('生图提示词')" >/dev/null
expect "点上一层：下面全部的都在（防：放进子分类的在上一层找不到了）" \
  "$S.title() === '生图提示词' && $S.\$('.list-pane .tb-count')?.textContent === String($C.count('生图提示词'))"
ab eval "$C.click('风景')" >/dev/null
expect "点子分类：只有它自己的" "$S.title() === '风景' && $S.\$('.list-pane .tb-count')?.textContent === String($C.inside('风景'))"
check "只有「风景」那一行是选中的（防：上一层也跟着亮）" "$C.rows().filter((r) => r.querySelector('[data-selected]')).length === 1 && !!$C.row('风景').querySelector('[data-selected]')"

# —— 详情、放进分类的小面板
ab eval "$C.click('人像')" >/dev/null
expect "详情里写整条路，已经在子分类里的不再单写上一层" "$S.title() === '人像' && $C.tag().join() === '生图提示词 › 人像'"
ab eval "document.querySelector('.detail-pane .info-bar [data-act=\"cat\"]').click()" >/dev/null
expect "放进分类的小面板：子分类一样缩一格，同一层的名字左边对齐（防：图标宽窄不一，名字跟着左右错）" \
  "$C.picksAligned()"
ab keyboard type "人像" >/dev/null
expect "在小面板里打字筛：写整条路（防：只剩一个「人像」，看不出是谁下面的）" "$C.picks()[0]?.name === '生图提示词 › 人像'"
ab press Escape >/dev/null
expect "小面板收起" "!document.querySelector('.panel .pick-row')"
ab press Meta+k >/dev/null
expect "⌘K 开出来" "!!document.querySelector('.cmdk input, .palette input, [role=\"dialog\"] input')"
ab keyboard type "风景" >/dev/null
expect "⌘K 里也写整条路" "document.body.innerText.includes('生图提示词 › 风景')"
ab press Escape >/dev/null; ab press Escape >/dev/null

# —— 新建、移到
ab eval "$C.more('生图提示词')" >/dev/null
expect "有子分类的：能新建子分类，不能移到别的分类下面（最多两层）" "$C.menus().length === 1 && $C.menus()[0].join() === '重命名,更换图标,分类说明,新建子分类,删除分类'"
ab eval "$C.choose('新建子分类')" >/dev/null
expect "点「新建子分类」：在它最后一个子分类下面出来一行输入框，和子分类的名字左边对齐" \
  "!!$C.edit() && $C.editInPlace()"
ab keyboard type "插画" >/dev/null; ab press Enter >/dev/null
expect "回车：「插画」建在生图提示词下面，后台也这么存" "$C.saved().startsWith('生图提示词 ›人像 ›风景 ›产品图 ›插画 Skill') && $C.tree() === $C.saved()"
ab eval "$C.more('插画')" >/dev/null
expect "子分类的菜单里没有「新建子分类」（最多两层）" "$C.menus()[0]?.join() === '重命名,更换图标,分类说明,移到,删除分类'"
ab eval "$C.choose('移到')" >/dev/null
expect "「移到」：最上层，和别的几个分类（没有它现在的上一层）" "$C.menus()[1]?.join() === '最上层,Skill,一人公司,AI 工具,写作方法'"
ab eval "$C.choose('写作方法')" >/dev/null
expect "移到「写作方法」下面，侧栏和后台都是" "$C.saved().endsWith('写作方法 ›插画') && $C.tree() === $C.saved()"
ab eval "$C.more('插画')" >/dev/null
expect "再开它的菜单" "$C.menus().length === 1"
ab eval "$C.choose('移到')" >/dev/null
expect "下一级开出来" "$C.menus().length === 2"
ab eval "$C.choose('最上层')" >/dev/null
expect "移回最上层" "$C.cat('插画').parent === null && $C.tree() === $C.saved() && $C.x('插画') === $C.x('Skill')"

# —— 拖着换位置
sub_drag() {  # 名字 往下拖几像素 拖着时查的一句
  local from=$(ab eval "$C.at('$1')"); from=${from//\"/}
  local x=${from% *} y=${from#* } k
  ab mouse move $x $y >/dev/null; ab mouse down >/dev/null
  for k in 1 2 3 4 5 6 7 8; do ab mouse move $x $(( y + $2 * k / 8 )) >/dev/null; done
  eval "$3"
  ab mouse up >/dev/null
}
gap=$(ab eval "Math.round($S.box($C.row('风景')).top - $S.box($C.row('人像')).top)")
sub_drag 生图提示词 $(( gap * 2 )) \
  'expect "拖上一层：连子分类一整块浮起来（防：只拖走一行，子分类留在原地）" "$C.lift()?.querySelectorAll(\".sb-cat\").length === 4"'
expect "松手：子分类跟着上一层一起换了位置" "$C.saved().startsWith('Skill 一人公司 生图提示词 ›人像 ›风景 ›产品图') && $C.tree() === $C.saved()"
sub_drag 人像 $(( gap * 6 )) \
  'expect "子分类拖远了：停在自己那一组的最后，路过的行不亮（防：看着像能放进别的分类）" "$C.keptInside($gap)"'
expect "松手：只在自己那几个里换了位置" "$C.saved().includes('生图提示词 ›风景 ›产品图 ›人像 ') && $C.tree() === $C.saved()"

# —— 拖着内容停在上一层上：自己展开，挪到别的分类上自己收起
ab eval "$C.more('插画')" >/dev/null
expect "「插画」的菜单开着" "$C.menus().length === 1"
ab eval "$C.choose('移到')" >/dev/null
expect "下一级开着" "$C.menus().length === 2"
ab eval "$C.choose('AI 工具')" >/dev/null
expect "移到「AI 工具」下面：它自己展开，看得到「插画」去了哪儿" "$C.tree() === $C.saved() && $C.settled('AI 工具') && $C.seen().includes('AI 工具 ›插画')"
fold_all() { ab eval "['生图提示词', 'AI 工具'].forEach((n) => $C.row(n).querySelector('[aria-expanded=\"true\"]')?.click())" >/dev/null; }
to_row() {  # 把光标（拖着东西）分几步挪到这个分类的名字上
  local to=$(ab eval "$C.at('$1')"); to=${to//\"/}
  local tx=${to% *} ty=${to#* } k
  for k in 1 2 3 4 5 6; do ab mouse move $(( mx + (tx - mx) * k / 6 )) $(( my + (ty - my) * k / 6 )) >/dev/null; done
  mx=$tx my=$ty
}
fold_all
expect "都收起来了" "$C.seen() === 'Skill 一人公司 生图提示词 AI 工具 写作方法'"
drag_from=$(ab eval "$C.avatar()"); drag_from=${drag_from//\"/}
mx=${drag_from% *} my=${drag_from#* }
ab mouse move $mx $my >/dev/null; ab mouse down >/dev/null
to_row 生图提示词
expect "拖着一条停在「生图提示词」上：它自己展开，光标还在它上面" "$C.settled('生图提示词') && $C.under() === '生图提示词'"
to_row 风景
expect "接着挪到里面的「风景」上：不收，落点是「风景」" "$C.settled('生图提示词') && $C.under() === '风景'"
to_row 'AI 工具'
before_y=$my
expect "往下挪到「AI 工具」上：前一个照旧开着（待定第 147 张），它也展开" \
  "$C.seen() === 'Skill 一人公司 生图提示词 ›风景 ›产品图 ›人像 AI 工具 ›插画 写作方法' && $C.settled('AI 工具') && $C.settled('生图提示词')"
check "光标下还是「AI 工具」那一行，一点没跑；顶上不垫空（防：上面一收，这一行往上跑，松手放进了别的分类；垫一块空看着像出错）" \
  "$C.under() === 'AI 工具' && Math.abs($S.box($C.row('AI 工具')).top + $S.box($C.row('AI 工具')).height / 2 - $before_y) <= 1 && !document.querySelector('.sb-hold')"
to_row Skill
expect "往上挪到没有子分类的「Skill」上：前面展开的都还开着，落点是「Skill」" "$C.seen() === 'Skill 一人公司 生图提示词 ›风景 ›产品图 ›人像 AI 工具 ›插画 写作方法' && $C.under() === 'Skill'"
to_row 'AI 工具'
expect "再挪回「AI 工具」：开着" "$C.settled('AI 工具') && $C.under() === 'AI 工具'"
to_row 插画
into=$(ab eval "$C.inside('插画')")
expect "落点是「插画」" "$C.under() === '插画'"
ab mouse up >/dev/null
expect "松手：放进了「插画」" "$C.inside('插画') === $into + 1 && $C.count('插画') === $into + 1"
expect "过一会儿自己展开的一起收回去" "$C.seen() === 'Skill 一人公司 生图提示词 AI 工具 写作方法'"
ab eval "$C.click('生图提示词')" >/dev/null
expect "自己点开「生图提示词」" "$C.settled('生图提示词')"
drag_from=$(ab eval "$C.avatar()"); drag_from=${drag_from//\"/}
mx=${drag_from% *} my=${drag_from#* }
ab mouse move $mx $my >/dev/null; ab mouse down >/dev/null
to_row 生图提示词
to_row 'AI 工具'
expect "拖着经过自己点开的、再停到「AI 工具」上：它照样开着，「AI 工具」也展开（防：自己点开的被收掉）" \
  "$C.settled('生图提示词') && $C.settled('AI 工具') && $C.under() === 'AI 工具'"
ab press Escape >/dev/null; ab mouse up >/dev/null
expect "按 Esc 不放了：自己展开的收回去，自己点开的还开着" "$C.settled('生图提示词') && !$C.seen().includes('›插画')"
ab mouse move 700 880 >/dev/null

# —— 两种删法，都能撤销
before=$(ab eval "$C.saved()"); before=${before//\"/}
ab eval "window.__kept = $C.live().length; $C.more('生图提示词')" >/dev/null
expect "菜单开着" "$C.menus().length === 1"
ab eval "$C.choose('删除分类')" >/dev/null
expect "有子分类的，「删除分类」多一级：仅删除此分类、连同子分类一起删除" "$C.menus()[1]?.join() === '仅删除此分类,连同子分类一起删除'"
ab eval "$C.choose('仅删除此分类')" >/dev/null
expect "仅删除此分类：子分类移到最上层，收藏一条不少" \
  "!$C.cat('生图提示词') && ['人像', '风景', '产品图'].every((n) => $C.cat(n).parent === null) && $C.live().length === window.__kept && $C.tree() === $C.saved()"
ab press Meta+z >/dev/null
expect "⌘Z：分类回来了，子分类也回到它下面、顺序不变" "$C.saved() === '$before' && $C.tree() === $C.saved()"
ab eval "$C.more('生图提示词')" >/dev/null
expect "菜单又开着" "$C.menus().length === 1"
ab eval "$C.choose('删除分类')" >/dev/null
expect "下一级开着" "$C.menus().length === 2"
ab eval "$C.choose('连同子分类一起删除')" >/dev/null
expect "连同子分类一起删除：四个分类都没了，收藏一条不少" "['生图提示词', '人像', '风景', '产品图'].every((n) => !$C.cat(n)) && $C.live().length === window.__kept && $C.tree() === $C.saved()"
ab press Meta+z >/dev/null
expect "⌘Z：四个都回来，里面的收藏也回来了（防：分类回来了是空的）" "$C.saved() === '$before' && $C.tree() === $C.saved() && $C.count('人像') === $C.inside('人像') && $C.inside('人像') > 0"

# —— 不同的上一层下面可以有同名的子分类，同一层里不行（待定第 150 张）；分不清的地方连着上一层写
toasts() { print -r -- "[...document.querySelectorAll('.toast:not([data-leaving])')].some((t) => t.textContent.includes('$1'))"; }
# 叫「人像」的几个各在哪个下面（最上层是空的），照字排
ab eval "window.__sameName = () => { const all = window.__fakeShell.categories, above = (c) => all.find((p) => p.id === c.parent)?.name ?? '';
  return all.filter((c) => c.name === '人像').map(above).sort().join(); }" >/dev/null
same_name() { print -r -- "window.__sameName()"; }
ab eval "$C.more('Skill')" >/dev/null
expect "「Skill」的菜单开着" "$C.menus().length === 1"
ab eval "$C.choose('新建子分类')" >/dev/null
expect "「新建子分类」的输入框出来" "document.activeElement === $C.edit()"
ab keyboard type "人像" >/dev/null; ab press Enter >/dev/null
expect "在「Skill」下面建「人像」：建成了，后台也存在 Skill 下面（防：生图提示词下面已经有「人像」，这里就建不了）" \
  "$(same_name) === 'Skill,生图提示词' && $C.tree() === $C.saved()"
expect "新建的里面还没有东西：写「X 中尚无「Skill › 人像」」（防：只写「人像」，看不出是哪一个）" \
  "$S.title() === '人像' && $S.\$('.list-pane .empty-state')?.textContent.includes('X 中尚无「Skill › 人像」') === true"
ab eval "$C.more('Skill')" >/dev/null; ab eval "$C.choose('新建子分类')" >/dev/null
ab keyboard type "人像" >/dev/null; ab press Enter >/dev/null
expect "同一层里再建一个「人像」：建不了，说清是哪个下面已经有了" "$(toasts '新建失败：「Skill」下已有名为「人像」的分类') && $(same_name) === 'Skill,生图提示词'"
ab press Escape >/dev/null
ab eval "$C.rows().filter((r) => r.querySelector('.nav-row-label')?.textContent === '人像').at(-1).querySelector('.nav-row').click()" >/dev/null
expect "回到生图提示词下面的「人像」" "$S.title() === '人像' && $S.\$('.list-pane .tb-count')?.textContent === '9'"
ab eval "$S.rows()[0].click()" >/dev/null
expect "点开第一条，详情里写「生图提示词 › 人像」" "$C.tag().join() === '生图提示词 › 人像'"
ab eval "document.querySelector('.detail-pane .info-bar [data-act=\"cat\"]').click()" >/dev/null
ab keyboard type "人像" >/dev/null
expect "小面板里打「人像」：两个都在、各写各的上一层；最上层还没有「人像」，所以也给「新建」" \
  "$C.picks().map((p) => p.name).join() === 'Skill › 人像,生图提示词 › 人像,新建分类「人像」'"
ab eval "$S.\$\$('.panel .pick-row')[0].click()" >/dev/null
expect "勾「Skill › 人像」：放进的是 Skill 下面那个（防：放进了生图提示词下面那个）" \
  "$C.picks()[0]?.on === true && window.__fakeShell.categories.filter((c) => c.name === '人像')
    .every((c) => window.__fakeShell.items.some((i) => (i.categories ?? []).includes(c.id)))"
ab eval "$S.\$\$('.panel .pick-row')[2].click()" >/dev/null
expect "点「新建分类「人像」」：建在最上层（防：最上层和子分类同名也被拦下）" "$(same_name) === ',Skill,生图提示词'"
ab press Escape >/dev/null
expect "详情里三个「人像」各写各的" "$C.tag().join() === 'Skill › 人像,生图提示词 › 人像,人像'"
ab eval "$C.more('生图提示词')" >/dev/null
expect "「生图提示词」的菜单开着" "$C.menus().length === 1"
ab eval "$C.choose('删除分类')" >/dev/null
expect "「删除分类」的下一级开着" "$C.menus().length === 2"
ab eval "$C.choose('仅删除此分类')" >/dev/null
expect "删「生图提示词」、留着子分类：「人像」挪到最上层会撞名，不删，说清怎么办" \
  "$(toasts '删除后「人像」会移到最上层，与已有的「人像」重名。请先改名，或选择连同子分类一起删除') && !!$C.cat('生图提示词') && $C.tree() === $C.saved()"
