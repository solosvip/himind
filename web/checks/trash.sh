# 网页检查：废纸篓和撤销（browserCheck.sh 拼进来跑，接在 authors.sh 后面、用 browserCheck.sh 里的 open_shell 和 $S；第 1 段第 15 张工单）。
# 新原型的四个检查改写过来（这一段只有 X、还没有多选和知识库）：废纸篓里（按钮只有放回、彻底删除，「清空」先确认）、
# 删掉以后开下一条（撤销时再打开，⌘⌫ 在废纸篓里是彻底删除）、撤销说是哪条（「已撤销：…」、「查看」）、撤销只有一份（提示条撤过的 ⌘Z 不再撤）。
# 还有：侧栏废纸篓旁的条数、拖到废纸篓上、菜单的「移到废纸篓」、后台没开时放回来、在输入框里 ⌘Z 不撤 himind 的、菜单栏的「撤销」。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell ""
ab eval "$(cat <<'JS'
window.__tr = (() => {
  const S = window.__shell, F = () => window.__fakeShell;
  const item = (id) => F().items.find((one) => one.id === id);
  const ids = () => S.rows().map((row) => Number(row.dataset.itemId));
  const rowOf = (id) => S.$('.item-row[data-item-id="' + id + '"]');
  const opened = () => Number(S.selected()?.dataset.itemId ?? 0);
  // 整张列表从新到旧（不在废纸篓里的；列表只画看得见的那几十行）
  const order = () => F().items.filter((one) => !one.trashed && one.source === 'x').sort((a, b) => b.saved_at.localeCompare(a.saved_at) || b.id - a.id).map((one) => one.id);
  const binned = () => F().items.filter((one) => one.trashed && one.source === 'x').length;
  const kept = () => F().items.filter((one) => !one.trashed && one.source === 'x').length;
  const trashCount = () => S.$('.sb [data-scope="废纸篓"] .nav-row-count')?.textContent ?? '';
  const allCount = () => S.$('.sb [data-scope=""] .nav-row-count')?.textContent ?? '';
  const cmd = (code, key, target = window) => target.dispatchEvent(new KeyboardEvent('keydown', { code, key, metaKey: true, bubbles: true, cancelable: true }));
  const del = () => cmd('Backspace', 'Backspace');
  const undo = () => cmd('KeyZ', 'z');
  const toasts = () => S.$$('.toast:not([data-leaving]) .toast-message').map((one) => one.textContent);
  const last = () => toasts().at(-1) ?? '';
  // 提示条按出现的先后编号（data-id 越来越大）：toastTop 是现在最新的那条的号，newToasts(号) 是比它新的那几条写的什么
  const toastTop = () => Math.max(0, ...S.$$('.toast').map((one) => Number(one.dataset.id)));
  const newToasts = (after) => S.$$('.toast').filter((one) => Number(one.dataset.id) > after).map((one) => one.querySelector('.toast-message')?.textContent ?? '');
  const act = (label) => S.$$('.toast:not([data-leaving]) .toast-action').filter((one) => one.textContent === label).at(-1);
  const head = (id) => { const text = item(id).lead.split('\n')[0].trim(); return text.length > 12 ? text.slice(0, 12) + '…' : text; };
  const caps = () => S.$$('.detail-pane .tb-right .cap-button').map((one) => one.dataset.act ?? one.getAttribute('aria-label'));
  const rowActs = (id) => [...(rowOf(id)?.querySelectorAll('.item-row-body [data-act]') ?? [])].map((one) => one.dataset.act);
  const menu = () => S.$$('.menu:not([data-leaving]) .menu-item .menu-name').map((one) => one.textContent);
  const pick = (label) => S.$$('.menu:not([data-leaving]) .menu-item').find((one) => one.querySelector('.menu-name')?.textContent === label)?.click();
  const dialog = () => S.$('.confirm-backdrop:not([data-leaving]) .confirm');
  const trashAsks = () => F().sent.filter((m) => m.type === 'request' && (m.path === '/v1/items/trash' || m.path === '/v1/items/purge')).map((m) => m.path + ' ' + m.body);
  return { item, ids, order, rowOf, opened, binned, kept, trashCount, allCount, cmd, del, undo, toasts, last, toastTop, newToasts, act, head, caps, rowActs, menu, pick, dialog, trashAsks };
})();
JS
)" >/dev/null
T=window.__tr
expect "外壳画出来了，自动打开了第一条" "$S.rows().length > 0 && $T.opened() === $T.ids()[0]"

# —— 侧栏：废纸篓旁写着里面几条；全部推文不算废纸篓里的
expect "侧栏废纸篓旁写着里面几条，「全部推文」只数不在废纸篓里的（防：扔掉的还算在全部里，或者不知道废纸篓里有东西）" "$T.binned() === 1 && $T.trashCount() === '1' && $T.allCount() === String($T.kept()) && $T.ids().every((id) => !$T.item(id).trashed)"

# —— 删掉正开着的那条：详情换成它下面一条，选中跟过去；⌘Z 原来那条回来并重新打开（新原型 删掉以后开下一条.js）
ab eval "$S.rows()[1].click()" >/dev/null
expect "打开第 2 条" "$T.opened() === $T.ids()[1] && !$S.animating()"
ab eval "window.__o = $T.ids(); window.__n = $T.kept(); $T.del(); true" >/dev/null
check "按 ⌘⌫：不弹确认（防：每扔一条都要再点一次）" "!$T.dialog()"
expect "收起来以后拿掉：详情换成原来的第 3 条，选中跟过去，侧栏、工具栏的数跟着变（防：删掉开着的那条，右边一下子空了）" "!$T.rowOf(window.__o[1]) && $T.opened() === window.__o[2] && $T.item(window.__o[1]).trashed === true && $T.trashCount() === '2' && $T.allCount() === String(window.__n - 1) && $S.\$('.list-pane .tb-count')?.textContent === String(window.__n - 1)"
expect "提示条写着扔掉的是哪条，带「撤销」（防：连删几条分不清哪个「撤销」是哪条）" "$T.last() === '已将「' + $T.head(window.__o[1]) + '」移到废纸篓' && !!$T.act('撤销')"
ab eval "$T.undo()" >/dev/null
expect "⌘Z：扔掉的那条回到原来的位置，重新打开（防：撤销了还得自己去找它）" "$T.item(window.__o[1]).trashed === false && JSON.stringify($T.ids().slice(0, 3)) === JSON.stringify(window.__o.slice(0, 3)) && $T.opened() === window.__o[1] && $T.trashCount() === '1'"
expect "⌘Z 的提示条写着撤的是哪一步、是哪条" "$T.last() === '已撤销：移到废纸篓「' + $T.head(window.__o[1]) + '」'"

# —— 还在收的时候（动画放慢 12 倍，一下收约 3 秒）：列表留着它，不一下子没了；后台说放好了提示条就出来，这时马上 ⌘Z 也撤得了，它放回来
ab eval "document.documentElement.style.setProperty('--motion-scale', '12'); window.__q = $T.ids()[1]; $T.rowOf(window.__q).click(); true" >/dev/null
expect "（动画放慢）打开第 2 条" "$T.opened() === window.__q"
ab eval "$T.del()" >/dev/null
expect "按 ⌘⌫、后台说放好了：还在收，列表留着它，提示条已经出来（防：收到一半一下子没了、下面的往上跳；提示条等收完才出来，这时 ⌘Z 撤不了）" "$T.item(window.__q).trashed === true && !!$T.rowOf(window.__q) && $T.rowOf(window.__q).getAnimations().some((a) => a.playState === 'running') && $T.last() === '已将「' + $T.head(window.__q) + '」移到废纸篓'"
ab eval "$T.undo()" >/dev/null
expect "还在收就按 ⌘Z：撤回来了，那一行马上放回来、看得清，还开着它" "$T.item(window.__q).trashed === false && !!$T.rowOf(window.__q) && $T.rowOf(window.__q).getAnimations().length === 0 && getComputedStyle($T.rowOf(window.__q)).opacity === '1' && $T.opened() === window.__q"
sleep 3.5
check "原来那一下该收完的时候过了：它还在列表里，还开着（防：撤了以后收完照样拿掉）" "$T.ids().includes(window.__q) && $T.opened() === window.__q && $T.trashCount() === '1'"
ab eval "document.documentElement.style.removeProperty('--motion-scale')" >/dev/null

# —— 最后一条：换成上面一条；提示条上的「撤销」也重新打开
ab eval "window.__end = $T.order().at(-1); window.__above = $T.order().at(-2); $S.listScroller().scrollTop = $S.listScroller().scrollHeight; true" >/dev/null
expect "滚到最底下，最后一条画出来了" "!!$T.rowOf(window.__end)"
ab eval "$T.rowOf(window.__end).click()" >/dev/null
expect "打开整张列表的最后一条" "$T.opened() === window.__end && !$S.animating()"
ab eval "$S.holdToasts(); $T.del()" >/dev/null
# 等这一条的提示条出来再点它的「撤销」（前面那条提示条可能还没走，CI 机器慢时尤其）
expect "删掉最后一条：详情换成它上面一条，提示条说扔的是它" "!$T.rowOf(window.__end) && $T.opened() === window.__above && $T.last() === '已将「' + $T.head(window.__end) + '」移到废纸篓'"
ab eval "$T.act('撤销').click(); $S.letToastsGo()" >/dev/null
expect "点提示条上的「撤销」：删掉的那条回来、重新打开" "$T.item(window.__end).trashed === false && $T.opened() === window.__end"

# —— 撤销只有一份（新原型 撤销只有一份.js）：先标星、再扔；提示条撤了扔，⌘Z 撤的是更早的标星
ab eval "$S.listScroller().scrollTop = 0" >/dev/null
expect "滚回最上面" "$T.ids()[0] === $T.order()[0] && !$S.animating()"
ab eval "window.__s = $T.ids()[0]; window.__star = $T.item(window.__s).starred; $T.rowOf(window.__s).click(); true" >/dev/null
expect "打开第 1 条" "$T.opened() === window.__s && !$S.animating()"
ab eval "$S.hit('KeyS', 's')" >/dev/null
expect "按 S 标星" "$T.item(window.__s).starred === !window.__star"
ab eval "$S.holdToasts(); $T.del()" >/dev/null
expect "再按 ⌘⌫ 扔掉，提示条说扔的是它" "$T.item(window.__s).trashed === true && $T.last() === '已将「' + $T.head(window.__s) + '」移到废纸篓' && !!$T.act('撤销')"
ab eval "$T.act('撤销').click(); $S.letToastsGo()" >/dev/null
expect "点提示条上的「撤销」：这条回来了" "$T.item(window.__s).trashed === false && !!$T.rowOf(window.__s)"
ab eval "$T.undo()" >/dev/null
expect "再按 ⌘Z：撤的是更早的标星，没有把刚撤回的那步再撤一遍（防：提示条撤过的 ⌘Z 又撤一回，这条又进了废纸篓）" "$T.item(window.__s).trashed === false && $T.item(window.__s).starred === window.__star && $T.last().startsWith('已撤销：' + (window.__star ? '取消标星' : '标星'))"

# —— 在输入框里 ⌘Z 是输入框自己的撤销；菜单栏的「撤销」也撤 himind 的
steady "$S.marks().length"
ab eval "window.__asked = $S.marks().length; const box = document.createElement('input'); box.id = 'probe'; document.body.append(box); box.focus(); $T.cmd('KeyZ', 'z', box); true" >/dev/null
check "焦点在输入框里按 ⌘Z：不撤 himind 的（防：在搜索框里撤一个字，却把刚才的标星撤了）" "!document.querySelector('.toast:not([data-leaving]) .toast-message')?.textContent.startsWith('已撤销：标为') && $S.marks().length === window.__asked"
ab eval "document.getElementById('probe').remove()" >/dev/null
ab eval "window.__g = $T.ids()[2]; $T.rowOf(window.__g).click(); true" >/dev/null
expect "打开第 3 条" "$T.opened() === window.__g && !$S.animating()"
ab eval "window.__s3 = $T.item(window.__g).starred; $S.hit('KeyS', 's')" >/dev/null
expect "按 S 标星" "$T.item(window.__g).starred === !window.__s3"
ab eval "window.__fakeShell.command('undo')" >/dev/null
expect "点菜单栏「编辑 › 撤销」：撤 himind 的上一步（防：⌘Z 被菜单接走以后什么都不撤）" "$T.item(window.__g).starred === window.__s3 && $T.last().startsWith('已撤销：')"

# —— 菜单里的「移到废纸篓」；后台没开时放回来
ab eval "window.__m = $T.ids()[3]; $T.rowOf(window.__m).querySelector('.item-row-menu').click(); true" >/dev/null
expect "「更多」最后隔一道线是「移到废纸篓」" "$T.menu().at(-1) === '移到废纸篓'"
ab eval "window.__fakeShell.setOnline(false); $T.pick('移到废纸篓'); true" >/dev/null
expect "后台没开时扔：提示条说为什么，那一条马上放回来、看得清（防：界面上扔了，其实还在）" "$T.toasts().includes('移到废纸篓失败：无法连接后台') && $T.rowOf(window.__m) && $T.rowOf(window.__m).getAnimations().length === 0 && getComputedStyle($T.rowOf(window.__m)).opacity === '1' && $T.item(window.__m).trashed !== true"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
expect "后台起来了" "!document.querySelector('[role=status]') && $S.rows().length > 0"
ab eval "$T.rowOf(window.__m).querySelector('.item-row-menu').click()" >/dev/null
expect "再开「更多」" "$T.menu().at(-1) === '移到废纸篓'"
ab eval "$T.pick('移到废纸篓')" >/dev/null
expect "这回扔掉了" "$T.item(window.__m).trashed === true && !$T.rowOf(window.__m)"

# —— 撤销说是哪条（新原型 撤销说是哪条.js）：到废纸篓里再 ⌘Z，撤回来的那条不在眼前，给「查看」
ab eval "$S.\$('.sb [data-scope=\"废纸篓\"]').click()" >/dev/null
expect "点侧栏的废纸篓：列表只有废纸篓里的，标题写着几条，没有筛选（防：废纸篓里也能筛未读，筛了什么都没有）" "$S.title() === '废纸篓' && $T.ids().length === $T.binned() && $T.ids().every((id) => $T.item(id).trashed) && $S.\$('.list-pane .tb-count')?.textContent === String($T.binned()) && !$S.\$('.list-pane .segmented')"
check "废纸篓最上面一行说明，右边「清空」（防：不知道会不会自动清空）" "$S.\$('.trash-note span')?.textContent === '废纸篓不会自动清空，其中的内容可随时放回。' && $S.\$('.trash-note button')?.textContent === '清空'"
ab eval "$S.holdToasts(); $T.undo()" >/dev/null
expect "在废纸篓里 ⌘Z 撤的是扔掉第 4 条：它不在废纸篓了，提示条上有「查看」" "$T.item(window.__m).trashed === false && !$T.rowOf(window.__m) && $T.last() === '已撤销：移到废纸篓「' + $T.head(window.__m) + '」' && !!$T.act('查看')"
ab eval "$T.act('查看').click(); $S.letToastsGo()" >/dev/null
expect "点「查看」：到全部推文、打开撤回来的那条（防：撤销了不知道它回到哪去了）" "$S.title() === '全部推文' && $T.opened() === window.__m"

# —— 废纸篓里（新原型 废纸篓里.js）：按钮只有放回、彻底删除
ab eval "window.__m2 = $T.ids()[1]; $T.rowOf(window.__m2).click(); true" >/dev/null
expect "打开第 2 条" "$T.opened() === window.__m2 && !$S.animating()"
ab eval "$T.del()" >/dev/null
expect "再扔一条，废纸篓里有两条" "$T.binned() === 2 && $T.trashCount() === '2'"
ab eval "$S.\$('.sb [data-scope=\"废纸篓\"]').click()" >/dev/null
expect "到废纸篓（来过了：不再自动打开第一条，开着的是上回那条，它已经不在这里了）" "$S.title() === '废纸篓' && $T.ids().length === 2 && !$S.animating()"
ab eval "$S.rows()[0].click()" >/dev/null
expect "打开废纸篓里的第一条" "$T.opened() === $T.ids()[0] && !$S.animating()"
expect "详情工具栏只有「放回」「彻底删除」（加「更多」），每条上也只有这两个（防：标星、分类对要扔掉的没意义，放回藏在「更多」里难找）" "JSON.stringify($T.caps()) === JSON.stringify(['restore', 'purge', '更多']) && JSON.stringify($T.rowActs($T.ids()[0])) === JSON.stringify(['restore', 'purge'])"
ab eval "window.__first = $T.ids()[0]; window.__second = $T.ids()[1]; $S.\$('.detail-pane [data-act=\"restore\"]').click(); true" >/dev/null
expect "点「放回」：这条回去了，详情换成下一条，提示条说放回了" "$T.item(window.__first).trashed === false && $T.opened() === window.__second && $T.ids().length === 1 && $T.last() === '已将「' + $T.head(window.__first) + '」从废纸篓放回'"

# —— 废纸篓里 ⌘⌫ 是彻底删除：先确认，焦点在「彻底删除」上；Tab 到取消再回车是取消
ab eval "window.__toastTop = $T.toastTop(); $T.del(); true" >/dev/null
expect "废纸篓里按 ⌘⌫：弹出彻底删除的确认框，写着删了无法恢复，焦点在「彻底删除」上（回车就删，和访达一样）" "$T.dialog()?.querySelector('.confirm-title')?.textContent === '彻底删除这条内容？' && $T.dialog().querySelector('.confirm-detail')?.textContent === '删除后无法恢复，也不能用 ⌘Z 撤销。' && document.activeElement?.dataset.answer === 'yes'"
# 只看按 ⌘⌫ 以后新出的提示条里有没有「移到废纸篓」，不数总共几条、也不看按之前就在的（待定 89）：
# 上一步「放回」的提示条 4 秒后自己走，机器挤时数到这里已经少了一条；机器快时前面「再扔一条」那条「移到废纸篓」还没走
check "不弹「已移到废纸篓」的提示条（本来就在废纸篓里）" "!$T.newToasts(window.__toastTop).some((one) => one.endsWith('」移到废纸篓'))"
ab press Tab >/dev/null
ab press Enter >/dev/null
expect "Tab 到「取消」再回车：取消，这条还在" "!$T.dialog() && !!$T.item(window.__second) && !!$T.rowOf(window.__second)"
ab eval "$T.del()" >/dev/null
expect "再按 ⌘⌫" "!!$T.dialog() && document.activeElement?.dataset.answer === 'yes'"
ab press Enter >/dev/null
expect "直接回车：彻底删掉了，废纸篓空了，写着「废纸篓为空」（防：确认了还在）" "!$T.item(window.__second) && $T.ids().length === 0 && $S.\$('.list-pane .empty-state-title')?.textContent === '废纸篓为空' && $T.trashCount() === '' && !$S.\$('.trash-note')"
ab eval "window.__u = $T.toasts().length; $T.undo(); true" >/dev/null
expect "彻底删掉的 ⌘Z 撤不回来，也不会错撤到它上面（这里撤的是更早的「从废纸篓放回」）" "!$T.item(window.__second) && $T.item(window.__first).trashed === true && $T.ids().length === 1"

# —— 清空：先确认，写着清空哪个来源的废纸篓、里面几条；确认了就空了
ab eval "$S.\$('.trash-note button').click()" >/dev/null
expect "点「清空」：先弹确认框，写着清空 X 的废纸篓，几条单独排在要点里，按钮是「清空废纸篓」" "$T.dialog()?.querySelector('.confirm-title')?.textContent === '清空 X 的废纸篓？' && $T.dialog().querySelector('.facts')?.textContent === '将彻底删除1 条' && $T.dialog().querySelector('.confirm-detail')?.textContent === '删除后无法恢复，也不能用 ⌘Z 撤销。' && document.activeElement?.textContent === '清空废纸篓'"
ab press Enter >/dev/null
expect "确认以后：X 的废纸篓空了，列表写着「废纸篓为空」" "$T.binned() === 0 && $T.ids().length === 0 && $S.\$('.list-pane .empty-state-title')?.textContent === '废纸篓为空'"
check "清空是一次让后台删整个来源的废纸篓（防：一条条发，几千条时要发几千回）" "$T.trashAsks().at(-1) === '/v1/items/purge {\"source\":\"x\"}'"

# —— 拖到侧栏的废纸篓上：移到废纸篓（窗口矮一些：来源、作者占得少了，900 高时拖起来废纸篓还在眼前，查不到「自己往下滚」）
ab set viewport 1440 560 >/dev/null
ab eval "$S.\$('.sb [data-scope=\"\"]').click()" >/dev/null
expect "回到全部推文" "$S.title() === '全部推文' && $S.rows().length > 0 && !$S.animating()"
# 拖眼前看得见的一条（列表多画的那几行在窗口外面，在那里按下去是选字）
ab eval "window.__d = Number($S.rows().find((row) => { const box = row.querySelector('.item-row-avatar').getBoundingClientRect(); return box.top > 80 \
  && box.bottom < window.innerHeight - 40 && !row.hasAttribute('data-selected'); }).dataset.itemId); true" >/dev/null
xy() { local p=$(ab eval "(() => { const r = $1.getBoundingClientRect(); return Math.round(r.left + r.width / 2) + ' ' + Math.round(r.top + r.height / 2); })()"); print -r -- ${p//\"/}; }
from=$(xy "$T.rowOf(window.__d).querySelector('.item-row-avatar')"); mid=$(xy "$S.\$('.sb-scope')")
x=${from% *} y=${from#* } tx=${mid% *} ty=${mid#* }
ab mouse move $x $y >/dev/null; ab mouse down >/dev/null
for k in 1 2 3 4 5 6 7 8 9 10; do ab mouse move $(( x + (tx - x) * k / 10 )) $(( y + (ty - y) * k / 10 )) >/dev/null; done
sleep 0.3
check "拖起来以后分类下面多出「拖到此处新建分类」，废纸篓被挤到侧栏看不见的地方" "!!document.querySelector('[data-drop=newcat]') && $S.\$('.sb-trash').getBoundingClientRect().top >= $S.\$('.sb-scope').getBoundingClientRect().bottom - 4"
edge=$(ab eval "(() => { const r = $S.\$('.sb-scope').getBoundingClientRect(); return Math.round(r.left + r.width / 2) + ' ' + Math.round(r.bottom - 8); })()"); edge=${edge//\"/}
ab mouse move ${=edge} >/dev/null
expect "拖到侧栏下沿：侧栏自己往下滚，废纸篓露出来（防：废纸篓、靠下的分类被挤到看不见的地方，拖不过去）" "(() => { const box = $S.\$('.sb-scope').getBoundingClientRect(), row = $S.\$('.sb-trash').getBoundingClientRect(); return row.top >= box.top && row.bottom <= box.bottom; })()"
# 废纸篓刚露全时侧栏还在往下滚，这时量它，鼠标落下去就差了一截、打到侧栏底板上（待定第 58 张，CI 里抓到差 18）：等滚停了再量
expect "侧栏滚到底停住了" "(() => { const sc = $S.\$('.sb-scope'); return sc.scrollTop >= sc.scrollHeight - sc.clientHeight - 1; })()"
to=$(xy "$S.\$('.sb [data-scope=\"废纸篓\"]')")
ab mouse move ${=to} >/dev/null
sleep 0.2
# 偶发没过（待定第 51、58 张，CI 里四回）：第 58 张抓到现场，是侧栏没滚停就量了废纸篓，前面已等它滚停。没过时还印出鼠标下面是什么、
# 侧栏滚到哪、灰块在谁身上、拖着的卡片写什么，再碰到照它开新单
drop_report() { print -r -- "  当时：$(ab eval "(() => { const [x, y] = '${to}'.split(' ').map(Number), hit = document.elementFromPoint(x, y), sc = $S.\$('.sb-scope'), t = $S.\$('.sb-trash')?.getBoundingClientRect(); return JSON.stringify({ to: [x, y], hit: hit?.className?.toString().slice(0, 60) ?? null, drop: hit?.closest('[data-drop]')?.dataset.drop ?? null, hover: document.querySelector('[data-drop-hover]')?.dataset.drop ?? null, label: document.querySelector('.drag-label')?.textContent ?? null, dragging: document.documentElement.hasAttribute('data-dragging'), scroll: [sc.scrollTop, sc.scrollHeight - sc.clientHeight], trash: t && [Math.round(t.top), Math.round(t.bottom)] }); })()")"; }
expect "拖到侧栏的废纸篓上：它出灰块，卡片下面写着「移到废纸篓」（防：拖过去不知道松手会怎样）" "$S.\$('.sb-trash')?.hasAttribute('data-drop-hover') && document.querySelector('.drag-label')?.textContent === '移到废纸篓'" || { drop_report; false; }
ab mouse up >/dev/null
expect "松手：那一条进了废纸篓，提示条带撤销" "$T.item(window.__d).trashed === true && !$T.rowOf(window.__d) && $T.last() === '已将「' + $T.head(window.__d) + '」移到废纸篓' && !!$T.act('撤销')"
ab set viewport 1440 900 >/dev/null

# —— 扔进废纸篓马上去废纸篓放回：前一页那几行还没收完，也挡不住这一下（2026-11-19 CI 上抓到：收起还没走完就去点「放回」，这一下被悄悄吞了，什么反应都没有）
# 动画放慢 20 倍（收起要 4.8 秒），点「放回」时前一页那一条一定还在收
ab eval "$S.\$('.sb [data-scope=\"\"]').click()" >/dev/null
expect "回到全部推文" "$S.title() === '全部推文' && $S.rows().length > 0 && !$S.animating()"
ab eval "window.__q = $T.ids()[0]; $T.rowOf(window.__q).click(); true" >/dev/null
expect "打开第一条" "$T.opened() === window.__q && !$S.animating()"
ab eval "document.documentElement.style.setProperty('--motion-scale', '20'); $T.del(); true" >/dev/null
expect "放慢动画、按 ⌘⌫：后台已经放进废纸篓，那一行还在收" "$T.item(window.__q).trashed === true && !!$T.rowOf(window.__q)"
ab eval "$S.\$('.sb [data-scope=\"废纸篓\"]').click()" >/dev/null
expect "马上去废纸篓：那一条在里面" "$S.title() === '废纸篓' && !!$T.rowOf(window.__q)"
ab eval "$T.rowOf(window.__q).querySelector('[data-act=\"restore\"]').click(); true" >/dev/null
expect "点这一条上的「放回」：放回去了，提示条说放回了（防：前一页那一行还没收完，这一下被悄悄吞掉）" "$T.item(window.__q).trashed === false && $T.last() === '已将「' + $T.head(window.__q) + '」从废纸篓放回'"
# 放回那一下也在收，不等它收完就回全部推文
ab eval "$S.\$('.sb [data-scope=\"\"]').click()" >/dev/null
expect "马上回全部推文：放回的那一条在列表里，好好地画着（防：换页时没收完的那一行收成 0 高、看不见）" "$S.title() === '全部推文' && $T.rowOf(window.__q)?.getBoundingClientRect().height > 40 && getComputedStyle($T.rowOf(window.__q)).opacity === '1'"
ab eval "document.documentElement.style.removeProperty('--motion-scale'); true" >/dev/null
sleep 5
check "前一页那两回收完以后也不动列表：那一条还在（防：回到同一页 pageKey 一样，收完把放回来的又从列表里拿掉）" "!!$T.rowOf(window.__q) && $T.rowOf(window.__q).getBoundingClientRect().height > 40"
no_page_errors "扔进废纸篓马上放回"
