# 网页检查：设置「模型」里的接口模型和「AI 功能」里的功能分配（browserCheck.sh 拼进来跑，第 1 段第 22 张工单；用 lib/settingsPage.zsh 的 open_settings_page 开页、它装的 $T）。
# 新原型的「AI模型一行写什么」改写过来：接口模型一行只写平台和用在哪，名字和「添加接口模型」对齐，换了分配跟着变，代号和地址在编辑窗口里。
# 本机 AI 工具那一组、功能分配里选本机工具的模型在 localTools.sh。
# 还有：添加（测试、名称空着用模型名、第一个模型外文翻译直接用它、密钥只往后台送）、编辑（密钥留空不动）、复制一份、删除先问一句、
# 测试通了写多快、不通在这一行下面说原因、存不上不关窗口、↩ 存、Esc 关、后台没开点不了。每个 ✓ 后面写着它防什么问题。
A=window.__ai
ab set viewport 1440 900 >/dev/null
open_settings_page
ab eval "$(cat $here/aiModelsHelpers.js)" >/dev/null
enter_settings '模型'
expect "打开设置的「模型」：三个接口模型都在" "$T.title() === '模型' && !!$T.\$('.settings[data-tab=\"模型\"]') && $A.rows().length === 3"

# —— 一行写什么（新原型的检查）
check "模型那一组不写模型代号和接口地址（那是配置，收在编辑窗口里）" "!$A.rows().some((r) => /openrouter\\.ai|claude-opus|google\\//.test(r.textContent))"
check "每行下面写平台和用在哪" "JSON.stringify($A.descs()) === JSON.stringify(['OpenRouter · 用于翻译', 'Anthropic · 未分配功能', '本机服务 · 未分配功能'])"
check "每行前面不放图标块，名字打头（待定第 35 张：设置里不放方块图标）" "$A.rows().every((r) => r.firstElementChild.classList.contains('set-text'))"
check "「添加接口模型」前面不放加号" "!$A.\$('.icon', $A.add()) && $A.add().textContent.trim() === '添加接口模型'"
check "「添加接口模型」的字和上面的名字对齐" "Math.abs($A.textLeft($A.add()) - Math.round($A.box($A.\$('.set-label', $A.rows()[0])).left)) <= 1"
to_tab 'AI 功能'
expect "到「AI 功能」：有功能分配一组（检查自己的准备）" "$T.title() === 'AI 功能' && !!$A.pick()"
check "功能分配的下拉是定宽的（以后多几样功能，右边一列整齐）" "Math.round($A.box($A.pick()).width) === $T.px('--set-pick-w')"
ab eval "$A.pick().click()" >/dev/null
expect "点外文翻译的下拉：列出「不使用」和三个模型，打勾的是现在用的" "(() => { const items = $A.\$\$('.menu:not([data-leaving]) .menu-item'); return items.map((i) => i.querySelector('.menu-name')?.textContent ?? i.textContent).join() === '不使用,Gemini 轻量,Claude 强,Freetoken 免费' && items[1].getAttribute('aria-checked') === 'true'; })()"
ab eval "$A.menuItem('Claude 强').click()" >/dev/null
expect "换成 Claude 强：后台记下了" "$A.fake().uses.translate === 'm00000002' && $A.pick().textContent.includes('Claude 强')"
# 整理视频文字（视频转文字第 05 张）：功能分配多一项，和外文翻译并列
# 翻译选了模型，下面多一行「保存后自动翻译」；识别图片文字没选过就是 Mac 自带的，下面多一行「保存后自动识别图片文字」
check "功能分配十三样，先后照这里写的；校对还没选时写转好的只留原文（防：分不了整理用的模型）" \
  "JSON.stringify($T.\$\$('.settings [data-group=\"功能分配\"] .set-label').map((l) => l.textContent))
    === JSON.stringify(['助手', '语义搜索', '每日检查', '翻译', '保存后自动翻译', '识别图片文字', '保存后自动识别图片文字', '校对',
       '自动归类', '图片自动归类', '知识库拆解', '知识树沉淀', '整理提示词', 'GitHub 项目介绍', '重做封面']) && \
  $T.row('校对').querySelector('.set-desc').textContent.startsWith('未选择模型，文字稿不会校对')"
# 图片照画面归（图片页第 02 张）：不选模型，只有一个开关
expect "图片自动归类默认开着；没开语义搜索时写清不归（防：开着却一直没动静，不知道为什么）" \
  "$T.row('图片自动归类').querySelector('[role=switch]').getAttribute('aria-checked') === 'true'
    && $T.row('图片自动归类').querySelector('.set-desc').textContent === '未开启语义搜索，图片不会自动归类'"
ab eval "$T.row('图片自动归类').querySelector('[role=switch]').click()" >/dev/null
expect "关掉：后台记下了" \
  "window.__fakeShell.settings.photoFiling === false && $T.row('图片自动归类').querySelector('[role=switch]').getAttribute('aria-checked') === 'false'"
ab eval "$T.row('校对').querySelector('.select').click()" >/dev/null
expect "点整理视频文字的下拉（检查自己的准备）" "!!$A.menuItem('Gemini 轻量')"
ab eval "$A.menuItem('Gemini 轻量').click()" >/dev/null
expect "整理视频文字选 Gemini 轻量：后台记下了，说明换成它做什么" \
  "$A.fake().uses.tidyTranscript === 'm00000001' && $T.row('校对').querySelector('.set-desc').textContent.startsWith('为文字稿添加标点')"
# 自动做的那一半各有开关（待定第 302 张）：选了模型才出那一行，关了写清手动怎么做
check "没选模型的功能下面没有自动做的开关（防：开着却什么都不会做）" "!$T.row('保存后自动识别提示词') && !$T.row('每天自动检查') && !$T.row('保存后自动归类') && !$T.row('保存后自动生成介绍')"
ab eval "$T.row('整理提示词').querySelector('.select').click()" >/dev/null
expect "点整理提示词的下拉（检查自己的准备）" "!!$A.menuItem('Gemini 轻量')"
ab eval "$A.menuItem('Gemini 轻量').click()" >/dev/null
auto="$T.row('保存后自动识别提示词')"
expect "选了模型：下面多一行开关，默认开着，写花的是谁的钱" \
  "$auto?.querySelector('[role=switch]').getAttribute('aria-checked') === 'true' && $auto.querySelector('.set-desc').textContent === '有提示词的自动整理，会产生接口费用'"
ab eval "$auto.querySelector('[role=switch]').click()" >/dev/null
expect "关掉：后台只记下这一个，那一行写怎么自己点（防：关了以后不知道还能不能用）" \
  "JSON.stringify(window.__fakeShell.settings.automatic)
    === JSON.stringify({ filing: true, intros: true, prompts: false, check: true, drill: true, web: true, pictures: true })
    && $auto.querySelector('.set-desc').textContent === '已关闭，可在收藏的右键菜单中选择「整理提示词」'"
ab eval "$auto.querySelector('[role=switch]').click()" >/dev/null
expect "再打开（后面的检查照开着走）" "window.__fakeShell.settings.automatic.prompts === true"
ab eval "$T.row('整理提示词').querySelector('.select').click()" >/dev/null
expect "点开下拉（检查自己的准备）" "!!$A.menuItem('不使用')"
ab eval "$A.menuItem('不使用').click()" >/dev/null
expect "改成不使用：那一行开关跟着收起来" "$A.fake().uses.promptGather === undefined && !$auto"
to_tab 模型
expect "回到「模型」：几行的「用在哪」跟着变（防：分了看不出用在哪）" \
  "$A.desc('Claude 强') === 'Anthropic · 用于翻译' && $A.desc('Gemini 轻量') === 'OpenRouter · 用于校对'"
to_tab 'AI 功能'
expect "再到「AI 功能」（检查自己的准备）" "!!$T.row('校对')?.querySelector('.select')"
ab eval "$T.row('校对').querySelector('.select').click()" >/dev/null
expect "再点整理视频文字的下拉（检查自己的准备）" "!!$A.menuItem('不使用')"
ab eval "$A.menuItem('不使用').click()" >/dev/null
expect "改回不使用：空出来（后面的检查照只分了外文翻译走）" "$A.fake().uses.tidyTranscript === undefined"
to_tab 模型
expect "模型那一行回到还没分配" "$A.desc('Gemini 轻量') === 'OpenRouter · 未分配功能'"

# —— 测试：悬停这一行才出现；通了写多快，过一会儿回到「测试」；不通在这一行下面说原因
check "「测试」平时藏着（一行只留名字和平台）" "$A.opacity($A.\$('.set-test', $A.row('Claude 强'))) === 0"
ab eval "$A.\$('.set-test', $A.row('Claude 强')).focus({ focusVisible: true })" >/dev/null
expect "用键盘移到这一行：「测试」露出来（防：只有鼠标的人才找得到它）" "$A.opacity($A.\$('.set-test', $A.row('Claude 强'))) === 1"
# 圈转一会儿、「连接正常」亮两秒多，都是一闪而过：让页面自己当场记下，检查看记下的那份，机器忙时点完再去看，都过去了（2026-12-02 撞上过圈，12-23 又撞上字）
ab eval "(() => {
  window.__spun = false; window.__passed = null;
  const watcher = new MutationObserver(() => {
    const row = $A.row('Claude 强'), text = $A.\$('.set-test', row)?.textContent ?? '';
    if ($A.\$('.set-test .status-dot', row)) window.__spun = true;
    if (!text.startsWith('连接正常')) return;
    window.__passed = { text, tested: row.dataset.tested }; watcher.disconnect();
  });
  watcher.observe(document.body, { childList: true, subtree: true, characterData: true, attributes: true });
})()" >/dev/null
ab eval "$A.\$('.set-test', $A.row('Claude 强')).click()" >/dev/null
expect "点「测试」：原地转圈" "window.__spun === true"
expect "通了：按钮上打勾、写多快，带的是存着的那把密钥（网页这边不知道密钥）" "window.__passed?.text === '连接正常 · 0.8 秒' && window.__passed.tested === 'ok' && \
  JSON.stringify($A.posted('/v1/ai/test').at(-1)) === JSON.stringify({ url: 'https://api.anthropic.com/v1', model: 'claude-opus-5-5', id: 'm00000002' })"
expect "过一会儿回到「测试」" "$A.\$('.set-test', $A.row('Claude 强')).textContent === '测试'"
# 本机那个改成连不上的端口再测（假后台里改了，换一页再回来，页面重新要一次名单）
ab eval "window.__fakeShell.ai.models[2].url = 'http://127.0.0.1:9/v1'; $T.tab('资料库').click()" >/dev/null
expect "换到资料库" "$T.title() === '资料库'"
ab eval "$T.tab('模型').click()" >/dev/null
expect "回到「模型」：名单重新要过了" "$T.title() === '模型' && $A.rows().length === 3"
ab eval "$A.\$('.set-test', $A.row('Freetoken 免费')).click()" >/dev/null
expect "不通：这一行下面红字说原因，「测试」还在（好改了再试）" "$A.desc('Freetoken 免费') === '连接失败：无法连接 127.0.0.1，该服务可能未启动（本机模型需先打开）' && $A.\$('.set-desc', $A.row('Freetoken 免费')).dataset.tone === 'error' && $A.\$('.set-test', $A.row('Freetoken 免费')).textContent === '测试'"

# —— 编辑：代号、地址在编辑窗口里；密钥框留空是不改
ab eval "$A.more('Claude 强')" >/dev/null
expect "点「管理」：编辑、创建副本、删除" "['编辑', '创建副本', '删除'].every((t) => !!$A.menuItem(t))"
ab eval "$A.menuItem('编辑').click()" >/dev/null
expect "点编辑：滑下编辑窗口，模型名和接口地址在框里" "$A.sheet()?.querySelector('.sheet-title')?.textContent === '编辑「Claude 强」' && $A.field('model').value === 'claude-opus-5-5' && $A.field('url').value === 'https://api.anthropic.com/v1'"
check "密钥框是密码框、空着，写着已存在钥匙串里、不改就留空（防：密钥明文摆在窗口上，或者编辑一回密钥被清掉）" "$A.field('key').type === 'password' && $A.field('key').value === '' && $A.field('key').placeholder === '已储存在钥匙串中，留空则不更改'"
ab eval "$A.type('name', 'Claude 最强'); $A.field('name').dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true, cancelable: true }))" >/dev/null
expect "改名字、在框里按 ↩：存上，窗口收起，送去的正文里没有密钥" "!$A.sheet() && !!$A.row('Claude 最强') && $A.last() === '已保存' && JSON.stringify($A.posted('/v1/ai/models/edit').at(-1)) === JSON.stringify({ id: 'm00000002', name: 'Claude 最强', url: 'https://api.anthropic.com/v1', model: 'claude-opus-5-5' })"

# —— 添加：填好测试、存；接口地址和模型名都填了才能存
ab eval "$A.add().click()" >/dev/null
expect "点「添加接口模型」：添加接口模型的窗口，焦点在窗口里" "$A.sheet()?.querySelector('.sheet-title')?.textContent === '添加接口模型' && $A.sheet().contains(document.activeElement)"
check "什么都没填：「添加」「测试」都点不了（防：存进去一个空模型）" "$A.button('添加').disabled && $A.button('测试').disabled"
ab eval "$A.type('url', 'https://openrouter.ai/api/v1'); $A.type('model', 'deepseek/deepseek-chat'); $A.type('key', 'sk-or-wrong')" >/dev/null
expect "地址、模型名填了：能点了" "!$A.button('添加').disabled && !$A.button('测试').disabled"
ab eval "$A.button('测试').click()" >/dev/null
expect "照填的测：密钥不对，框下面红字说清楚" "$A.status() === '连接失败：密钥无效（401）。接口返回：Incorrect API key provided' && $A.\$('.sheet .set-form-status').dataset.tone === 'error'"
ab eval "$A.type('key', 'sk-or-v1-good')" >/dev/null
check "改了填的：刚才测的结果不算了" "$A.status() === ''"
ab eval "$A.button('测试').click()" >/dev/null
expect "换了密钥再测：能用、多快" "$A.status() === '连接正常 · 0.8 秒' && JSON.stringify($A.posted('/v1/ai/test').at(-1)) === JSON.stringify({ url: 'https://openrouter.ai/api/v1', model: 'deepseek/deepseek-chat', key: 'sk-or-v1-good' })"
ab eval "$A.button('添加').click()" >/dev/null
expect "点「添加」：排在最后一行，名称空着用模型名，密钥送进了后台、名单里只说有" "!$A.sheet() && $A.names().at(-1) === 'deepseek/deepseek-chat' && $A.fake().keys[$A.rows().at(-1).dataset.model] === 'sk-or-v1-good' && $A.last() === '已添加「deepseek/deepseek-chat」'"
check "翻译已经有在用的：新加的不抢（还是 Claude 最强）" "$A.fake().uses.translate === 'm00000002'"

# —— 复制一份：密钥跟着抄
ab eval "$A.more('Gemini 轻量')" >/dev/null
expect "点「Gemini 轻量」的「管理」：菜单打开" "!!$A.menuItem('创建副本')"
ab eval "$A.menuItem('创建副本').click()" >/dev/null
expect "创建副本：多一行「Gemini 轻量 副本」，密钥照原来那个抄（不用再填）" "$A.names().at(-1) === 'Gemini 轻量 副本' && $A.fake().keys[$A.rows().at(-1).dataset.model] === 'sk-or-fake-1' && $A.last() === '已创建副本「Gemini 轻量 副本」'"

# —— 存不上：不关窗口，原话写在框下面
ab eval "window.__fakeShell.ai.reject = '资料库写不进去'; $A.add().click()" >/dev/null
expect "又开添加窗口" "$A.sheet()?.querySelector('.sheet-title')?.textContent === '添加接口模型'"
ab eval "$A.type('url', 'https://api.example.com/v1'); $A.type('model', 'x-1'); $A.button('添加').click()" >/dev/null
expect "后台没存上：窗口还开着、填的都在，框下面写着为什么（防：填了半天一关就没了）" "!!$A.sheet() && $A.field('model').value === 'x-1' && $A.status() === '保存失败：资料库写不进去'"
ab eval "window.__fakeShell.ai.reject = null; (document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', bubbles: true, cancelable: true }))" >/dev/null
expect "按 Esc：窗口收起，什么都没加" "!$A.sheet() && !$A.names().includes('x-1')"

# —— 删除：先问一句；分给它的功能空出来
ab eval "$A.more('Claude 最强')" >/dev/null
expect "点「Claude 最强」的「管理」：菜单打开" "!!$A.menuItem('删除')"
ab eval "$A.menuItem('删除').click()" >/dev/null
expect "点删除：先问一句，说清密钥一起删、外文翻译会空出来" "$A.\$('.confirm-title')?.textContent === '删除「Claude 最强」？' && $A.\$('.confirm-detail')?.textContent === '密钥将从钥匙串中删除，翻译需重新选择模型。'"
ab eval "$A.\$('.confirm [data-answer=yes]').click()" >/dev/null
expect "确认：这一行没了，密钥删了，外文翻译空了出来" \
  "!$A.row('Claude 最强') && $A.fake().keys.m00000002 === undefined && $A.fake().uses.translate === undefined && $A.last() === '已删除「Claude 最强」'"
to_tab 'AI 功能'
expect "「AI 功能」里翻译那一行写着没选、无法翻译" "$T.row('翻译')?.querySelector('.set-desc')?.textContent === '未选择模型，无法翻译'"

# —— 第一个模型：外文翻译直接用它
ab eval "window.__fakeShell.ai.models = []; window.__fakeShell.ai.keys = {}; window.__fakeShell.ai.uses = {}; $T.tab('资料库').click()" >/dev/null
expect "到资料库" "$T.title() === '资料库'"
ab eval "$T.tab('模型').click()" >/dev/null
expect "一个模型都没有：接口模型一组只有「添加接口模型」" "$A.rows().length === 0 && !!$A.add()"
to_tab 'AI 功能'
expect "也没有本机 AI 工具、没登录 ChatGPT：翻译的下拉点不了、写着两条路" \
  "$A.pick()?.disabled && $T.row('翻译').querySelector('.set-desc').textContent === '还没有可用的模型：登录或装好本机 AI 工具，或添加接口模型'"
to_tab 模型
expect "回到「模型」（检查自己的准备）" "!!$A.add()"
ab eval "$A.add().click()" >/dev/null
expect "开添加窗口" "!!$A.sheet()"
check "新加的密钥框写着存在钥匙串里" "$A.field('key').placeholder === '储存在本机钥匙串中'"
ab eval "$A.type('name', '本机'); $A.type('url', 'http://127.0.0.1:8317/v1'); $A.type('model', 'auto'); $A.button('添加').click()" >/dev/null
expect "加上第一个：外文翻译直接用它，提示条说清（防：加完了还得去下面再选一回，不选翻译就用不了）" \
  "$A.fake().uses.translate === $A.rows()[0]?.dataset.model && $A.desc('本机') === '本机服务 · 用于翻译' && \
  $A.last() === '已添加「本机」，并用于翻译'"
check "本机的没填密钥：送去的正文里没有 key（不是空字符串）" "!('key' in $A.posted('/v1/ai/models').at(-1))"

# —— 后台没开：都点不了
ab eval "window.__fakeShell.setOnline(false)" >/dev/null
expect "后台没开：添加、测试、管理都点不了" "$A.add().disabled && $A.\$('.set-test', $A.rows()[0]).disabled && $A.\$('[aria-label^=管理]', $A.rows()[0]).disabled"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
expect "后台回来：又能点了" "!$A.add().disabled"
no_page_errors "设置「模型」"
