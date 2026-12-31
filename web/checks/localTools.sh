# 网页检查：设置「模型」里的本机 AI 工具（browserCheck.sh 拼进来跑，自己开页；本机 AI 工具第 03、07、10 张，照用户 2026-12-04 看定的第三版小样）。
# 两页各管各的：「AI 功能」的功能分配选用哪个（下拉框分两段），选的是本机 AI 工具，同一行再选用它的哪个模型（模型跟着功能走，各功能各选各的）；
# 本机 AI 工具那一组只看接没接通（状态标记、一直在的「测试」，不选模型）；找不到了、一个都没找到、重新查找、后台没开。每个 ✓ 后面写着它防什么问题。
A=window.__ai
ab set viewport 1440 900 >/dev/null
open_settings_page
ab eval "$(cat $here/aiModelsHelpers.js)" >/dev/null
# 小工具：本机工具那一行、最后一行「重新查找」、一个功能那一行的下拉框、菜单里的小标题和选项
ab eval "window.__lt = (() => {
  const \$ = (s, r = document) => r.querySelector(s), \$\$ = (s, r = document) => [...r.querySelectorAll(s)];
  const tool = (id) => \$('.settings [data-local=\"' + id + '\"]');
  const find = () => \$('.settings [data-row=\"重新查找\"]');
  // 一行里的下拉框：选用哪个、它的哪个模型；思考深度那个（框里写着「思考深度」）另取
  const row = (feature) => \$\$('.select', \$('.settings [data-row=\"' + feature + '\"]'));
  const picks = (feature) => row(feature).filter((s) => !\$('.select-prefix', s)), depth = (feature) => row(feature).find((s) => \$('.select-prefix', s));
  const menu = () => \$('.menu:not([data-leaving])');
  const heads = () => \$\$('.menu-head', menu()).map((h) => h.textContent);
  const items = () => \$\$('.menu-item', menu()).map((i) => i.querySelector('.menu-name')?.textContent ?? i.textContent);
  const checked = () => \$\$('.menu-item', menu()).find((i) => i.getAttribute('aria-checked') === 'true')?.querySelector('.menu-name')?.textContent;
  const used = () => window.__fakeShell.ai.asked.filter((one) => one.path === '/v1/ai/uses').map((one) => one.body);
  const finds = () => window.__fakeShell.ai.asked.filter((one) => one.path === '/v1/ai/local/find').map((one) => one.body);
  const desc = (el) => \$('.set-desc', el)?.textContent;
  const left = (el) => Math.round(el.getBoundingClientRect().left), right = (el) => Math.round(el.getBoundingClientRect().right);
  return { tool, find, picks, depth, menu, heads, items, checked, used, finds, desc, left, right };
})()" >/dev/null
L=window.__lt
# 一上来：Claude Code 能用（名单 fable、opus、sonnet、haiku），Antigravity 装了没登录；接口模型照假外框原样三个，翻译用 Gemini 轻量
ab eval "(() => {
  const local = window.__fakeShell.ai.local;
  const claude = { id: 'claude', name: 'Claude Code', state: 'ready', note: '用你的 Claude 订阅', version: '2.1.336', path: '/x/claude',
    models: ['fable', 'opus', 'sonnet', 'haiku'].map((id) => ({ id, name: id })) };
  window.__claude = claude;
  local.tools = [claude, { id: 'agy', name: 'Antigravity', state: 'not_logged_in', note: '还没登录：在终端里运行 agy 登录', version: '1.5.23', path: '/x/agy', models: [] }];
  local.looked = ['后台的程序搜索路径：/usr/bin、/bin', '登录 shell 的路径：/opt/homebrew/bin'];
})()" >/dev/null
enter_settings '模型'
expect "打开设置「模型」：依次是本机 AI 工具、接口模型、决策模型、图片生成模型、向量模型、本地模型，哪个功能用哪个不在这一页（防：本机工具和接口模型混在一个列表里，看不出哪个怎么来的）" \
  "JSON.stringify($T.\$\$('.settings [data-group]').map((g) => g.dataset.group)) === JSON.stringify(['本机 AI 工具', '接口模型', '决策模型', '图片生成模型', '向量模型', '本地模型'])"
expect "打开这一页就快找一遍（防：装好了还得自己去点才出来）" "JSON.stringify($L.finds()[0]) === JSON.stringify({ deep: false })"
expect "找完：最后一行写「没看到你装的工具？」，说怎么加、支持哪几个" \
  "$L.find().querySelector('.set-label').textContent === '没看到你装的工具？' && $L.desc($L.find()) === '在终端里装好并登录后，点「重新查找」。目前支持 Claude Code、Antigravity'"

# —— 本机 AI 工具那一组：只看接没接通
check "能用的：绿勾，下面写用的什么订阅、还没分功能" "!!$L.tool('claude').querySelector('.status-mark[data-state=done]') && $L.desc($L.tool('claude')) === '用你的 Claude 订阅 · 未分配功能'"
check "工具那一行不选模型：没有下拉框（防：模型挂在工具上，翻译、校对没法各选各的）" "!$L.tool('claude').querySelector('.select') && !$L.tool('agy').querySelector('.select')"
expect "能用的那一行「测试」一直在，不用悬停（这一组就是看接没接通的）" "$A.opacity($L.tool('claude').querySelector('.set-test')) === 1"
check "装了没登录的：黄点，写原因和怎么办，没有「测试」" \
  "!!$L.tool('agy').querySelector('.status-mark[data-state=attention]') && $L.desc($L.tool('agy')) === '还没登录：在终端里运行 agy 登录' && \
  !$L.tool('agy').querySelector('.set-test')"
check "有状态标记的行，名字往右让出标记那一格，几行的名字对齐（防：差一两个像素）" \
  "$L.left($L.tool('claude').querySelector('.set-label')) - $L.left($L.find().querySelector('.set-label')) === $T.px('--status-ring') + $T.px('--sp-12') && \
  $L.left($L.tool('agy').querySelector('.set-label')) === $L.left($L.tool('claude').querySelector('.set-label'))"
expect "ChatGPT 排在这一组最前面，再是找到的工具，最后是「重新查找」；名字和工具的对齐（2026-12-04 用户定放进这一组）" \
  "(() => { const rows = $T.\$\$('.settings [data-group=\"本机 AI 工具\"] .set-row').map((r) => r.dataset.account ?? r.dataset.local ?? r.dataset.row); \
  const gpt = $T.\$('.settings [data-account=\"chatgpt\"] .set-label'); \
  return JSON.stringify(rows) === JSON.stringify(['chatgpt', 'claude', 'agy', '重新查找']) && \
  $L.left(gpt) === $L.left($L.tool('claude').querySelector('.set-label')); })()"
ab eval "$L.tool('claude').querySelector('.set-test').click()" >/dev/null
expect "点「测试」：只送工具的编号，通了写多快（防：测试拿某个功能选的模型去问，测的不是接没接通）" \
  "$L.tool('claude').querySelector('.set-test').textContent === '连接正常 · 3.4 秒' && JSON.stringify($A.posted('/v1/ai/test').at(-1)) === \
  JSON.stringify({ url: '', model: '', id: 'claude' })"

# —— 功能分配：先选用哪个，选了本机工具再选它的哪个模型
to_tab 'AI 功能'
expect "翻译分给接口模型：只有一个框（接口模型的模型是添加时填好的）" "$L.picks('翻译').length === 1"
ab eval "$L.picks('翻译')[0].click()" >/dev/null
expect "点翻译的下拉：分两段，小标题本机 AI 工具、接口模型；没登录的不列（防：选上一个用不了的）" \
  "JSON.stringify($L.heads()) === JSON.stringify(['本机 AI 工具', '接口模型']) && JSON.stringify($L.items()) === \
  JSON.stringify(['不使用', 'Claude Code', 'Gemini 轻量', 'Claude 强', 'Freetoken 免费'])"
ab eval "$A.menuItem('Claude Code').click()" >/dev/null
expect "翻译选 Claude Code：后台记下了，模型先用默认；同一行多出第二个框写「默认模型」" \
  "$A.fake().uses.translate === 'claude' && $A.fake().toolModels.translate === undefined && JSON.stringify($L.used().at(-1)) === \
  JSON.stringify({ feature: 'translate', model: 'claude' }) && $L.picks('翻译').length === 2 && $L.picks('翻译')[1].textContent === '默认模型'"
check "三个框一样宽、定宽，最右边是思考深度，和下面几行的框对齐（防：框宽跟着字变，一列不齐）" \
  "[...$L.picks('翻译'), $L.depth('翻译')].every((s) => Math.round(s.getBoundingClientRect().width) === $T.px('--set-pick-w')) && \
  $L.left($L.depth('翻译')) > $L.right($L.picks('翻译')[1]) && $L.right($L.depth('翻译')) === $L.right($L.picks('校对')[0])"
ab eval "$L.picks('翻译')[1].click()" >/dev/null
expect "点第二个框：默认模型在最前，再是读到的名单，打勾的是默认模型" "JSON.stringify($L.items()) === JSON.stringify(['默认模型', 'fable', 'opus', 'sonnet', 'haiku']) && $L.checked() === '默认模型'"
ab eval "$A.menuItem('haiku').click()" >/dev/null
expect "选 haiku：后台记在翻译名下，送去的带着用哪个模型（防：选了不生效，问的时候还是默认）" \
  "$A.fake().toolModels.translate === 'haiku' && JSON.stringify($L.used().at(-1)) === \
  JSON.stringify({ feature: 'translate', model: 'claude', tool_model: 'haiku' }) && $L.picks('翻译')[1].textContent === 'haiku'"
ab eval "$L.picks('校对')[0].click()" >/dev/null
expect "点校对的下拉（检查自己的准备）" "!!$A.menuItem('Claude Code')"
ab eval "$A.menuItem('Claude Code').click()" >/dev/null
expect "校对也选 Claude Code：多出它自己的第二个框，写默认模型（不跟着翻译的 haiku）" \
  "$A.fake().uses.tidyTranscript === 'claude' && $L.picks('校对').length === 2 && $L.picks('校对')[1].textContent === '默认模型'"
ab eval "$L.picks('校对')[1].click()" >/dev/null
expect "点校对的第二个框（检查自己的准备）" "!!$A.menuItem('opus')"
ab eval "$A.menuItem('opus').click()" >/dev/null
expect "校对选 opus：翻译还是 haiku，各记各的（防：同一个工具分给几个功能，选的模型串了）" \
  "JSON.stringify($A.fake().toolModels) === JSON.stringify({ translate: 'haiku', tidyTranscript: 'opus' }) && $L.picks('翻译')[1].textContent === 'haiku' && \
  $L.picks('校对')[1].textContent === 'opus'"
# —— 思考深度（第 12 张，2026-12-25 用户要的）：选了渠道和模型以后，同一行再选想多深，各功能各选各的
check "没选模型的功能没有这个框（防：摆一个选了没用的框）" "!$L.depth('知识库拆解') && $L.depth('校对').textContent === '思考深度默认'"
ab eval "$L.depth('校对').click()" >/dev/null
expect "点校对的思考深度：默认在最前、写明是低，再从浅到深五档，打勾的是默认" \
  "JSON.stringify($L.items()) === JSON.stringify(['默认', '低', '中', '高', '超高', '最高']) && $L.checked() === '默认' && \
  $L.menu().querySelector('.menu-item').textContent === '默认低'"
ab eval "$A.menuItem('超高').click()" >/dev/null
expect "选超高：后台记在校对名下，选好的 opus 还在；翻译的不动（防：换思考深度把模型带回默认；几个功能串了）" \
  "JSON.stringify($A.fake().efforts) === JSON.stringify({ tidyTranscript: 'xhigh' }) && JSON.stringify($L.used().at(-1)) === \
  JSON.stringify({ feature: 'tidyTranscript', model: 'claude', tool_model: 'opus', effort: 'xhigh' }) && \
  $L.depth('校对').textContent === '思考深度超高' && $L.picks('校对')[1].textContent === 'opus' && $L.depth('翻译').textContent === '思考深度默认'"
ab eval "$L.picks('校对')[1].click()" >/dev/null
expect "再点校对的第二个框（检查自己的准备）" "!!$A.menuItem('sonnet')"
ab eval "$A.menuItem('sonnet').click()" >/dev/null
expect "只换模型：思考深度照旧是超高" "$L.picks('校对')[1].textContent === 'sonnet' && $A.fake().efforts.tidyTranscript === 'xhigh' && $L.depth('校对').textContent === '思考深度超高'"
ab eval "$L.picks('校对')[1].click()" >/dev/null
expect "第三次点校对的第二个框（检查自己的准备）" "!!$A.menuItem('opus')"
ab eval "$A.menuItem('opus').click()" >/dev/null
expect "换回 opus（检查自己的准备）" "$A.fake().toolModels.tidyTranscript === 'opus' && $L.picks('校对')[1].textContent === 'opus'"
ab eval "$L.depth('翻译').click()" >/dev/null
expect "点翻译的思考深度（检查自己的准备）" "!!$A.menuItem('高')"
ab eval "$A.menuItem('高').click()" >/dev/null
expect "翻译选高（检查自己的准备）" "$A.fake().efforts.translate === 'high' && $L.depth('翻译').textContent === '思考深度高'"
to_tab 模型
expect "「模型」里 Claude Code 那一行写用于翻译、校对，Gemini 轻量空出来" \
  "$L.tool('claude') && $L.desc($L.tool('claude')) === '用你的 Claude 订阅 · 用于翻译、校对' && $A.desc('Gemini 轻量') === 'OpenRouter · 未分配功能'"
to_tab 'AI 功能'
expect "再到「AI 功能」（检查自己的准备）" "$L.picks('翻译').length === 2"
ab eval "$L.picks('翻译')[0].click()" >/dev/null
expect "再点翻译的下拉（检查自己的准备）" "!!$A.menuItem('Gemini 轻量')"
ab eval "$A.menuItem('Gemini 轻量').click()" >/dev/null
expect "翻译改回 Gemini 轻量：第二个框没了，翻译选的 haiku、思考深度都清掉，校对的不动" \
  "$L.picks('翻译').length === 1 && $A.fake().efforts.translate === undefined && \
  $L.depth('翻译').textContent === '思考深度默认' && $A.fake().toolModels.translate === undefined && $A.fake().toolModels.tidyTranscript === 'opus'"
to_tab 模型
expect "「模型」里 Claude Code 那一行只写用于校对" "$L.tool('claude') && $L.desc($L.tool('claude')) === '用你的 Claude 订阅 · 用于校对'"

# —— 分给的工具找不到了：功能那一行红字说为什么，选的模型还记着
ab eval "window.__fakeShell.ai.local.tools = window.__fakeShell.ai.local.tools.filter((one) => one.id !== 'claude'); $T.tab('资料库').click()" >/dev/null
expect "换到资料库" "$T.title() === '资料库'"
ab eval "$T.tab('模型').click()" >/dev/null
expect "回到「模型」、找完：Claude Code 那一行黄点，写找不到了、用于校对，没有「测试」" \
  "!!$L.tool('claude')?.querySelector('.status-mark[data-state=attention]') && $L.desc($L.tool('claude')) === '找不到了，可能已卸载或移动 · 用于校对' && \
  !$L.tool('claude').querySelector('.set-test') && $L.find().querySelector('.set-label').textContent === '没看到你装的工具？'"
to_tab 'AI 功能'
expect "「AI 功能」里校对那一行红字说为什么，第二个框还写着 opus（防：卸掉一回，选的模型就悄悄丢了）" \
  "$T.row('校对') && $L.desc($T.row('校对')) === 'Claude Code 找不到了，可能已卸载或移动' && $T.row('校对').querySelector('.set-desc [data-tone=error]') !== null && \
  $L.picks('校对')[1].textContent === 'opus'"

# —— 一个都没找到：说怎么加，能复制找过哪里；重新查找
ab eval "(() => { const ai = window.__fakeShell.ai; ai.local.tools = []; ai.uses = { translate: 'm00000001' }; ai.toolModels = {}; })(); \
  $T.tab('资料库').click()" >/dev/null
expect "换到资料库（摆成一个都没有）" "$T.title() === '资料库'"
ab eval "$T.tab('模型').click()" >/dev/null
expect "一个都没找到：只剩最后一行，写没有找到、多一个「复制查找记录」" \
  "!$L.tool('claude') && $L.find().querySelector('.set-label').textContent === '没有找到本机的 AI 工具' && \
  [...$L.find().querySelectorAll('.button')].map((b) => b.textContent).join() === '复制查找记录,重新查找'"
ab eval "[...$L.find().querySelectorAll('.button')].find((b) => b.textContent === '复制查找记录').click()" >/dev/null
expect "点复制查找记录：找过的地方一行一个进了剪贴板（防：用户说不清 himind 找过哪里）" \
  "window.__fakeShell.sent.filter((one) => one.type === 'copy').at(-1)?.text === '后台的程序搜索路径：/usr/bin、/bin\\n登录 shell 的路径：/opt/homebrew/bin' && $A.last() === \
  '已复制查找记录'"
ab eval "(() => { const local = window.__fakeShell.ai.local; local.found = [window.__claude]; $pace.hold('localTools'); })(); \
  [...$L.find().querySelectorAll('.button')].find((b) => b.textContent === '重新查找').click()" >/dev/null
expect "点重新查找：深找一遍，最后一行写正在查找、按钮在忙" \
  "JSON.stringify($L.finds().at(-1)) === JSON.stringify({ deep: true }) && $L.find().querySelector('.set-label').textContent === '正在查找本机的 AI 工具' && \
  $L.find().querySelector('[aria-busy]')?.textContent === '重新查找'"
ab eval "$pace.release('localTools')" >/dev/null
expect "找完：装好的 Claude Code 出来了、能测试，最后一行回到「没看到你装的工具？」（防：找完了名单不刷新）" \
  "!!$L.tool('claude')?.querySelector('.set-test') && $L.find().querySelector('.set-label').textContent === '没看到你装的工具？'"

# —— 一个能用的都没有、还在找：「AI 功能」里先不说没有
ab eval "(() => { const ai = window.__fakeShell.ai; window.__models = ai.models; ai.models = []; ai.uses = {}; \
  Object.assign(ai.local, { tools: [], found: [window.__claude] }); $pace.hold('localTools'); })(); \
  $T.tab('资料库').click()" >/dev/null
expect "换到资料库（摆成头一次用）" "$T.title() === '资料库'"
to_tab 'AI 功能'
expect "还在找：每样功能写正在查找（防：头一次点「前往设置」，明明装着 Claude Code，却叫人去装）" \
  "$L.desc($T.row('知识库拆解')) === '正在查找本机的 AI 工具' && $L.picks('知识库拆解')[0].disabled"
ab eval "$pace.release('localTools')" >/dev/null
expect "找完：能选了" "$L.desc($T.row('知识库拆解')) === '未选择模型，无法拆解' && !$L.picks('知识库拆解')[0].disabled"
ab eval "window.__fakeShell.ai.models = window.__models" >/dev/null
to_tab 模型
expect "回到「模型」（检查自己的准备）" "!!$L.tool('claude')?.querySelector('.set-test')"

# —— Antigravity 的深浅写在模型名里：拆成模型和思考深度两个框，存的还是它原来的编号
ab eval "(() => { const ai = window.__fakeShell.ai; ai.uses = { translate: 'agy' }; ai.toolModels = {}; ai.efforts = {};
  ai.local.tools = [window.__claude, { id: 'agy', name: 'Antigravity', state: 'ready', note: '用你登录的 Google 账号', version: '1.5.23', path: '/x/agy',
    models: ['Low', 'Medium', 'High'].map((l) => ({ id: 'gemini-4-neon-' + l.toLowerCase(), name: 'Gemini 4 Neon (' + l + ')' })) }]; })(); \
  $T.tab('资料库').click()" >/dev/null
expect "换到资料库（摆成翻译用 Antigravity）" "$T.title() === '资料库'"
to_tab 'AI 功能'
expect "用默认模型时思考深度跟着它，点不开" "$L.picks('翻译')[1]?.textContent === '默认模型' && $L.depth('翻译').textContent === '思考深度默认' && $L.depth('翻译').disabled"
ab eval "$L.picks('翻译')[1].click()" >/dev/null
expect "点第二个框：同一个模型的三档只列一项（防：一个模型摆三遍，还要自己认英文的档）" "JSON.stringify($L.items()) === JSON.stringify(['默认模型', 'Gemini 4 Neon'])"
ab eval "$A.menuItem('Gemini 4 Neon').click()" >/dev/null
expect "选它：先用中间那一档" \
  "$A.fake().toolModels.translate === 'gemini-4-neon-medium' && $L.picks('翻译')[1].textContent === 'Gemini 4 Neon' && $L.depth('翻译').textContent === '思考深度中'"
ab eval "$L.depth('翻译').click()" >/dev/null
expect "点思考深度：三档从浅到深" "JSON.stringify($L.items()) === JSON.stringify(['低', '中', '高'])"
ab eval "$A.menuItem('高').click()" >/dev/null
expect "选高：换成它的那个编号，不另送思考深度（防：Antigravity 不收，存不上）" \
  "$A.fake().toolModels.translate === 'gemini-4-neon-high' && JSON.stringify($L.used().at(-1)) === \
  JSON.stringify({ feature: 'translate', model: 'agy', tool_model: 'gemini-4-neon-high' }) && $L.depth('翻译').textContent === '思考深度高'"

# —— 后台没开：都点不了
to_tab 模型
expect "回到「模型」（检查自己的准备）" "!!$L.tool('claude')?.querySelector('.set-test')"
ab eval "window.__fakeShell.setOnline(false)" >/dev/null
expect "后台没开：测试、重新查找都点不了" \
  "$L.tool('claude').querySelector('.set-test').disabled && [...$L.find().querySelectorAll('.button')].every((b) => b.disabled)"
to_tab 'AI 功能'
expect "「AI 功能」里功能的下拉也点不了" "$L.picks('翻译')[0]?.disabled"
to_tab 模型
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
expect "后台回来：又能点了" "$L.tool('claude')?.querySelector('.set-test').disabled === false"
no_page_errors "设置「模型」的本机 AI 工具"
