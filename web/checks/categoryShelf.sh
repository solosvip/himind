# 网页检查：停用分类、GitHub 星标的同步记录（GitHub这条线第 17 张；browserCheck.sh 拼进来跑，用 browserCheck.sh 里的 open_shell、$S 和 lib/settingsPage.zsh）。
# 1 停用：侧栏菜单里选里面的移到哪、撤销、连子分类一起停、在设置「GitHub」里启用回原来的位置；2 同步记录：没保存成的在最上面能重试，其余一天一行。
# 每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
shelf_tools=$(cat <<'JS'
window.__cs = (() => {
  const S = window.__shell, F = window.__fakeShell;
  const live = ':not([data-leaving])';
  const text = (el) => el?.textContent.trim() ?? null;
  const rows = () => S.$$('.sb-cat[data-drop^="cat:"]');
  const label = (row) => text(row.querySelector('.nav-row-label'));
  const row = (name) => rows().find((one) => label(one) === name);
  const side = () => rows().map(label).join();
  const cat = (name) => F.categories.find((one) => one.name === name);
  const inside = (name) => F.items.filter((one) => one.source === 'github' && !one.trashed && one.categories.includes(cat(name)?.id)).length;
  const more = (name) => row(name).querySelector('.sb-more').click();
  const names = () => [...(S.$$(`.menu${live}`).at(-1)?.querySelectorAll('.menu-item .menu-name') ?? [])].map(text);
  const heading = () => text(S.$$(`.menu${live}`).at(-1)?.querySelector('.menu-head'));
  const choose = (name) => S.$$(`.menu${live} .menu-item`).findLast((one) => text(one.querySelector('.menu-name')) === name).click();
  const toast = () => text(S.$$(`.toast${live} .toast-message`).at(-1));
  const undo = () => S.$$(`.toast${live} .toast-action`).at(-1).click();
  const sent = (path) => F.sent.filter((one) => one.method === 'POST' && one.path === path).map((one) => JSON.parse(one.body));
  const group = (name) => S.$(`.set-group[data-group=${name}]`);
  const line = (one) => `${text(one.querySelector('.set-label'))}｜${text(one.querySelector('.set-desc'))}`;
  const lines = (name) => [...(group(name)?.querySelectorAll('[data-row]') ?? [])].map(line);
  const press = (name, at) => group(name).querySelector(`[data-row="${at}"] button`).click();
  const tab = (name) => { S.$('[data-foot=settings]').click(); requestAnimationFrame(() => S.$(`.set-nav [data-tab="${name}"]`).click()); };
  const back = () => S.$$('.sb button').find((one) => text(one) === '返回').click();
  return { S, F, row, side, cat, inside, more, names, heading, choose, toast, undo, sent, group, lines, press, tab, back };
})(); true
JS
)
C=window.__cs

if section 1 停用; then
open_shell "?sources=all&projects=60"
ab eval "$shelf_tools" >/dev/null
ab eval "$C.S.\$('.sb-nav [data-source=github]').click()" >/dev/null
expect "到 GitHub（检查自己的准备）" "$C.side().startsWith('AI 与智能工具,开发与编程,设计与创作') && $C.inside('AI 与智能工具') === 6"
ab eval "window.__was = $C.side(); $C.more('AI 与智能工具')" >/dev/null
expect "菜单里有「停用分类」，挨着「删除分类」" "$C.names().slice(-2).join() === '停用分类,删除分类' || $C.names()"
ab eval "$C.choose('停用分类')" >/dev/null
expect "里面有项目：先选移到哪，写明几个，没有它自己，最后是「尚未归类」（防：一停项目全散了）" \
  "$C.heading() === '将 6 个项目移到' && !$C.names().includes('AI 与智能工具') && $C.names()[0] === '开发与编程' && $C.names().at(-1) === '尚未归类' || $C.names()"
ab eval "$C.choose('开发与编程')" >/dev/null
expect "停用了：侧栏没有它，6 个移过去了，提示条说清移到哪" \
  "!$C.row('AI 与智能工具') && $C.inside('开发与编程') === 13 && $C.toast() === '已停用「AI 与智能工具」，6 个项目移到「开发与编程」' || $C.toast()"
ab eval "$C.undo()" >/dev/null
expect "撤销：回到原来的位置，项目也回去（防：点错了要一个个挪回来）" \
  "$C.side() === window.__was && $C.inside('AI 与智能工具') === 6 && $C.inside('开发与编程') === 7 || $C.side()"
ab eval "$C.F.categoriesOutside((was) => was.flatMap((one) => (one.name === '设计与创作' \
  ? [one, { ...one, id: 9001, name: '配色', initials: 'ps', icon: null, parent: one.id }] : [one])))" >/dev/null
ab eval "$C.S.\$('.sb-nav [data-source=x]').click()" >/dev/null
expect "到 X（检查自己的准备）" "$C.side() && !$C.row('设计与创作')"
ab eval "$C.more($C.S.\$('.sb-cat[data-drop^=\"cat:\"] .nav-row-label').textContent.trim())" >/dev/null
expect "别的来源的分类没有这一项（防：在 X 里停用了，不知道去哪再启用）" "$C.names().includes('删除分类') && !$C.names().includes('停用分类')"
ab press Escape >/dev/null
ab eval "$C.S.\$('.sb-nav [data-source=github]').click()" >/dev/null
expect "回到 GitHub（检查自己的准备）" "!!$C.row('设计与创作')"
ab eval "$C.row('设计与创作').querySelector('.nav-row').click()" >/dev/null
expect "正看着这个分类（检查自己的准备）" "!!$C.row('设计与创作').querySelector('[data-selected]')"
ab eval "$C.more('设计与创作')" >/dev/null
expect "菜单开了（检查自己的准备）" "$C.names().includes('停用分类')"
ab eval "$C.choose('停用分类')" >/dev/null
expect "移到哪的名单里没有它的子分类（防：移进去又跟着一起停了）" "$C.heading() && !$C.names().some((one) => one.includes('配色')) || $C.names()"
ab eval "$C.choose('尚未归类')" >/dev/null
expect "连子分类一起停，正看着它的换到「全部项目」（防：停在一个没有了的分类上，一片空）" \
  "!$C.row('设计与创作') && !$C.cat('配色') && !!$C.S.\$('.sb-scope [data-scope=\"\"][data-selected]') || $C.S.\$('.sb-scope [data-selected]')?.dataset.scope"
ab eval "$C.tab('GitHub')" >/dev/null
expect "设置「GitHub」里列着停用的，写哪天停的、带着哪个子分类；撤销过的不在（防：找不到地方再启用）" \
  "$C.lines('已停用的分类').join() === '设计与创作｜今天停用 · 含子分类 配色' || $C.lines('已停用的分类')"
ab eval "$C.press('已停用的分类', '设计与创作')" >/dev/null
expect "启用：名单空了整组收起来，提示条说启用了" "!$C.group('已停用的分类') && $C.toast() === '已启用分类「设计与创作」' || $C.toast()"
ab eval "$C.back()" >/dev/null
expect "侧栏里回到原来的位置，里面是空的（防：排到最后去了；移走的又自己跑回来）" \
  "$C.side().replace(',配色', '') === window.__was && $C.inside('设计与创作') === 0 || $C.side()"
fi

if section 2 同步记录; then
open_shell "?sources=all&projects=60"
ab eval "$shelf_tools" >/dev/null
ab eval "(() => { const F = $C.F, day = new Date(); day.setHours(0, 0, 1, 0);
  const at = (back) => new Date(day.getTime() - back * 864e5).toISOString();
  const all = (kind, back, names, problem) => names.map((name) => ({ kind, name: 'made-up/' + name, at: at(back), ...(problem ? { problem } : {}) }));
  Object.assign(F.stars, { stage: 'following', on: true, user: 'made-up-reader', lookedAt: at(0) });
  F.stars.log = [...all('saved', 0, ['lamp', 'stove']), ...all('archived', 0, ['kettle']), ...all('failed', 1, ['broken-lamp'], '项目已删除或转为私有'),
    ...all('saved', 1, Array.from({ length: 14 }, (_, n) => 'chair-' + n)), ...all('saved', 5, ['a']), ...all('saved', 6, ['b']), ...all('saved', 7, ['c'])];
  window.__lamp = 'https://github.com/made-up/broken-lamp';
  F.phone.waiting = [{ source: 'github', url: window.__lamp, received_at: at(1), via: 'stars', fetch: { state: 'failed', can_retry: true } }];
  $C.tab('收集'); })()" >/dev/null
expect "到设置「收集」（检查自己的准备）" "!!$C.S.\$('[data-row=\"GitHub 星标\"] button')"
ab eval "$C.S.\$('[data-row=\"GitHub 星标\"] button').click()" >/dev/null
expect "没保存成的排最上面、写为什么；其余一天一行，写了哪几个，归档的说明为什么" \
  "$C.lines('同步记录').slice(0, 4).join() === ['broken-lamp 未能保存｜昨天 · 项目已删除或转为私有', '今天保存了 2 个｜lamp、stove', '今天归档了 1 个｜kettle，已在 GitHub 上取消星标', \
  '昨天保存了 14 个｜' + Array.from({ length: 12 }, (_, n) => 'chair-' + n).join('、') + ' 等'].join() || $C.lines('同步记录')"
check "先只列五天，其余的收着（防：收了一个月的，页面拉得很长）" \
  "$C.lines('同步记录').length === 6 && $C.S.\$\$('.set-group[data-group=同步记录] button').at(-1).textContent === '显示其余 1 条'"
ab eval "$C.S.\$\$('.set-group[data-group=同步记录] button').at(-1).click()" >/dev/null
expect "点开：全列出来，这颗按钮收走" "$C.lines('同步记录').length === 7 && !$C.S.\$\$('.set-group[data-group=同步记录] button').some((one) => one.textContent.startsWith('显示'))"
ab eval "$C.press('同步记录', '未能保存-broken-lamp')" >/dev/null
expect "重试：发给收件箱里的那一条（防：点了没反应）" \
  "$C.F.sent.some((one) => one.method === 'POST' && one.path.endsWith('/retry') && one.body === JSON.stringify({ url: window.__lamp })) \
  || $C.F.sent.filter((one) => one.method === 'POST').at(-1)"
ab eval "$C.F.stars.log = []" >/dev/null
expect "一条都没有：整组不出现" "!$C.group('同步记录')"
fi
