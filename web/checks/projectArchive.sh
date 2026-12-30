# 网页检查：归档 GitHub 项目（GitHub这条线第 14 张；browserCheck.sh 拼进来跑，用 browserCheck.sh 里的 open_shell 和 $S）。
# 1 从菜单归档、撤销、去归档那一页、恢复；2 归档那一页：取消星标的写着、搜不到、清空废纸篓不动、几个一起、彻底删除、空着。
# 假后台照后台的样子收放（fakeTrash.ts）。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
archive_tools=$(cat <<'JS'
window.__pa = (() => {
  const S = window.__shell, F = window.__fakeShell;
  const name = (el) => el.querySelector('.project-name')?.textContent;
  const tile = (text) => S.$$('.home-tile:not([data-leaving])').find((one) => name(one) === text);
  const card = (text) => S.$$('.item-list .note-card').find((one) => name(one) === text);
  const row = (scope) => S.$(`[data-scope="${scope}"]`);
  const count = (scope) => Number(row(scope).querySelector('.nav-row-count')?.textContent ?? 0);
  const all = () => F.items.filter((one) => one.source === 'github' && !one.trashed).length;
  const kept = () => F.items.filter((one) => one.archived).map((one) => one.lead).sort().join();
  const menu = (el) => el.dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: 700, clientY: 400 }));
  const entries = () => S.$$('.menu:not([data-leaving]) .menu-item').map((one) => one.querySelector('.menu-name').textContent);
  const choose = (text) => S.$$('.menu:not([data-leaving]) .menu-item').find((one) => one.querySelector('.menu-name').textContent === text).click();
  const toast = () => S.$$('.toast:not([data-leaving]) .toast-message').at(-1)?.textContent ?? null;
  const act = (text) => [...S.$$('.toast:not([data-leaving]) button')].find((one) => one.textContent === text);
  const id = (text) => F.items.find((one) => one.source === 'github' && one.lead === text).id;
  /** 后台那边归档了几个（取消了星标的） */
  const unstar = (...names) => {
    F.items = F.items.map((one) => (names.includes(one.lead) ? { ...one, trashed: true, archived: 'unstarred' } : one));
    F.setOnline(false);
    F.setOnline(true);
  };
  return { F, tile, card, row, count, all, kept, menu, entries, choose, toast, act, id, unstar };
})(); true
JS
)
K=window.__pa
open_archive() {
  open_shell "?sources=all&projects=60"
  ab eval "$archive_tools" >/dev/null
  ab eval "$S.\$('.sb-nav [data-source=github]').click()" >/dev/null
  expect "首页在，侧栏「归档」是空的（检查自己的准备）" "!!$K.tile('tidepool') && !!$K.row('归档') && $K.kept() === ''"
}

if section 1 归档和恢复; then
open_archive
ab eval "$K.menu($K.tile('tidepool'))" >/dev/null
expect "右键菜单里有「归档」，在「移到废纸篓」上面" "$K.entries().indexOf('归档') >= 0 && $K.entries().indexOf('归档') < $K.entries().indexOf('移到废纸篓')"
ab eval "$K.choose('归档')" >/dev/null
expect "归档：从首页收走，说清楚归档了哪个，能撤销" "!$K.tile('tidepool') && $K.toast()?.startsWith('已归档') && !!$K.act('撤销') && $K.kept() === 'tidepool' && $K.all() === 59"
expect "侧栏「归档」旁边是 1，废纸篓还是空的（防：归档的混进废纸篓，清空时一起删了）" "$K.count('归档') === 1 && $K.count('废纸篓') === 0"
ab eval "$K.act('撤销').click()" >/dev/null
expect "撤销：回到首页" "!!$K.tile('tidepool') && $K.kept() === ''"
ab eval "$K.menu($K.tile('nightshift'))" >/dev/null
expect "再开一个菜单（检查自己的准备）" "$K.entries().includes('归档')"
ab eval "$K.choose('归档')" >/dev/null
expect "归档第二个（检查自己的准备）" "$K.kept() === 'nightshift' && !$K.tile('nightshift')"
ab eval "$K.row('归档').click()" >/dev/null
expect "归档那一页：标题、一句说明、那一个项目（防：归档以后找不到了）" \
  "!!$K.card('nightshift') && $S.\$\$('.item-list .note-card').length === 1 \
    && $S.\$('.trash-note').textContent.includes('不在首页显示') && !$S.\$('[data-act=empty-trash]')"
ab eval "$K.card('nightshift').click()" >/dev/null
expect "点开：工具栏是「恢复」「彻底删除」" \
  "$S.\$('.detail-pane .tb [data-act=restore]')?.getAttribute('aria-label') === '恢复' \
    && !!$S.\$('.detail-pane .tb [data-act=purge]') && !$S.animating()"
ab eval "$S.\$('.detail-pane .tb [data-act=restore]').click()" >/dev/null
expect "恢复：这一页空了，写着尚无归档的项目" \
  "$K.toast()?.startsWith('已恢复') && $K.kept() === '' && $S.\$('.list-pane .empty-state')?.textContent.includes('尚无归档的项目')"
ab eval "$S.\$('.sb-nav [data-source=github]').click()" >/dev/null
expect "首页又有它了" "!!$K.tile('nightshift') && $K.all() === 60"
no_page_errors "归档：归档和恢复"
fi

if section 2 归档那一页; then
open_archive
ab eval "$K.unstar('tidepool', 'nightshift', 'sitebloom')" >/dev/null
expect "在 GitHub 上取消了星标的：自己从首页收走" "!$K.tile('tidepool') && !$K.tile('sitebloom') && $K.count('归档') === 3"
ab eval "$K.row('归档').click()" >/dev/null
expect "归档那一页写着「已取消星标」（防：不知道它为什么在这里）" \
  "$S.\$\$('.item-list .note-card').length === 3 && $S.\$\$('.item-list .note-card .card-time').every((one) => one.textContent === '已取消星标')"
ab eval "$K.menu($K.card('sitebloom'))" >/dev/null
expect "右键：是「恢复」「彻底删除」，没有「归档」「移到废纸篓」" "$K.entries().includes('恢复') && $K.entries().includes('彻底删除') && !$K.entries().includes('归档')"
ab eval "$K.choose('彻底删除')" >/dev/null
expect "彻底删除先问一声" "!!$S.\$('.confirm .confirm-actions')"
ab eval "$S.\$\$('.confirm .confirm-actions button').find((one) => one.textContent.includes('彻底删除')).click()" >/dev/null
expect "确认了才删：只少这一个" "!$K.card('sitebloom') && $K.kept() === 'nightshift,tidepool' && !$K.F.items.some((one) => one.lead === 'sitebloom')"
ab eval "$S.\$('.sb-nav [data-source=x]').click()" >/dev/null
expect "别的来源的侧栏没有「归档」这一行" "!!$K.row('废纸篓') && !$K.row('归档')"
no_page_errors "归档：归档那一页"
fi
