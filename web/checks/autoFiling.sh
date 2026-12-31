# 网页检查：AI 自动放进分类的（browserCheck.sh 拼进来跑，自己开页、用 browserCheck.sh 里的 open_shell 和 $S；快速决策和技能第 12 张）。
# 详情「分类」那一行：AI 放的胶囊名字后面有一颗小标记，自己放的没有；点标记确认，标记没了、分类还在；× 移出去照旧。
# 拿不准的写虚线胶囊「可能是 …」（第 13 张）：点名字放进去，× 是「不是」，都能撤销。
# 侧栏底部「N 条自动分类失败」：点开写为什么、是哪几条，能重试、去设置里换模型。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell ""
ab eval "$(cat <<'JS'
window.__af = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$, $$ = S.$$;
  const tags = () => $$('.info-bar [data-row="categories"] .tag');
  const tag = (name) => tags().find((one) => one.querySelector('.tag-label')?.textContent === name);
  const maybe = (name) => tags().find((one) => one.hasAttribute('data-unsure') && one.querySelector('.tag-label')?.textContent === `可能是 ${name}`);
  const maybes = () => tags().filter((one) => one.hasAttribute('data-unsure')).map((one) => one.querySelector('.tag-label').textContent);
  const mark = (name) => tag(name)?.querySelector('[data-mark]');
  const cat = (name) => F().categories.find((one) => one.name === name).id;
  const box = (el) => el.getBoundingClientRect();
  const mid = (el) => box(el).top + box(el).height / 2;
  const foot = () => $('.sb-tasks[data-filing] .sb-task');
  const menu = () => $$('.menu:not([data-leaving]) .menu-name').map((one) => one.textContent);
  const choose = (name) => $$('.menu:not([data-leaving]) .menu-item').find((one) => one.querySelector('.menu-name')?.textContent === name).click();
  const toasts = () => $$('.toast:not([data-leaving])');
  const toast = () => toasts().at(-1)?.textContent ?? '';
  const undo = () => [...(toasts().at(-1)?.querySelectorAll('button') ?? [])].find((one) => one.textContent === '撤销');
  return { toast, undo, tags, tag, maybe, maybes, mark, cat, box, mid, foot, menu, choose };
})(); true
JS
)" >/dev/null
A=window.__af
ab eval "(() => {
  const F = window.__fakeShell, one = F.items.find((item) => item.source === 'x' && !item.trashed);
  window.__one = one.id;
  F.mark([one.id], { categories: [$A.cat('AI 工具'), $A.cat('写作方法')], ai_categories: [$A.cat('写作方法')] });
  document.querySelector('.item-row[data-item-id=\"' + one.id + '\"]').click(); })()" >/dev/null

expect "详情里 AI 放的那个分类带小标记，自己放的没有" "!!$A.mark('写作方法') && !!$A.tag('AI 工具') && !$A.mark('AI 工具')"
check "读屏软件、悬停都说得出它是什么" "$A.mark('写作方法').getAttribute('aria-label') === 'AI 放的，点一下确认'"
check "小标记、× 和名字在一条中线上，两颗一样大；× 在标记左边，不压着它（防：指上去「×」盖住标记，点哪颗都说不准）" "(() => {
  const tag = $A.tag('写作方法'), mark = $A.mark('写作方法'), x = tag.querySelector('.tag-x:not([data-mark])'), name = tag.querySelector('.tag-label');
  return [mark, x, name].every((one) => Math.abs($A.mid(one) - $A.mid(tag)) <= 0.5) && $A.box(mark).width === $A.box(x).width
    && $A.box(mark).left >= $A.box(name).right && $A.box(x).right <= $A.box(mark).left + 0.5 && $A.box(mark).right <= $A.box(tag).right; })()"
check "两颗胶囊一样高（防：带标记的把这一行撑高）" "$A.box($A.tag('写作方法')).height === $A.box($A.tag('AI 工具')).height"

ab eval "$A.mark('写作方法').click()" >/dev/null
expect "点小标记：标记没了，分类还在（防：点了变成移出去）" "!$A.mark('写作方法') && !!$A.tag('写作方法')"
expect "后台也记成自己放的（防：只改了画面，刷新又冒出来）" "(() => {
  const item = window.__fakeShell.items.find((one) => one.id === window.__one);
  return !item.ai_categories?.length && item.categories.length === 2; })()"
ab eval "$A.tag('写作方法').querySelector('.tag-x:not([data-mark])').click()" >/dev/null
expect "× 照旧移出去" "!$A.tag('写作方法') && !!$A.tag('AI 工具')"

# —— 拿不准的：「可能是 …」
ab eval "$A.tag('AI 工具').querySelector('.tag-x:not([data-mark])').click()" >/dev/null
expect "都移出去了：一颗都没有，只剩「放进分类」" "$A.tags().length === 0"
ab eval "window.__fakeShell.mark([window.__one], { maybe_categories: [$A.cat('写作方法'), $A.cat('AI 工具')] }); true" >/dev/null
expect "拿不准的写「可能是」，把握大的在前（防：照侧栏的顺序排，把握小的跑到前面）" "$A.maybes().join() === '可能是 写作方法,可能是 AI 工具'"
check "虚线、不垫底（防：看着和已经放进去的一样）" "(() => {
  const look = getComputedStyle($A.maybe('AI 工具'));
  return look.outlineStyle === 'dashed' && look.backgroundColor === 'rgba(0, 0, 0, 0)'; })()"
check "读屏、悬停说得出两处点了各做什么（防：以为点名字是去看那个分类）" "(() => {
  const [name, x] = ['.tag-name', '.tag-x'].map((one) => $A.maybe('AI 工具').querySelector(one));
  return name.dataset.tip === '放进「AI 工具」' && x.getAttribute('aria-label') === '不是「AI 工具」'; })()"
check "和后面的「＋」一样高、一条中线（防：虚线把它撑高了）" "(() => {
  const add = document.querySelector('.info-bar [data-act=\"cat\"]'), one = $A.maybe('AI 工具');
  return $A.box(add).height === $A.box(one).height && Math.abs($A.mid(add) - $A.mid(one)) <= 0.5; })()"

ab eval "$A.maybe('写作方法').querySelector('.tag-x').click()" >/dev/null
expect "点 ×：这颗没了，另一颗还在，提示条说以后不再建议" \
  "$A.maybes().join() === '可能是 AI 工具' && $A.toast().includes('不再建议归入「写作方法」')"
expect "后台也记下了" "window.__fakeShell.items.find((one) => one.id === window.__one).maybe_categories.length === 1"
ab eval "$A.undo().click()" >/dev/null
expect "点「撤销」：又回来，还在前面（防：点错了就再也不提了）" "$A.maybes().join() === '可能是 写作方法,可能是 AI 工具'"

ab eval "$A.maybe('AI 工具').querySelector('.tag-name').click()" >/dev/null
expect "点名字：真的放进去了，是自己放的、没有 AI 标记，「可能是」都收起来" "!!$A.tag('AI 工具') && !$A.mark('AI 工具') && $A.maybes().length === 0"
check "还在看这一条（防：点了名字跳去看那个分类）" "window.__shell.detail() !== 'none'"
ab press Meta+z >/dev/null
expect "⌘Z：拿出来，「可能是」又回来" "!$A.tag('AI 工具') && $A.maybes().length === 2"

ab eval "window.__fakeShell.setOnline(false); $A.maybe('写作方法').querySelector('.tag-x').click()" >/dev/null
expect "后台没开时点 ×：说没做成，这颗还在（防：看着没了，重开又冒出来）" "$A.toast().includes('操作失败') && $A.maybes().length === 2"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null

# —— 一直没问通的
check "没有失败的：侧栏底部没有那一行" "!$A.foot()"
ab eval "(() => {
  const F = window.__fakeShell;
  F.filing.stuck = F.items.filter((item) => item.source === 'x' && !item.trashed).slice(1, 3).map((item) => item.id);
  F.mark(F.filing.stuck, {}); })()" >/dev/null
expect "有失败的：侧栏底部写几条" "$A.foot()?.textContent === '2 条自动分类失败'"
ab eval "$A.foot().click()" >/dev/null
expect "点开：写为什么，列出是哪几条，能重试、去设置" "(() => {
  const menu = document.querySelector('.menu:not([data-leaving])'), names = $A.menu();
  return menu?.textContent.includes('密钥无效或已过期') && names.length === 4 && names[2] === '全部重试（2 条）' && names[3] === 'AI 功能设置'; })()"
ab eval "$A.choose('全部重试（2 条）')" >/dev/null
expect "点重试：后台收到一回，那一行没了" "window.__fakeShell.filing.retried === 1 && !$A.foot()"
# —— 整队停着的（待定第 300 张）
ab eval "(() => {
  const F = window.__fakeShell;
  F.filing.stopped = { stopped: '所选模型的账户余额不足', until: new Date(Date.now() + 3600000).toISOString(), waiting: 12 };
  F.mark([F.items[0].id], {}); })()" >/dev/null
expect "整队停着：写还剩几条（防：停了几个钟头，他一点不知道）" "$A.foot()?.textContent === '自动分类已停止，还剩 12 条'"
ab eval "$A.foot().click()" >/dev/null
expect "点开：写为什么、几点自己再试，能重试、去设置" "(() => {
  const menu = document.querySelector('.menu:not([data-leaving])'), names = $A.menu();
  return /所选模型的账户余额不足（.*\\d+:\\d+ 自动重试）/.test(menu?.textContent ?? '') && names.join() === '重试,AI 功能设置'; })()"
ab eval "$A.choose('重试')" >/dev/null
expect "点重试：那一行没了" "window.__fakeShell.filing.retried === 2 && !$A.foot()"
