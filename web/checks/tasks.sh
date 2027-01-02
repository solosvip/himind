# 网页检查：设置里的本地处理和本地模型（第 1 段第 34 张工单；browserCheck.sh 拼进来跑，接在 media.sh 后面、用 browserCheck.sh 里的 open_shell 和 $S）。
# 侧栏底部正在做的那几行：拆解在 knowledgeSave.sh，添加文件在 media.sh。
# 等后台回话才画出来的一律用 expect。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell ""
# Esc 按在焦点所在的地方（ab press 会让后台浏览器当页面藏起来了：设置页就不再隔一会儿去要进度）
esc="(document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', bubbles: true, cancelable: true }))"
expect "列表照常" "$S.rows().length > 0"
check "没有在做的事：侧栏底部不写什么（防：写着「AI 正在整理」，其实没有这回事）" "!$S.\$('.sb-task-row')"
ab eval "$S.\$('[data-foot=settings]').click()" >/dev/null
expect "打开设置" "!!$S.\$('.set-nav [data-tab=\"AI 功能\"]')"
ab eval "$S.\$('.set-nav [data-tab=\"AI 功能\"]').click()" >/dev/null
expect "到「AI 功能」" "$S.\$('.set-nav [data-tab=\"AI 功能\"]')?.getAttribute('aria-current') === 'page'"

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
expect "一组三行，一个模型一行：图标、名字、一句话说有什么用＋「了解更多」；右边是「下载 多大」" "(() => { const r = [...document.querySelectorAll('[data-group=\"本地模型\"] [data-model]')]; \
  return r.length === 3 && r.every((one) => one.querySelector('.set-more')) \
  && r.map((one) => one.querySelector('.set-end').textContent).join() === '下载 5.4 GB,下载 3.1 GB,下载 0.3 GB'; })()"
ab eval "$S.\$('[data-model=semantic] .set-more').click()" >/dev/null
expect "「了解更多」：窗口里写能做什么、要下多大、放哪（资料库）" "!!$S.\$('.sheet .about-feats') && $S.\$('.sheet').textContent.includes('需下载') && \
  $S.\$('.sheet').textContent.includes('资料库')"
ab eval "$esc" >/dev/null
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
ab eval "$esc" >/dev/null
no_page_errors "本地处理和本地模型"
