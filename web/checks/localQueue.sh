# 网页检查：设置「AI 功能」里的处理进度、处理方式和一条收藏的「现在处理」（搜索第 06 张；browserCheck.sh 拼进来跑，接在 localModels.sh 后面，用 settingsPage.sh 的 $T、localModels.sh 的 $L）。
# 看：只开着本地语音识别时没有活（视频转文字不在这里排）；语义搜索开着时写处理了几条、还剩多久（照后台量的一条几秒算）、都处理完了按钮灰着、正在算的照实写（待定第 63 张），
# 「现在开始」叫后台不等时段就算、按钮变「暂停」；改时段发给后台。列表右键：语义搜索开着才有「现在处理」，点了叫后台把这几条排到最前、右下角说排上了；
# 关着时菜单里没有这一项。内存不够两个本地模型一起跑时（本地模型统一管理第 03 张），点「现在开始」提示条说谁在跑、进度下面写在等谁。假后台在 fakeLocal.ts。每个 ✓ 后面写着它防什么问题。
ab eval "Object.assign($L.models.asr, { state: 'ready', progress: 100, on: true }); $T.tab('AI 功能').click()" >/dev/null
expect "只开着本地语音识别：本地处理没有活可排，说语义搜索没开、开了才在这里显示进度（视频转文字第 03 张；防：写「这里排着的是视频的文字稿」配上建索引的条数，点「立即开始」也不会转视频）" \
  "$T.title() === 'AI 功能' && !!$T.\$('.settings [data-row=\"没有活\"]') && \
  $T.\$('.settings [data-row=\"没有活\"] .set-desc').textContent === '语义搜索未开启，开启后在此显示处理进度' && !$T.\$('[data-act=run]')"
ab eval "Object.assign($L.models.asr, { state: 'none', progress: 0, on: false })" >/dev/null
# 假队列一直停着：这里看的都是「还没处理完」时的样子，它往前走的话，没等看就全处理完了
ab eval "$pace.hold('localQueue'); Object.assign($L.models.semantic, { state: 'ready', progress: 100, on: true, error: null }); \
  Object.assign($L.queue, { done: 18240, total: 52000, running: false, perItem: 3.6 }); $T.tab('资料库').click(); $T.tab('AI 功能').click()" >/dev/null
expect "语义搜索开着：大数字写处理了几条，下面写百分比、还剩几条、约几小时（照后台量的一条 3.6 秒：33,760 条约 34 小时；防：总照 1.4 秒估，说 13 小时其实要一天半）" \
  "$T.title() === 'AI 功能' && $T.\$('.q-num')?.textContent === '18,240 / 52,000 条' \
  && $T.\$('.q-card .set-desc')?.textContent.startsWith('35% · 剩余 33,760 条，约 34 小时')"
ab eval "$T.\$('[data-act=run]').click()" >/dev/null
expect "点「立即开始」：叫后台开始（不等夜里），按钮变「暂停」" "$T.sent('request').some((m) => m.path === '/v1/local/queue' && JSON.parse(m.body).running === true) && $T.\$('[data-act=run]')?.textContent === '暂停'"
ab eval "$T.\$('[data-act=run]').click()" >/dev/null
expect "点「暂停」：叫后台停下" "$T.sent('request').some((m) => m.path === '/v1/local/queue' && JSON.parse(m.body).running === false) && $T.\$('[data-act=run]')?.textContent !== '暂停'"
# 内存统筹（本地模型统一管理第 03 张）：转文字在用本机模型、内存不够两个一起跑——点「现在开始」提示条照实说，进度下面写在等谁
ab eval "$L.wouldWait = '转写'; $T.\$('[data-act=run]').click(); true" >/dev/null
expect "内存不够时点「立即开始」：提示条说转文字正在执行、建索引已排进队伍、它做完就接着做（防：说「开始处理」却一直不动）" "[...document.querySelectorAll('.toast:not([data-leaving]) .toast-message')].some((t) => t.textContent === '可用内存不足，转写正在进行，建立索引已加入队列，稍后自动开始')"
expect "进度下面写排着在等转文字（防：只写「正在处理」，看着不动以为坏了）" "!!$T.\$('.q-card .set-desc[data-waiting]') && $T.\$('.q-card .set-desc').textContent.endsWith('正在等待转写完成（可用内存不足，无法同时运行）')"
ab eval "$L.wouldWait = null; $T.\$('[data-act=run]').click(); true" >/dev/null
expect "再点「暂停」（检查自己的准备）" "$T.\$('[data-act=run]')?.textContent !== '暂停'"
# 点了「暂停」、手上那条还没算完（待定第 63 张：一条长视频要几分钟）
ab eval "$L.slowItem = true; $T.\$('[data-act=run]').click(); true" >/dev/null
expect "再点「立即开始」：提示条说开始了（检查自己的准备）" "$T.\$('[data-act=run]')?.textContent === '暂停' && [...document.querySelectorAll('.toast:not([data-leaving]) .toast-message')].some((t) => t.textContent.startsWith('已开始处理，期间电脑不会睡眠'))"
ab eval "$T.\$('[data-act=run]').click(); true" >/dev/null
expect "点「暂停」、手上那条还没算完：按钮马上换回「立即开始」，写处理完当前一条后暂停（防：说已暂停，风扇还转着，不知道停没停）" "$T.\$('[data-act=run]')?.textContent === '立即开始' && $T.\$('.q-card .set-desc').textContent.endsWith('处理完当前一条后暂停')"
ab eval "Object.assign($L, { slowItem: false }); Object.assign($L.queue, { finishing: false, running: true, awake: false }); true" >/dev/null
expect "只是新存的在算：按钮也是「暂停」，不说电脑不会睡眠（防：正在算，按钮却写「立即开始」；没拦着睡眠却说不会睡）" "$T.\$('[data-act=run]')?.textContent === '暂停' && $T.\$('.q-card .set-desc').textContent.endsWith('正在处理')"
# 后台没开始（刚好都算完了）：不弹「已开始处理」
ab eval "Object.assign($L.queue, { running: false, done: 51990 }); true" >/dev/null
expect "不足一小时写分钟、不足一分钟照实写（防：一律写约 1 小时）" "$T.\$('.q-card .set-desc')?.textContent === '99% · 剩余 10 条，不到 1 分钟' && $T.\$('[data-act=run]')?.textContent === '立即开始'"
ab eval "window.__dropToasts()" >/dev/null
expect "前面的提示条收起了（检查自己的准备）" "![...document.querySelectorAll('.toast:not([data-leaving]) .toast-message')].some((t) => t.textContent.startsWith('已开始处理'))"
ab eval "$L.refuseStart = true; $T.\$('[data-act=run]').click(); true" >/dev/null
expect "后台没开始：不说已开始（检查自己的准备：发出去了）" "$T.sent('request').filter((m) => m.path === '/v1/local/queue').at(-1).body.includes('true')"
check "后台没开始：右下角不弹「已开始处理」（防：什么都没做，却说期间电脑不会睡眠）" "![...document.querySelectorAll('.toast:not([data-leaving]) .toast-message')].some((t) => t.textContent.startsWith('已开始处理'))"
# 都处理完了（2026-11-29 用户报的：剩 0 条还写约 1 小时，「立即开始」是蓝的）
ab eval "$L.refuseStart = false; $L.queue.done = 52000; true" >/dev/null
expect "都处理完了：写「全部处理完成」，不写百分比和多久；「立即开始」灰着、点不了" "$T.\$('.q-card .set-desc')?.textContent === '全部处理完成' && $T.\$('[data-act=run]')?.disabled === true && $T.\$('[data-act=run]').dataset.variant === 'secondary' && $T.\$('[data-act=run]')?.textContent === '立即开始'"
ab eval "$L.queue.done = 18240; true" >/dev/null
check "「处理时间」里约占多少内存照后台给的写（防：后台改了，这里还写着旧的 5～6 GB）" "$T.\$('[data-group=\"什么时候处理\"] .set-info').getAttribute('aria-label').includes('处理时约占 6 GB 内存')"

# —— 列表右键「现在处理」：从设置回到列表时网页再问一回语义搜索开没开
# （设置页是 open_settings_page 打开的，只装了设置的帮手；列表这段要用壳的帮手 window.__shell）
ab eval "$(cat $here/shellHelpers.js)" >/dev/null
Q="window.__queueCheck"
ab eval "$(cat <<'JS'
window.__queueCheck = (() => {
  const S = window.__shell;
  const rowOf = (id) => S.$('.list-pane .item-row[data-item-id="' + id + '"]');
  const click = (id, mods = {}) => rowOf(id).dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, ...mods }));
  const rightClick = (id) => { const r = rowOf(id).getBoundingClientRect(); rowOf(id).dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: r.left + 40, clientY: r.top + 20 })); };
  const menu = () => [...(S.$$('.menu:not([data-leaving])')[0]?.querySelectorAll('.menu-item .menu-name') ?? [])].map((one) => one.textContent);
  const pick = (label) => [...(S.$$('.menu:not([data-leaving])')[0]?.querySelectorAll('.menu-item') ?? [])].find((one) => one.querySelector('.menu-name')?.textContent === label)?.click();
  const esc = () => (document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', bubbles: true, cancelable: true }));
  const ids = () => S.rows().slice(0, 2).map((row) => Number(row.dataset.itemId));
  const toast = (text) => [...document.querySelectorAll('.toast:not([data-leaving])')].some((t) => t.textContent.includes(text));
  return { rowOf, click, rightClick, menu, pick, esc, ids, toast };
})();
true
JS
)" >/dev/null
ab eval "$T.\$('.sb [data-leave]').click()" >/dev/null
expect "回到列表" "!document.querySelector('.settings') && window.__shell.rows().length > 1"
ab eval "$Q.rightClick($Q.ids()[0]); true" >/dev/null
expect "语义搜索开着：右键菜单有「立即处理」，排在导出那一组、「将 1 条移到废纸篓」前面（防：白天存的大批要等一夜，点一条也没处点）" "(() => { const m = $Q.menu(); return m.includes('立即处理') && m.indexOf('立即处理') < m.findIndex((one) => one.includes('废纸篓')); })()"
ab eval "$Q.pick('立即处理'); true" >/dev/null
expect "点了：叫后台把这一条排到最前，右下角说已加入队列、处理完成后即可搜索" "JSON.stringify($L.processed) === JSON.stringify([$Q.ids()[0]]) && $Q.toast('已加入队列，处理完成后即可搜索')"
ab eval "$Q.esc(); $Q.click($Q.ids()[0]); setTimeout(() => $Q.click($Q.ids()[1], { metaKey: true }), 120); setTimeout(() => $Q.rightClick($Q.ids()[1]), 300); true" >/dev/null
expect "选两条右键：一起排上（防：只排了右键的那一条）" "$Q.menu().includes('立即处理')"
ab eval "$Q.pick('立即处理'); true" >/dev/null
expect "右下角说加入队列 2 条" "$L.processed.length === 3 && [...$L.processed.slice(1)].sort().join() === [...$Q.ids()].sort().join() && $Q.toast('已将 2 条加入队列')"
ab eval "$L.wouldWait = '转写'; $Q.rightClick($Q.ids()[1]); true" >/dev/null
expect "内存不够时再右键" "$Q.menu().includes('立即处理')"
ab eval "$Q.pick('立即处理'); true" >/dev/null
expect "内存不够两个一起跑：提示条说转文字正在执行、2 条建索引已排进队伍（防：说「马上处理」却一直不动）" "$L.processed.length === 5 && $Q.toast('可用内存不足，转写正在进行，2 条建立索引已加入队列，稍后自动开始')"
ab eval "$L.wouldWait = null; true" >/dev/null

# —— 关掉语义搜索：没有「现在处理」
ab eval "$Q.esc(); $L.models.semantic.on = false; $T.\$('[data-foot=settings]').click()" >/dev/null
expect "去一下设置" "!!document.querySelector('.settings')"
ab eval "$T.\$('.sb [data-leave]').click()" >/dev/null
expect "再回到列表" "!document.querySelector('.settings') && window.__shell.rows().length > 1"
ab eval "$Q.rightClick($Q.ids()[0]); true" >/dev/null
expect "语义搜索关着：右键菜单里没有「立即处理」（防：点了说排上了，其实不会算）" "$Q.menu().length > 0 && !$Q.menu().includes('立即处理')"
ab eval "$Q.esc(); $L.models.semantic.on = true; true" >/dev/null
no_page_errors "本地处理和「立即处理」"
