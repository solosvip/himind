# 网页检查：后台任务、本地模型和本地处理（第 1 段第 34 张工单；browserCheck.sh 拼进来跑，接在 media.sh 后面、用 browserCheck.sh 里的 open_shell 和 $S）。
# 知识库露出来时侧栏底部才有后台任务那一块（?sources=all）；正式版里藏着。存到知识库的小窗和拆解进度在 knowledgeSave.sh。
# 等后台回话才画出来的一律用 expect。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null

# 检查里露出来的那种页，装上这里用的小工具（$K）。每一段自己开
open_tasks() {
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__k = (() => {
  const S = window.__shell, $$ = S.$$;
  const item = (id) => window.__fakeShell.items.find((one) => one.id === Number(id));
  const toasts = () => $$('.toast:not([data-leaving]) .toast-message').map((t) => t.textContent);
  const menu = () => $$('.menu:not([data-leaving]) .menu-item .menu-name').map((one) => one.textContent);
  const pick = (start) => { const b = $$('.menu:not([data-leaving]) .menu-item').find((one) =>
    one.querySelector('.menu-name')?.textContent.startsWith(start)); b?.click(); return !!b; };
  // Esc 按在焦点所在的地方（ab press 会让后台浏览器当页面藏起来了：设置页就不再隔一会儿去要进度）
  const esc = () => (document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape',
    bubbles: true, cancelable: true }));
  return { item, toasts, menu, pick, esc };
})();
true
JS
)" >/dev/null
K=window.__k
}

if section 1 正式版里藏着; then
# —— 正式版里藏着
open_shell "?sources=all&live"
expect "照正式版的样子（?live）：列表照常" "$S.rows().length > 0 && !!$S.selected()"
check "侧栏没有知识库、底部没有任务、行上和详情没有「存到知识库」、筛选只有三样（防：只有编造数据的知识库露到正式版里）" \
  "!$S.\$('.sb-nav [data-kb]') && !$S.\$('.sb-tasks') \
    && !$S.\$('.list-pane [data-act=kb]') && !$S.\$('.detail-pane [data-act=kb]') \
    && $S.\$\$('.list-pane .segmented-option').map((b) => b.textContent.trim()).join() === '全部,未读,星标'"
ab eval "$S.hit('KeyL', 'l')" >/dev/null
sleep 0.4
check "按 L：什么都不弹" "!$S.\$('.sheet')"
ab eval "$S.\$('[data-foot=settings]').click()" >/dev/null
expect "设置里本地模型、本地处理照常有（搜索第 04、06 张起一直有，接的是后台真的语义搜索和处理队列）" "!!$S.\$('.set-nav [data-tab]') && !!$S.\$('.set-nav [data-tab=\"模型\"]') \
  && !!$S.\$('.set-nav [data-tab=\"AI 功能\"]')"
no_page_errors "后台任务：正式版里藏着"
fi

if section 2 后台任务和设置; then
open_tasks
expect "侧栏底部写着后台在做的：AI 正在整理几条、几条抓取失败" "(() => { const t = [...document.querySelectorAll('.sb-task-row')].map((r) => r.textContent); \
  return t.length === 2 && /^AI 正在整理 \d+ 条$/.test(t[0]) && /^\d+ 条抓取失败$/.test(t[1]); })()"
# —— 后台任务（照新原型 后台任务.js）
ab eval "$S.\$('.sb-task').click()" >/dev/null
expect "点侧栏底部的任务：弹出列表写是哪几条（不直接跳去设置）" "$K.menu().length >= 4 && $K.menu().includes('重新抓取') && $K.menu().includes('本地处理设置')"
ab eval "window.__bad = window.__fakeShell.items.find((one) => one.proc === 'failed').id; \
  $K.pick(window.__fakeShell.items.find((one) => one.id === window.__bad).lead.split('\n')[0].trim())" >/dev/null
expect "点抓取失败的那一条：去它的来源、打开它" "Number($S.selected()?.dataset.itemId ?? 0) === window.__bad"
check "它的详情里写着评论区没抓到，能重新抓取" "!!$S.\$('.detail-pane [data-row=proc]')"
# 再点之前等上一回弹出的列表淡出拿掉、换来源和开详情的动画停稳（待定第 12 张：CI 上偶发再点开等 25 秒都没弹出来，
# 像是点在了上一回的列表还没收好、或者侧栏还在换的那一下）；没过时印出那一刻有几个弹出层、在不在收、侧栏的任务在不在
expect "上一回弹出的列表收好了、页面停稳了" "!document.querySelector('.menu') && !$S.animating()"
ab eval "$S.\$('.sb-task').click()" >/dev/null
expect "再点开" "$K.menu().includes('重新抓取') || \
  JSON.stringify({ menus: document.querySelectorAll('.menu').length, leaving: document.querySelectorAll('.menu[data-leaving]').length, \
  items: $K.menu(), task: !!$S.\$('.sb-task'), animating: $S.animating() })"
ab eval "$K.pick('重新抓取')" >/dev/null
expect "点「重新抓取」：抓完底部不再写「抓取失败」，右下角说「重新抓取完成」" "$K.item(window.__bad).proc !== 'failed' && \
  ![...document.querySelectorAll('.sb-task-row')].some((r) => r.textContent.includes('抓取失败')) && $K.toasts().includes('重新抓取完成')"
ab eval "$S.\$('.sb-task').click()" >/dev/null
expect "再点开" "$K.menu().includes('本地处理设置')"
ab eval "$K.pick('本地处理设置')" >/dev/null
expect "最下面「本地处理设置」：去设置的「AI 功能」" "$S.\$('.set-nav [data-tab=\"AI 功能\"]')?.getAttribute('aria-current') === 'page'"

# —— 设置：本地处理（照新原型 本地处理说得对.js）
expect "语义搜索未开启：写明没有要处理的，「处理时间」整组变灰点不了，有「前往本地模型」" "document.body.innerText.includes('没有需要处理的内容') && \
  ![...document.querySelectorAll('button')].some((b) => b.textContent === '立即开始') && $S.\$('[data-group=\"什么时候处理\"] .set-card').inert && \
  Number(getComputedStyle($S.\$('[data-group=\"什么时候处理\"] .set-card')).opacity) < 0.6 && \
  [...document.querySelectorAll('button')].some((b) => b.textContent === '前往本地模型')"
ab eval "Object.assign(window.__fakeShell.local.models.semantic, { state: 'ready', progress: 100, on: true }); \
  $S.\$('.set-nav [data-tab=\"资料库\"]').click()" >/dev/null
expect "先去资料库" "$S.\$('.set-nav [data-tab=\"资料库\"]')?.getAttribute('aria-current') === 'page'"
ab eval "$S.\$('.set-nav [data-tab=\"AI 功能\"]').click()" >/dev/null
expect "打开了语义搜索：大数字写已处理的条数（千位逗号），下面写百分比和还剩多少条" "$S.\$('.q-num')?.textContent === '18,240 / 52,000 条' && \
  $S.\$('.q-card .set-desc').textContent.startsWith('35% · 剩余 33,760 条')"
check "有活可排时才有「立即开始」，「处理时间」能改" "[...document.querySelectorAll('button')].some((b) => b.textContent === '立即开始') && \
  !$S.\$('[data-group=\"什么时候处理\"] .set-card').inert"
# 只让假队列走一步就停着：一直走的话，还没看它就全处理完了（下面下模型也一样）
ab eval "$pace.hold('localQueue'); $S.\$('[data-act=run]').click(); $pace.step('localQueue')" >/dev/null
expect "点「立即开始」：数字往上走，按钮变「暂停」" "$S.\$('[data-act=run]').textContent === '暂停' && $S.\$('.q-num').textContent !== '18,240 / 52,000 条'"
ab eval "$S.\$('[data-act=run]').click()" >/dev/null
expect "点「暂停」：停下" "$S.\$('[data-act=run]').textContent !== '暂停'"
ab eval "$pace.release('localQueue')" >/dev/null

# —— 设置：本地模型（照新原型 本地模型一行一个.js）
ab eval "Object.assign(window.__fakeShell.local.models.semantic, { state: 'none', progress: 0, on: false }); \
  $S.\$('.set-nav [data-tab=\"模型\"]').click()" >/dev/null
expect "一组两行，一个模型一行：图标、名字、一句话说有什么用＋「了解更多」；右边是「下载 多大」" "(() => { const r = [...document.querySelectorAll('[data-group=\"本地模型\"] [data-model]')]; \
  return r.length === 2 && r.every((one) => one.querySelector('.set-more')) \
  && r.map((one) => one.querySelector('.set-end').textContent).join() === '下载 5.4 GB,下载 3.1 GB'; })()"
ab eval "$S.\$('[data-model=semantic] .set-more').click()" >/dev/null
expect "「了解更多」：窗口里写能做什么、要下多大、放哪（资料库）" "!!$S.\$('.sheet .about-feats') && $S.\$('.sheet').textContent.includes('需下载') && \
  $S.\$('.sheet').textContent.includes('资料库')"
ab eval "$K.esc()" >/dev/null
expect "Esc 关掉" "!$S.\$('.sheet')"
ab eval "$S.\$('[data-model=semantic] .set-end button').click()" >/dev/null
expect "点「下载」：先弹窗口说清楚要下哪些、一共多大" "!!$S.\$('.sheet') && [...document.querySelectorAll('.sheet button')].some((b) => b.textContent === '下载并开启')"
ab eval "$pace.hold('localModel'); [...document.querySelectorAll('.sheet button')].find((b) => b.textContent === '下载并开启').click(); \
  $pace.step('localModel')" >/dev/null
expect "确认了才开始：右边是进度条和「暂停」，说明写正在下哪一样" "$S.\$('[data-model=semantic]')?.dataset.state === 'downloading' && \
  $S.\$('[data-model=semantic] .set-end').textContent.includes('暂停') && $S.\$('[data-model=semantic] .set-desc').textContent.startsWith('正在下载')"
ab eval "[...document.querySelectorAll('[data-model=semantic] .set-end button')].find((b) => b.textContent === '暂停').click()" >/dev/null
expect "点「暂停」：说明写停在多少，按钮变「继续」" "$S.\$('[data-model=semantic] .set-desc').textContent.startsWith('下载已暂停') && \
  $S.\$('[data-model=semantic] .set-end').textContent.includes('继续')"
ab eval "$pace.release('localModel'); Object.assign(window.__fakeShell.local.models.semantic, { state: 'ready', progress: 100, on: true })" >/dev/null
expect "下完了：右边是开关，开着" "$S.\$('[data-model=semantic] [role=switch]')?.getAttribute('aria-checked') === 'true'"
ab eval "$S.\$('[data-model=semantic] .set-more').click()" >/dev/null
expect "下完了：「了解更多」里能删除模型" "[...document.querySelectorAll('.sheet button')].some((b) => b.textContent === '删除模型')"
ab eval "$K.esc()" >/dev/null
no_page_errors "后台任务和设置"
fi
