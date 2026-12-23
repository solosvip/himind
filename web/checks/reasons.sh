# 网页检查：为什么收（browserCheck.sh 拼进来跑，自己开页、用 browserCheck.sh 里的 open_shell 和 $S；快速决策和技能第 14 张）。
# 详情「为什么收」那一行：记着的几个原因、× 去掉、「添加」开小面板勾和新建，都能撤销；
# 设置「AI 功能」里的「收藏原因」：加、重命名、前移后移、删除（写清几条），AI 自动填写打开前先问。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell ""
ab eval "$(cat <<'JS'
window.__why = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$, $$ = S.$$;
  const row = (name) => $(`.info-bar [data-row="${name}"]`);
  const tags = () => [...row('reasons').querySelectorAll('.tag')];
  const names = () => tags().map((one) => one.querySelector('.tag-label')?.textContent ?? one.textContent).join();
  const tag = (name) => tags().find((one) => one.textContent.includes(name));
  const add = () => row('reasons').querySelector('[data-act="why"]');
  const panel = () => $('.panel:not([data-leaving])');
  const pick = (name) => [...(panel()?.querySelectorAll('.pick-row') ?? [])].find((one) => one.querySelector('.pick-name').textContent === name);
  const type = (input, text) => {
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(input, text);
    input.dispatchEvent(new Event('input', { bubbles: true }));
    return true;
  };
  const one = () => F().items.find((item) => item.id === window.__one).reasons ?? [];
  const group = () => $('.settings [data-group="收藏原因"]');
  const pills = () => [...group().querySelectorAll('[data-row="原因"] .tag:not([data-add])')];
  const table = () => pills().map((each) => each.textContent).join();
  const pill = (name) => pills().find((each) => each.textContent === name);
  const menu = (name) => $$('.menu:not([data-leaving]) .menu-item').find((each) => each.querySelector('.menu-name')?.textContent === name);
  const toasts = () => $$('.toast:not([data-leaving])');
  const toast = () => toasts().at(-1)?.textContent ?? '';
  const undo = () => [...(toasts().at(-1)?.querySelectorAll('button') ?? [])].find((each) => each.textContent === '撤销');
  const box = (el) => el.getBoundingClientRect();
  const fill = () => group().querySelector('[role=switch]');
  return { row, names, tag, add, panel, pick, type, one, group, pills, table, pill, menu, toast, undo, box, fill };
})();
(() => {
  const one = window.__fakeShell.items.find((item) => item.source === 'x' && !item.trashed);
  window.__one = one.id;
  window.__fakeShell.mark([one.id], { reasons: [1, 5] });
  window.__shell.rows()[0].click();
  return true;
})()
JS
)" >/dev/null
W="window.__why"

# —— 详情最底下那一条
expect "详情最底下有「为什么收」，写着记上的两个" "$W.row('reasons')?.querySelector('.info-bar-k').textContent === '为什么收' && $W.names() === '写作参考,选题灵感'"
check "紧挨着「分类」，和它一行、一条中线（防：有了胶囊的那一格被撑高，两格一高一低）" "(() => {
  const [kind, why] = ['categories', 'reasons'].map($W.row), mid = (el) => ($W.box(el).top + $W.box(el).bottom) / 2;
  return kind.nextElementSibling === why && $W.box(why).left >= $W.box(kind).right
    && Math.abs(mid(kind.querySelector('.info-bar-k')) - mid(why.querySelector('.info-bar-k'))) <= 0.5; })()"
ab eval "$W.tag('选题灵感').querySelector('.tag-x').click()" >/dev/null
expect "点 ×：这颗没了，后台也去掉了" "$W.names() === '写作参考' && $W.one().join() === '1'"
ab press Meta+z >/dev/null
expect "⌘Z：又回来" "$W.names() === '写作参考,选题灵感' && $W.one().join() === '1,5'"

ab eval "$W.add().click()" >/dev/null
expect "点「添加」：小面板列出七个，记着的两个打了勾" "$W.panel()?.querySelectorAll('.pick-row').length === 7 && $W.panel().querySelectorAll('.pick-row[data-state=on]').length === 2"
ab eval "$W.pick('好工具').click()" >/dev/null
expect "勾一个：马上出现，照原因表的顺序排在中间（防：照勾的先后乱跳）" "$W.names() === '写作参考,好工具,选题灵感' && $W.one().join() === '1,3,5'"
ab eval "$W.type($W.panel().querySelector('input'), '送人用')" >/dev/null
expect "打一个没有的名字：最后一行「新建原因」" "$W.pick('新建原因「送人用」') !== undefined"
ab press Enter >/dev/null
expect "↩：加进原因表，也记在这一条上" "$W.names() === '写作参考,好工具,选题灵感,送人用' && window.__fakeShell.filing.reasons.table.length === 8"
ab press Escape >/dev/null
expect "小面板关掉" "!$W.panel()"
ab press Meta+z >/dev/null
expect "⌘Z：这一条上没了，原因表里也没了（防：撤销只撤一半，表里留着一个没人用的）" "$W.names() === '写作参考,好工具,选题灵感' && window.__fakeShell.filing.reasons.table.length === 7"
ab eval "window.__fakeShell.setOnline(false); $W.tag('好工具').querySelector('.tag-x').click()" >/dev/null
expect "后台没开时点 ×：说没做成，这颗还在（防：看着没了，重开又冒出来）" "$W.toast().includes('操作失败') && $W.names().includes('好工具')"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null

# —— 设置里管原因表
ab eval "document.querySelector('[data-foot=settings]').click(); true" >/dev/null
expect "打开设置" "!!document.querySelector('.sb [data-tab=\"AI 功能\"]')"
ab eval "document.querySelector('.sb [data-tab=\"AI 功能\"]').click(); true" >/dev/null
expect "「AI 功能」里有「收藏原因」，七个照顺序排着，AI 自动填写开着" "$W.table() === '写作参考,照着做,好工具,长知识,选题灵感,好看,有共鸣' && $W.fill().getAttribute('aria-checked') === 'true'"
ab eval "$W.group().scrollIntoView({ block: 'center' }); $W.group().querySelector('.tag[data-add]').click()" >/dev/null
expect "点「添加」：弹出写名字的小框" "!!$W.panel()?.querySelector('.reason-name input')"
ab eval "$W.type($W.panel().querySelector('input'), '好看')" >/dev/null
ab press Enter >/dev/null
expect "重名：写着为什么，框和字都还在（防：关掉了，以为加上了）" \
  "$W.panel()?.querySelector('[role=alert]')?.textContent === '已有原因「好看」' && $W.panel().querySelector('input').value === '好看'"
ab eval "$W.type($W.panel().querySelector('input'), '送礼')" >/dev/null
ab press Enter >/dev/null
expect "换个名字：加在最后，小框关掉" "$W.table().endsWith('有共鸣,送礼') && !$W.panel()"
ab eval "$W.pill('送礼').click()" >/dev/null
expect "点一颗：菜单里能重命名、前移、后移、删除；在最后一个，后移点不了" "['重命名', '前移', '后移', '删除'].every((name) => $W.menu(name)) && $W.menu('后移').disabled"
ab eval "$W.menu('前移').click()" >/dev/null
expect "前移：挪到「有共鸣」前面，后台也记下" "$W.table().endsWith('送礼,有共鸣') && window.__fakeShell.filing.reasons.table.at(-2).name === '送礼'"
ab eval "$W.pill('送礼').click()" >/dev/null
expect "再开菜单" "!!$W.menu('重命名')"
ab eval "$W.menu('重命名').click()" >/dev/null
expect "重命名：框里是原来的名字" "$W.panel()?.querySelector('input')?.value === '送礼'"
ab eval "$W.type($W.panel().querySelector('input'), '送人用')" >/dev/null
ab press Enter >/dev/null
expect "改好了，位置没动" "$W.table().endsWith('送人用,有共鸣')"

ab eval "$W.pill('写作参考').click()" >/dev/null
expect "开「写作参考」的菜单" "!!$W.menu('删除')"
ab eval "$W.menu('删除').click()" >/dev/null
expect "删有人用着的：先说几条收藏记着它（防：一点就没了，不知道动了多少条）" "/1 条收藏/.test(document.querySelector('.confirm')?.textContent ?? '')"
ab eval "[...document.querySelectorAll('.confirm button')].find((one) => one.textContent === '删除').click()" >/dev/null
expect "删掉：表里没了，提示条能撤销" "!$W.pill('写作参考') && $W.toast().includes('已删除原因「写作参考」') && !!$W.undo()"
ab eval "$W.undo().click()" >/dev/null
expect "撤销：回到第一个，记着它的那条也回来了" "$W.table().startsWith('写作参考,') && $W.one().includes(1)"

# —— AI 自动填写：要多发原因的名称，没同意过的先问
ab eval "$W.fill().click()" >/dev/null
expect "关掉：说明跟着变" "$W.fill().getAttribute('aria-checked') === 'false' && /手动添加/.test($W.group().textContent)"
ab eval "window.__fakeShell.filing.reasons.toAgree = 'chatgpt'; window.__fakeShell.setOnline(false); window.__fakeShell.setOnline(true)" >/dev/null
expect "还没同意过的：说明写着开启前要同意" "/需要你同意/.test($W.group().textContent)"
ab eval "$W.fill().click()" >/dev/null
expect "打开前先问：写清发给谁、多发什么（防：没问就把原因发出去）" \
  "/允许将收藏原因发送给「ChatGPT」？/.test(document.querySelector('.confirm')?.textContent ?? '') && !window.__fakeShell.filing.reasons.filling"
ab eval "[...document.querySelectorAll('.confirm button')].find((one) => one.textContent === '取消').click()" >/dev/null
expect "取消：还是关着" "!document.querySelector('.confirm:not([data-leaving])') && $W.fill().getAttribute('aria-checked') === 'false'"
ab eval "$W.fill().click()" >/dev/null
expect "再问一回" "!!document.querySelector('.confirm:not([data-leaving])')"
ab eval "[...document.querySelectorAll('.confirm:not([data-leaving]) button')].find((one) => one.textContent === '允许并开启').click()" >/dev/null
expect "允许：开了，后台记着同意过" "$W.fill().getAttribute('aria-checked') === 'true' && window.__fakeShell.filing.reasons.toAgree === null"
