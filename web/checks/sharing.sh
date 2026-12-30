# 网页检查：设置「给其他 AI 用」（本地模型共享第 03 张；browserCheck.sh 拼进来跑，自己开页，用 open_settings_page 装的 $T）。
# 「收藏、知识库和提示词」（知识库第 07 张，假后台 fakeReading.ts）：「允许其他 AI 查阅」打开后，多出「允许其他 AI 存入」（另一个开关，默认也关）和能复制的接入说明。
# 「本地模型」：默认关着只有一个开关；打开后多出接口地址、添加程序；添程序起名字、↩ 等于点「添加」，添好了同一个窗口列出接口地址、密钥和每个能用的模型
# （前面写它是干什么的），「全部复制」一次复制这几样；程序一行写用过没有、「复制接入信息」问后台要了密钥再一次复制地址、密钥、模型名，
# 「管理」里「查看接入信息」打开同一屏、删除先问一句；端口被占红字；后台没开点不了。
# 假后台在 fakeSharing.ts。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_settings_page
S=window.__fakeShell.local.sharing
# 语义搜索下好、开着：别的程序才有模型能用
ab eval "Object.assign(window.__fakeShell.local.models.semantic, { state: 'ready', on: true })" >/dev/null
ab eval "window.__share = (() => {
  const \$ = (s, r = document) => r.querySelector(s), \$\$ = (s, r = document) => [...r.querySelectorAll(s)];
  const group = () => \$('.settings [data-group=\"本地模型\"]');
  const rows = () => \$\$('[data-row]', group()).map((r) => r.dataset.row);
  const row = (name) => \$('[data-row=\"' + name + '\"]', group());
  const desc = (name) => \$('.set-desc', row(name))?.textContent ?? null;
  const toggle = () => \$('[role=switch]', row('共享'));
  const add = () => \$('.set-add', group());
  const program = (name) => \$\$('[data-row^=\"程序 \"]', group()).find((r) => \$('.set-label', r).textContent === name);
  const programs = () => \$\$('[data-row^=\"程序 \"] .set-label', group()).map((l) => l.textContent);
  const sheet = () => \$('.sheet:not([data-leaving])');
  const title = () => \$('.sheet:not([data-leaving]) .sheet-title')?.textContent ?? null;
  const fills = () => \$\$('.share-fill-row', sheet()).map((r) => [\$('dt', r).textContent, \$('dd', r).textContent]);
  const fill = (label) => \$('[data-fill=\"' + label + '\"]', sheet());
  const button = (text, root = document) => \$\$('.button', root).find((b) => b.textContent === text);
  const copies = () => window.__fakeShell.sent.filter((m) => m.type === 'copy').map((m) => m.text);
  const access = (key, models) => ['himind 本地模型（用法与 OpenAI 接口相同）', '接口地址：http://127.0.0.1:17862/v1', '密钥：' + key, ...models].join('\\n');
  const menu = () => \$\$('.menu:not([data-leaving]) .menu-item');
  const changes = () => window.__fakeShell.sent.filter((m) => m.type === 'request' && m.path === '/v1/local/sharing/change').map((m) => JSON.parse(m.body));
  const dialog = () => \$('.confirm-backdrop:not([data-leaving]) .confirm');
  const toast = () => [...document.querySelectorAll('.toast-message')].map((t) => t.textContent).at(-1) ?? '';
  return { \$, \$\$, group, rows, row, desc, toggle, add, program, programs, sheet, title, fills, fill, button, copies, access, menu, changes, dialog, toast };
})()" >/dev/null
H=window.__share
ab eval "$T.\$('[data-foot=settings]').click()" >/dev/null
ab eval "$T.tab('给其他 AI 用').click()" >/dev/null

# —— 收藏、知识库和提示词（知识库第 07 张）：第一组，默认关着
ab eval "window.__read = (() => {
  const group = () => document.querySelector('.settings [data-group=\"收藏、知识库和提示词\"]');
  const row = (name) => group()?.querySelector('[data-row=\"' + name + '\"]');
  const rows = () => [...group().querySelectorAll('[data-row]')].map((one) => one.dataset.row).join();
  const desc = (name) => row(name)?.querySelector('.set-desc')?.textContent ?? null;
  const toggle = () => row('查阅')?.querySelector('[role=switch]');
  const save = () => row('存入')?.querySelector('[role=switch]');
  const copy = () => row('接入说明')?.querySelector('button');
  const sent = (path) => window.__fakeShell.sent.filter((one) => one.path === path);
  return { group, row, rows, desc, toggle, save, copy, sent };
})()" >/dev/null
Q=window.__read
G=window.__fakeShell.local.reading
expect "「收藏、知识库和提示词」是第一组，默认关着，只有一个开关，说关了会怎样（防：没点过头就给看了）" \
  "$T.\$\$('.settings [data-group]').indexOf($Q.group()) === 0 && $Q.rows() === '查阅' && $Q.toggle().getAttribute('aria-checked') === 'false' && \
  $Q.desc('查阅') === '关闭时，其他 AI 无法查阅任何内容'"
ab eval "$Q.toggle().click()" >/dev/null
expect "打开：发给后台 on，多出「存入」和「接入说明」，说只能看不能改" \
  "$Q.sent('/v1/reading/change').at(-1)?.body === JSON.stringify({ on: true }) && $Q.rows() === '查阅,存入,接入说明' && $Q.desc('查阅') === '可以搜索和阅读，不能修改或删除'"
check "「允许其他 AI 存入」默认关着，说关了会怎样（防：答应给看，就连存也一起放开了）" \
  "$Q.save().getAttribute('aria-checked') === 'false' && $Q.desc('存入') === '关闭时，其他 AI 只能查阅，不能存入内容'"
ab eval "$Q.save().click()" >/dev/null
expect "打开存入：只改这一样，说能存什么（防：把查阅一起改了）" \
  "$Q.sent('/v1/reading/change').at(-1)?.body === JSON.stringify({ saving: true }) && $Q.save().getAttribute('aria-checked') === 'true' && \
  $Q.toggle().getAttribute('aria-checked') === 'true' && $Q.desc('存入') === '可以存入网址和文档、拆进知识库、向主题页补充说法；新开对话后生效'"
check "没点「复制」前没问后台要说明，页上也不露出密钥（防：截图、路过的人看见）" "$Q.sent('/v1/reading/guide').length === 0 && !$Q.group().textContent.includes('hm-')"
ab eval "$Q.copy().click()" >/dev/null
expect "点「复制」：问后台要了说明，剪贴板里就是那一段，提示已复制" "$H.copies().at(-1) === $G.guide && $H.toast() === '已复制接入说明'"
ab eval "$G.error = '端口 17862 被别的程序占着'; $Q.toggle().click()" >/dev/null
expect "关掉：「存入」和接入说明收起来（检查自己的准备：关上了）" "$Q.rows() === '查阅' && $G.on === false && !$Q.toggle().disabled"
ab eval "$Q.toggle().click()" >/dev/null
expect "端口被占：开关下面红字（防：开着却连不上，没人知道为什么）" \
  "$Q.desc('查阅') === '服务端口已被其他程序占用，暂时无法连接' && getComputedStyle($Q.row('查阅').querySelector('[data-tone=error]')).color === $T.color('--c-danger-text')"
ab eval "window.__fakeShell.setOnline(false)" >/dev/null
expect "后台没开：两个开关、复制都点不了，样子照上次的画" "$Q.toggle().disabled && $Q.save().disabled && $Q.copy().disabled && $Q.rows() === '查阅,存入,接入说明'"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
expect "后台回来了又能点" "!$Q.toggle().disabled && !$Q.copy().disabled"
ab eval "$G.error = null" >/dev/null

# —— 本地模型：默认关着
expect "「给其他 AI 用」页第二组是「本地模型」，关着只有一个开关（防：一进来就把地址、密钥摆出来）" \
  "!!$H.group() && $T.\$\$('.settings [data-group]').indexOf($H.group()) === 1 && $T.\$\$('.settings [data-group]').length === 2 && \
  JSON.stringify($H.rows()) === JSON.stringify(['共享']) && $H.toggle()?.getAttribute('aria-checked') === 'false'"
check "关着时说关了会怎样" "$H.desc('共享') === '关闭时，其他程序无法使用本地模型'"

# —— 打开
ab eval "$H.toggle().click()" >/dev/null
expect "打开：发给后台 on、多出接口地址和「添加程序」（防：开关拨了、后台没收到）" \
  "JSON.stringify($H.changes().at(-1)) === JSON.stringify({ on: true }) && JSON.stringify($H.rows()) === JSON.stringify(['共享', '接口地址']) && !!$H.add()"
check "开着写现在能用哪些模型" "$H.desc('共享') === '可用模型：Qwen3-VL-Embedding-2B'"
check "接口地址用等宽字写全（防：被截短、复制前看不全）" \
  "(() => { const mono = $H.\$('.set-mono', $H.row('接口地址')); return mono?.textContent === 'http://127.0.0.1:17862/v1' && \
  getComputedStyle(mono).fontFamily === getComputedStyle(document.body).getPropertyValue('--font-mono').trim(); })()"
ab eval "$H.button('复制地址', $H.row('接口地址')).click()" >/dev/null
expect "「复制地址」复制的就是这个地址，提示已复制" "$H.copies().at(-1) === 'http://127.0.0.1:17862/v1' && $H.toast() === '已复制接口地址'"

# —— 添加程序：起名字，↩ 等于点「添加」；添好了列要填的几样
ab eval "$S.extraModels = [{ name: 'Qwen3-ASR-1.7B-8bit', kind: 'transcription' }]" >/dev/null
ab eval "$H.add().click()" >/dev/null
expect "点「添加程序」：弹窗口只问名称，没写名字时「添加」点不了" \
  "$H.title() === '添加程序' && !!$H.\$('[data-field=name] input', $H.sheet()) && $H.button('添加', $H.sheet())?.disabled === true"
# 名字前后带空格，看存进去的去没去掉
ab eval "(() => { const i = $H.\$('[data-field=name] input'); \
  Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(i, '  记忆系统 '); \
  i.dispatchEvent(new Event('input', { bubbles: true })); i.focus(); })()" >/dev/null
ab press Enter >/dev/null
expect "↩：发给后台去掉前后空格的名字，窗口换成「已添加「记忆系统」」（防：名字前后带空格存进去）" \
  "JSON.stringify($H.changes().at(-1)) === JSON.stringify({ add: '记忆系统' }) && $H.title() === '已添加「记忆系统」'"
check "列出接口地址、密钥、每个能用的模型，模型前面写它是干什么的（防：只列一个模型，或者看不出哪个名字填哪一栏）" \
  "(() => { const key = $S.programs.at(-1).key; \
  const want = [['接口地址', 'http://127.0.0.1:17862/v1'], ['密钥', key], ['向量模型', 'Qwen3-VL-Embedding-2B'], ['语音识别模型', 'Qwen3-ASR-1.7B-8bit']]; \
  return JSON.stringify($H.fills()) === JSON.stringify(want) && key.startsWith('hm-'); })()"
check "几样的值左边对齐（防：标签长短不一，值跟着错开）" \
  "new Set($H.\$\$('.share-fill-row code', $H.sheet()).map((c) => Math.round(c.getBoundingClientRect().left))).size === 1"
ab eval "$H.\$('[aria-label=\"复制密钥\"]', $H.fill('密钥')).click()" >/dev/null
expect "复制密钥：复制的是这个程序的密钥，提示写哪个程序的" "$H.copies().at(-1) === $S.programs.at(-1).key && $H.toast() === '已复制「记忆系统」的密钥'"
ab eval "$H.\$('[aria-label=\"复制语音识别模型\"]', $H.fill('语音识别模型')).click()" >/dev/null
expect "复制模型名：复制的是那个模型的名字" "$H.copies().at(-1) === 'Qwen3-ASR-1.7B-8bit' && $H.toast() === '已复制语音识别模型'"
ab eval "$H.button('全部复制', $H.sheet()).click()" >/dev/null
expect "「全部复制」一次复制地址、密钥、两个模型，一样一行、前面写是什么（防：只复制密钥，对方还得再要地址和模型名）" \
  "$H.copies().at(-1) === $H.access($S.programs.at(-1).key, ['向量模型：Qwen3-VL-Embedding-2B', '语音识别模型：Qwen3-ASR-1.7B-8bit']) && \
  $H.toast() === '已复制「记忆系统」的接入信息'"
check "「全部复制」在左、「完成」在右（防：主按钮换了位置）" \
  "JSON.stringify($H.\$\$('.sheet-foot .button', $H.sheet()).map((b) => b.textContent)) === JSON.stringify(['全部复制', '完成'])"
ab eval "$H.button('完成', $H.sheet()).click()" >/dev/null
expect "点「完成」关上，列表里多了记忆系统、写尚未使用" \
  "$H.title() === null && JSON.stringify($H.programs()) === JSON.stringify(['记忆系统']) && $H.\$('.set-desc', $H.program('记忆系统')).textContent === '尚未使用'"
check "列表里不露出密钥（防：截图、路过的人看见）" "!$H.group().textContent.includes($S.programs[0].key)"

# —— 程序那一行：用过的写几次；复制密钥问后台要；删除先问
# 记忆系统刚才用过、今天用了 1280 次（照后台的写法：「2026-12-04 21:05」）
ab eval "(() => { const d = new Date(), p = (n) => String(n).padStart(2, '0'); \
  const now = d.getFullYear() + '-' + p(d.getMonth() + 1) + '-' + p(d.getDate()) + ' ' + p(d.getHours()) + ':' + p(d.getMinutes()); \
  Object.assign($S.programs[0], { lastUsed: now, today: { requests: 1280, texts: 0, seconds: 0 } }); })()" >/dev/null
ab eval "$H.toggle().click()" >/dev/null
expect "关掉：程序收起来，只剩开关（防：关了还摆着程序，像还能用）" "JSON.stringify($H.rows()) === JSON.stringify(['共享']) && $S.on === false"
ab eval "$H.toggle().click()" >/dev/null
expect "再打开：程序还在，今天用了 1,280 次（防：关一回把程序和密钥丢了）" \
  "/^今天 1,280 次 · 最近 \\d{1,2}:\\d\\d\$/.test($H.\$('.set-desc', $H.program('记忆系统'))?.textContent ?? '')"
ab eval "$H.button('复制接入信息', $H.program('记忆系统')).click()" >/dev/null
expect "「复制接入信息」问后台要了密钥，一次复制地址、密钥、模型名（防：网页把密钥存在页面里；只复制密钥）" \
  "window.__fakeShell.sent.some((m) => m.path === '/v1/local/sharing/key') && \
  $H.copies().at(-1) === $H.access($S.programs[0].key, ['向量模型：Qwen3-VL-Embedding-2B', '语音识别模型：Qwen3-ASR-1.7B-8bit']) && \
  $H.toast() === '已复制「记忆系统」的接入信息'"
ab eval "$H.\$('[aria-label^=\"管理\"]', $H.program('记忆系统')).click()" >/dev/null
expect "「管理」里是查看接入信息、删除" "$H.menu().map((i) => i.textContent).join() === '查看接入信息,删除'"
ab eval "$H.menu()[0].click()" >/dev/null
expect "查看接入信息：打开和添好时同一屏，逐项列出、能逐项复制（防：只有单个输入框的软件没处一样一样复制）" \
  "$H.title() === '接入信息' && $H.\$('.set-sheet-lead', $H.sheet()).textContent.startsWith('在「记忆系统」的设置中') && \
  JSON.stringify($H.fills().map((f) => f[0])) === JSON.stringify(['接口地址', '密钥', '向量模型', '语音识别模型']) && $H.fills()[1][1] === $S.programs[0].key"
ab eval "$H.button('完成', $H.sheet()).click()" >/dev/null
expect "点「完成」关上" "$H.title() === null"
ab eval "$H.\$('[aria-label^=\"管理\"]', $H.program('记忆系统')).click()" >/dev/null
expect "「管理」又开了（检查自己的准备）" "$H.menu().length === 2"
ab eval "$H.menu()[1].click()" >/dev/null
expect "删除先问一句，说删了以后那个程序用不了" "!!$H.dialog() && $H.dialog().textContent.includes('删除「记忆系统」？') && $H.dialog().textContent.includes('将无法再使用本地模型')"
ab eval "$H.dialog().querySelector('[data-answer=\"no\"]').click()" >/dev/null
expect "点取消：还在（防：取消也删了）" "JSON.stringify($H.programs()) === JSON.stringify(['记忆系统']) && !$H.changes().some((c) => c.remove)"
ab eval "$H.\$('[aria-label^=\"管理\"]', $H.program('记忆系统')).click()" >/dev/null
expect "「管理」又开了" "$H.menu().length === 2"
ab eval "$H.menu()[1].click()" >/dev/null
expect "又问了" "!!$H.dialog()"
ab eval "$H.dialog().querySelector('[data-answer=\"yes\"]').click()" >/dev/null
expect "删除：发给后台那个程序的编号，列表里没了，提示已删除" \
  "$H.changes().at(-1)?.remove === 'p3' && $H.programs().length === 0 && $H.toast() === '已删除「记忆系统」'"

# —— 一个模型都没有、端口被占、后台没开
# 后台的样子变了，拨一下开关（关、开）让网页再要一回
ab eval "$S.extraModels = []; window.__fakeShell.local.models.semantic.on = false; $H.toggle().click()" >/dev/null
expect "关上了（检查自己的准备）" "$H.toggle().getAttribute('aria-checked') === 'false' && !$H.toggle().disabled"
ab eval "$H.toggle().click()" >/dev/null
expect "一个能用的模型都没有：叫先去开上面的模型" "$H.desc('共享') === '暂无可用的模型，请先下载并开启上方的模型'"
ab eval "$S.error = '端口 17862 被别的程序占着'; $H.toggle().click()" >/dev/null
expect "又关上了（检查自己的准备）" "$H.toggle().getAttribute('aria-checked') === 'false' && !$H.toggle().disabled"
ab eval "$H.toggle().click()" >/dev/null
expect "端口被占：开关下面红字说哪个端口（防：开着却连不上，没人知道为什么）" \
  "$H.desc('共享') === '端口 17862 已被其他程序占用，暂时无法连接' && getComputedStyle($H.\$('[data-tone=error]', $H.row('共享'))).color === $T.color('--c-danger-text')"
ab eval "window.__fakeShell.setOnline(false)" >/dev/null
expect "后台没开：开关、复制、添加都点不了，样子照上次的画（防：点了没反应、也不说为什么）" \
  "$H.toggle().disabled && $H.button('复制地址', $H.row('接口地址')).disabled && $H.add().disabled && JSON.stringify($H.rows()) === JSON.stringify(['共享', '接口地址'])"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
expect "后台回来了又能点" "!$H.toggle().disabled && !$H.add().disabled"
ab eval "$S.error = null" >/dev/null
no_page_errors "设置「给其他 AI 用」"
