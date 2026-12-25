# 网页检查：设置「模型」里用 ChatGPT 订阅——本机 AI 工具一组最前面那一行（browserCheck.sh 拼进来跑，自己开页；本机 AI 工具第 05、11 张）。
# 登录（交给浏览器打开 OpenAI 的登录页、等着、登上了头一回弹说明，只弹一回）、功能分配里选 ChatGPT 和它的模型、
# 「使用 ChatGPT 订阅中的额度」（不带「管理用量」，2026-12-05 用户定）、测出额度用完了只说额度、登录失效、取消；那一行和 Claude Code 一样只有「测试」。每个 ✓ 后面写着它防什么问题。
A=window.__ai
ab set viewport 1440 900 >/dev/null
open_settings_page
ab eval "$(cat $here/aiModelsHelpers.js)" >/dev/null
# 小工具：ChatGPT 那一行、它的按钮、功能那一行的框、菜单里的小标题和选项、外框收到的「打开链接」
ab eval "window.__gpt = (() => {
  const \$ = (s, r = document) => r.querySelector(s), \$\$ = (s, r = document) => [...r.querySelectorAll(s)];
  const row = () => \$('.settings [data-account=\"chatgpt\"]');
  const look = () => row()?.dataset.look;
  const desc = () => \$('.set-desc', row())?.textContent;
  const buttons = () => \$\$('.set-end .button', row()).map((b) => b.textContent);
  const button = (text) => \$\$('.set-end .button', row()).find((b) => b.textContent === text);
  const feature = (name) => \$('.settings [data-row=\"' + name + '\"]');
  const picks = (name) => \$\$('.select', feature(name)).filter((s) => !\$('.select-prefix', s)); // 不算思考深度那个框
  const fdesc = (name) => \$('.set-desc', feature(name)).textContent;
  const menu = () => \$('.menu:not([data-leaving])');
  const heads = () => \$\$('.menu-head', menu()).map((h) => h.textContent);
  const items = () => \$\$('.menu-item', menu()).map((i) => i.querySelector('.menu-name')?.textContent ?? i.textContent);
  const opened = () => window.__fakeShell.sent.filter((m) => m.type === 'open').map((m) => m.url);
  const used = () => window.__fakeShell.ai.asked.filter((one) => one.path === '/v1/ai/uses').map((one) => one.body);
  const sheetTitle = () => \$('.sheet:not([data-leaving]) .sheet-title')?.textContent ?? null;
  return { row, look, desc, buttons, button, feature, picks, fdesc, menu, heads, items, opened, used, sheetTitle };
})()" >/dev/null
G=window.__gpt
enter_settings '模型'
expect "打开设置「模型」：ChatGPT 是「本机 AI 工具」一组的第一行（防：单出一组，或者混进接口模型里）" \
  "$G.row()?.closest('[data-group]')?.dataset.group === '本机 AI 工具' && $G.row() === $T.\$('.settings [data-group=\"本机 AI 工具\"] .set-row')"
expect "还没登录：ChatGPT 一行写用订阅里的额度，右边只有「使用 ChatGPT 登录」" \
  "$G.look() === 'out' && $G.desc() === '使用 ChatGPT 订阅（Plus、Pro 等）中的额度' && JSON.stringify($G.buttons()) === JSON.stringify(['使用 ChatGPT 登录'])"
check "登录按钮照 OpenAI 规定黑底白字、带 ChatGPT 标识（防：被普通的蓝色主按钮样式盖掉）" \
  "(() => { const b = $G.button('使用 ChatGPT 登录'), s = getComputedStyle(b); \
  return s.backgroundColor === $T.bg('--c-chatgpt') && s.color === $T.color('--c-on-chatgpt') && !!b.querySelector('.icon svg'); })()"
to_tab 'AI 功能'
expect "到「AI 功能」（检查自己的准备）" "$G.picks('翻译').length === 1"
ab eval "$G.picks('翻译')[0].click()" >/dev/null
expect "没登录时功能分配里没有 ChatGPT（防：选了用不了的）" "!!$G.menu() && !$G.items().includes('ChatGPT')"
ab press Escape >/dev/null
to_tab 模型
expect "回到「模型」（检查自己的准备）" "$G.look() === 'out'"

# —— 登录：交给浏览器打开 OpenAI 的登录页，等着；登上了头一回弹说明
# 后台回得比每秒问一回的还慢：检查里 0.1 秒问一回，这里 0.3 秒才回，登好了也要读得到（待定第 220 张）
ab eval "window.__fakeShell.wait = 300; $G.button('使用 ChatGPT 登录').click()" >/dev/null
expect "点登录：外框收到打开 OpenAI 登录页（防：只叫后台开始、浏览器里什么都没开）" "$G.opened().some((url) => url.startsWith('https://auth.openai.com/'))"
expect "登上了：绿勾那一行写账号和未分配功能，右边和 Claude Code 一样只有「测试」，没有「更多」「退出登录」（2026-12-05 用户定）" \
  "$G.look() === 'ready' && $G.desc() === 'someone@example.com · 未分配功能' && JSON.stringify($G.buttons()) === JSON.stringify(['测试']) && \
  !$T.\$('[aria-label=\"更多\"]', $G.row())"
expect "头一回登上弹「正在使用你的 ChatGPT 订阅」（照 OpenAI 的 UI/UX 建议）" "$G.sheetTitle() === '正在使用你的 ChatGPT 订阅'"
ab eval "window.__fakeShell.wait = 0" >/dev/null
check "说明框里只有「知道了」，话里不教人去哪管用量（防：又带回「管理用量」）" \
  "(() => { const sheet = document.querySelector('.sheet:not([data-leaving])'); \
  const foot = [...sheet.querySelectorAll('.sheet-foot .button')].map((b) => b.textContent); \
  return JSON.stringify(foot) === JSON.stringify(['知道了']) && !sheet.textContent.includes('管理'); })()"
ab eval "$A.button('知道了').click()" >/dev/null
expect "点「知道了」关上" "$G.sheetTitle() === null"

# —— 功能分配：选 ChatGPT、选它的模型
to_tab 'AI 功能'
expect "到「AI 功能」（检查自己的准备）" "$G.picks('翻译').length === 1"
ab eval "$G.picks('翻译')[0].click()" >/dev/null
expect "登上以后功能分配里「本机 AI 工具」那一段最前面是 ChatGPT" \
  "!!$G.menu() && $G.heads()[0] === '本机 AI 工具' && $G.items()[1] === 'ChatGPT'"
ab eval "$A.menuItem('ChatGPT').click()" >/dev/null
expect "选 ChatGPT：发给后台的是 chatgpt、模型用默认（防：带着上一个工具的模型）" \
  "JSON.stringify($G.used().at(-1)) === JSON.stringify({ feature: 'translate', model: 'chatgpt' })"
expect "翻译那一行多一个选模型的框，默认写出是哪个；下面只写用订阅额度（防：又带回「管理用量」）" \
  "$G.picks('翻译').length === 2 && $G.picks('翻译')[1].textContent.includes('默认（GPT-5.5）') && $G.fdesc('翻译') === '使用 ChatGPT 订阅中的额度' && \
  !$G.feature('翻译').querySelector('.button[data-variant=\"plain\"]')"
check "分给 ChatGPT 的那一行和别的功能一样高" \
  "$G.feature('翻译').getBoundingClientRect().height === $G.feature('校对').getBoundingClientRect().height"
ab eval "$G.picks('翻译')[1].click()" >/dev/null
expect "模型的框列出这个账号能用的" "!!$G.menu() && JSON.stringify($G.items()) === JSON.stringify(['默认（GPT-5.5）', 'GPT-5.5', 'GPT-5.5 mini', 'GPT-5.5 Codex'])"
ab eval "$A.menuItem('GPT-5.5 mini').click()" >/dev/null
expect "选 GPT-5.5 mini：跟着翻译记下（模型跟着功能走）" \
  "JSON.stringify($G.used().at(-1)) === JSON.stringify({ feature: 'translate', model: 'chatgpt', tool_model: 'gpt-5.5-mini' }) && \
  $G.picks('翻译')[1].textContent.includes('GPT-5.5 mini')"
to_tab 模型
expect "「模型」里 ChatGPT 一行写用于翻译" "$G.desc() === 'someone@example.com · 用于翻译'"

# —— 测试：额度用完了，只说额度，不多出按钮
ab eval "window.__fakeShell.ai.chatgpt.limit = true; $G.button('测试').click()" >/dev/null
expect "测出额度用完了：只说额度、不说连接失败，右边还是只有「测试」（防：又冒出「管理用量」）" \
  "$G.desc() === '订阅的额度用完了，或者问得太频繁（429）' && JSON.stringify($G.buttons()) === JSON.stringify(['测试'])"
check "那一行没被挤成两行（防：原因太长，按钮掉到下一行）" \
  "(() => { const r = $G.row().getBoundingClientRect(), b = $G.button('测试').getBoundingClientRect(); \
  return b.bottom <= r.bottom && b.top - r.top < r.height / 2; })()"
check "整页没有一处去 ChatGPT 用量页（防：哪里又打开了 chatgpt.com/settings/usage）" "!$G.opened().some((url) => url.includes('/settings/usage'))"

# —— 登录没了（在 ChatGPT 那边退出、登录失效）：再进这一页，分给它的功能说去「本机 AI 工具」里登录，选模型的框收起来
# 网页里没有退出的按钮，假后台直接改成没登录，切到别的页再切回来重读
signed_out="Object.assign(window.__fakeShell.ai.chatgpt, { signedIn: false, planOff: false, problem: null, models: [] }); $T.tab('外观').click(); true"
ab eval "$signed_out" >/dev/null
ab eval "$T.tab('模型').click()" >/dev/null
expect "登录没了：那一行回到没登录，右边是「使用 ChatGPT 登录」" "$G.look() === 'out' && JSON.stringify($G.buttons()) === JSON.stringify(['使用 ChatGPT 登录'])"
to_tab 'AI 功能'
expect "翻译那一行红字说去「本机 AI 工具」里登录，选模型的框收起来（防：框里露出模型的原始代号）" \
  "$G.picks('翻译').length === 1 && $G.fdesc('翻译') === 'ChatGPT 未登录，请在「本机 AI 工具」中登录'"

# —— 再登一回：说明不再弹，只提示已登录
to_tab 模型
expect "回到「模型」（检查自己的准备）" "$G.look() === 'out'"
ab eval "$G.button('使用 ChatGPT 登录').click()" >/dev/null
expect "再登上：不再弹说明，提示已登录哪个账号（防：每回登录都弹一遍）" \
  "$G.look() === 'ready' && $A.last() === '已登录 ChatGPT（someone@example.com）' && $G.sheetTitle() === null"
to_tab 'AI 功能'
expect "登回来翻译照旧用 GPT-5.5 mini（防：退出一回，选过的模型丢了）" "$G.picks('翻译').length === 2 && $G.picks('翻译')[1].textContent.includes('GPT-5.5 mini')"

# —— 取消：一直等着时点取消，回到没登录
ab eval "$signed_out" >/dev/null
ab eval "$T.tab('模型').click()" >/dev/null
expect "又没登录了" "$G.look() === 'out'"
ab eval "$pace.hold('chatgpt'); $G.button('使用 ChatGPT 登录').click()" >/dev/null
expect "一直等着：右边是「重新打开登录页」「取消」" "$G.look() === 'waiting' && JSON.stringify($G.buttons()) === JSON.stringify(['重新打开登录页', '取消'])"
ab eval "$G.button('重新打开登录页').click()" >/dev/null
expect "重新打开登录页：再开同一个页（防：重新开始一回，浏览器里先开的那页作废）" \
  "(() => { const urls = $G.opened().filter((u) => u.startsWith('https://auth.openai.com/')); return urls.length >= 2 && urls.at(-1) === urls.at(-2); })()"
ab eval "$G.button('取消').click()" >/dev/null
expect "取消：回到没登录" "$G.look() === 'out' && JSON.stringify($G.buttons()) === JSON.stringify(['使用 ChatGPT 登录'])"
no_page_errors "设置「模型」里的 ChatGPT 订阅"
