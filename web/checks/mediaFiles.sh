# 网页检查：整条、几条的单独下载和删除（下载与导出第 03 张；browserCheck.sh 拼进来跑，自己开页，用 browserCheck.sh 里的 open_shell 和 $S）。
# 右键、行上和详情工具栏的「更多」、多选的「更多」照这几条现在的样子写：没下的「下载全部图片」，下好的「删除全部已下载的图片」，排着的「正在下载」点不了；
# 一条的点了马上下，先说「正在下载」，下完说「已下载到资料库」，有没下成的说几张带「重试」；几条的说排上了几张、在后台慢慢下；
# 删除不弹确认，提示条说删了几个文件多大、改为从原网站查看，带「撤销」，撤了菜单又写回删除。假外框照后台的样子回（fakeMediaFiles.ts）。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell ""
ab eval "$(cat <<'JS'
window.__mf = (() => {
  const S = window.__shell, F = () => window.__fakeShell, M = () => F().mediaFiles;
  const ids = () => S.rows().map((row) => Number(row.dataset.itemId));
  /** 列表里只带图片的几条（菜单的字好预料） */
  const pictured = () => ids().filter((id) => {
    const media = F().items.find((one) => one.id === id)?.media ?? [];
    return media.length > 0 && media.every((one) => one.kind === 'image');
  });
  const rowOf = (id) => S.$('.item-row[data-item-id="' + id + '"]');
  const menus = () => S.$$('.menu:not([data-leaving])');
  const items = (level = 0) => [...(menus()[level]?.querySelectorAll('.menu-item') ?? [])];
  const top = () => items().map((one) => one.querySelector('.menu-name')?.textContent);
  const entry = (label) => items().find((one) => one.querySelector('.menu-name')?.textContent === label);
  const pick = (label) => entry(label)?.click();
  const rightClick = (id) => {
    const r = rowOf(id).getBoundingClientRect();
    rowOf(id).dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: r.left + 40, clientY: r.top + 20 }));
  };
  const click = (id, mods = {}) => rowOf(id).dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, ...mods }));
  const more = (where) => S.$$(where + ' .tb-right .cap-button').find((one) => one.getAttribute('aria-label') === '更多')?.click();
  const toasts = () => S.$$('.toast:not([data-leaving]) .toast-message').map((one) => one.textContent);
  const last = () => toasts().at(-1) ?? '';
  const act = (label) => S.$$('.toast:not([data-leaving]) .toast-action').filter((one) => one.textContent === label).at(-1);
  const asked = (path) => M().asked.filter((one) => one.path === path);
  const esc = () =>
    (document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', bubbles: true, cancelable: true }));
  const dialogs = () => S.$$('.confirm').length;
  return { M, pictured, top, entry, pick, rightClick, click, more, toasts, last, act, asked, esc, dialogs, menus };
})();
JS
)" >/dev/null
D=window.__mf
expect "外壳画出来了，列表里有几条带图的（检查自己的准备）" "$D.pictured().length >= 2"
ab eval "window.__m0 = $D.pictured()[0]; window.__m1 = $D.pictured()[1]; $D.M().step = 400; true" >/dev/null
img_count=$(ab eval "window.__fakeShell.items.find((one) => one.id === window.__m0).media.length")

# —— 一条都没下：「下载全部图片」，跟在「复制路径给 AI」后面、「导出」前面
ab eval "$D.rightClick(window.__m0); true" >/dev/null
expect "右键没下的一条：「复制路径给 AI」下面是「下载全部图片」，再是「导出」，没有「删除…」（防：菜单写的和这条的样子对不上）" \
  "(() => { const n = $D.top(), at = n.indexOf('下载全部图片');
    return at > 0 && n[at - 1] === '复制路径给 AI' && n[at + 1] === '导出' && !n.some((x) => x?.startsWith('删除')); })()"
check "打开菜单前问过后台这一条现在怎样（防：照列表那几张猜，和资料库里的对不上）" "$D.asked('/v1/media/state').some((one) => one.ids.length === 1 && one.ids[0] === window.__m0)"

# —— 点了：马上下，先说「正在下载」，下完说「已下载到资料库」
# 「正在下载」那一下：假外框先停住（held）、看到了再放开，不靠赶上那一下（CI 挤时检查看晚了，待定第 116、127 张那一类）
ab eval "$D.M().held = true; $D.pick('下载全部图片'); true" >/dev/null
expect "点「下载全部图片」：叫后台下这一条，右下角「正在下载」（防：点了没动静，不知道下没下）" \
  "$D.asked('/v1/media/download').at(-1)?.ids[0] === window.__m0 && $D.toasts().includes('正在下载')"
ab eval "$D.M().held = false; true" >/dev/null
expect "下完：「正在下载」换成「已下载到资料库」（防：一直挂着「正在下载」，不知道下好没有）" "$D.last() === '已下载到资料库' && !$D.toasts().includes('正在下载')"
ab eval "$D.rightClick(window.__m0); true" >/dev/null
expect "再右键：没有「下载…」了，换成「删除全部已下载的图片」（防：下好了还让下一遍）" \
  "(() => { const n = $D.top(); return n.includes('删除全部已下载的图片') && !n.some((x) => x?.startsWith('下载')); })()"

# —— 删除：不弹确认，说删了几个、多大，能撤销
ab eval "window.__t0 = $D.toasts().length; $S.holdToasts(); $D.pick('删除全部已下载的图片'); true" >/dev/null
expect "点「删除全部已下载的图片」：不弹确认，提示条说删了几个文件多大、改为从原网站查看，带「撤销」（防：删了不知道删了什么，后悔了撤不回）" \
  "/^已删除 $img_count 个文件（[0-9.]+ MB），改为从原网站查看\$/.test($D.last()) && !!$D.act('撤销') && $D.dialogs() === 0"
# 下面先右键看一回菜单才去点「撤销」：上面先让提示条别自己走（shellHelpers.js 的 holdToasts；待定第 120 张那一类）
ab eval "$D.rightClick(window.__m0); true" >/dev/null
expect "删了再右键：又是「下载全部图片」" "$D.top().includes('下载全部图片')"
ab eval "$D.esc(); true" >/dev/null
expect "菜单关了（检查自己的准备）" "$D.menus().length === 0"
ab eval "$D.act('撤销').click(); $S.letToastsGo()" >/dev/null
ab eval "$D.rightClick(window.__m0); true" >/dev/null
expect "点「撤销」：撤回来了，菜单又写「删除全部已下载的图片」（防：撤销点了只关提示条，文件没回来）" \
  "(() => { const n = $D.top(); return n.includes('删除全部已下载的图片') && !n.some((x) => x?.startsWith('下载')); })()"
ab eval "$D.esc(); true" >/dev/null

# —— 没下成：说几张没下成，带「重试」，重试下好
ab eval "$D.M().fail = 1; $D.rightClick(window.__m1); true" >/dev/null
expect "第二条也没下（检查自己的准备）" "$D.top().includes('下载全部图片')"
ab eval "$D.pick('下载全部图片'); true" >/dev/null
img_count1=$(ab eval "window.__fakeShell.items.find((one) => one.id === window.__m1).media.length")
fail_text=$(( img_count1 > 1 ))
[[ $fail_text == 1 ]] && fail_text="$(( img_count1 - 1 )) 张已下载，1 张失败" || fail_text="1 张下载失败"
expect "有一张没下成：说「$fail_text」，带「重试」（防：有没下成的也说全下好了）" "$D.last() === '$fail_text' && !!$D.act('重试')"
ab eval "$D.M().fail = 0; $D.act('重试').click(); true" >/dev/null
expect "点「重试」：再下一遍没下成的，下好说「已下载到资料库」" "$D.last() === '已下载到资料库'"
expect "重试只下这一条" "$D.asked('/v1/media/download').at(-1)?.ids.join() === String(window.__m1)"

# —— 排着的：「正在下载」点不了
ab eval "$D.M().held = true; $D.M().states.delete(window.__m0); $D.M().states.delete(window.__m1); true" >/dev/null
ab eval "$D.rightClick(window.__m0); true" >/dev/null
ab eval "$D.pick('下载全部图片'); true" >/dev/null
expect "又点了下载（检查自己的准备）" "$D.toasts().includes('正在下载')"
ab eval "$D.rightClick(window.__m0); true" >/dev/null
expect "下着的时候再右键：写「正在下载」、点不了（防：点一下又排一遍）" \
  "$D.entry('正在下载')?.disabled === true && !$D.top().includes('下载全部图片')"
ab eval "$D.esc(); true" >/dev/null

# —— 几条：「下载 2 条的图片」，排上就说一声，不一直等着
ab eval "$D.click(window.__m1); setTimeout(() => $D.click(window.__m0, { metaKey: true }), 120); true" >/dev/null
expect "⌘ 点选了两条（检查自己的准备）" "$S.title() === '已选 2 条'"
ab eval "$D.more('.list-pane'); true" >/dev/null
expect "多选的「更多」：一条在下、一条没下，写「下载 2 条的图片」和「导出 2 条」（防：几条时还写「全部」，像是只对一条）" \
  "$D.top().includes('下载 2 条的图片') && $D.top().includes('导出 2 条')"
ab eval "$D.pick('下载 2 条的图片'); true" >/dev/null
expect "点了：说排上了几张、在后台陆续下（防：几条一起下也一直挂着「正在下载」）" "/^已将 [0-9]+ 张图片加入下载队列，将陆续下载到资料库\$/.test($D.last())"
check "几条一起叫后台下" "$D.asked('/v1/media/download').at(-1)?.ids.length === 2"
ab eval "$D.esc(); true" >/dev/null
no_page_errors "单独下载和删除"
