# 网页检查：设置「模型」里的向量模型、「AI 功能」里「语义搜索」选用哪个（browserCheck.sh 拼进来跑，自己开页；待定第 303 张）。
# 添加窗口、测试；存好接着问同意（写明全部收藏、约多少字、大概多少钱）；下拉框只列本地模型和向量模型，本地的没下载点了说去哪下；
# 用着接口的：图片自动归类写明为什么停着，本地处理写停在哪、「处理方式」不出；改了模型名接着选上；换到本地模型。
# 搜到的那一页「搜什么」里少哪几样在 semanticMedia.sh。每个 ✓ 后面写着它防什么问题。
A=window.__ai
V=window.__vm
ab set viewport 1440 1000 >/dev/null
open_settings_page
ab eval "$(cat $here/aiModelsHelpers.js)" >/dev/null
ab eval "$(cat $here/vectorModelsHelpers.js)" >/dev/null
enter_settings '模型'
expect "向量模型自己一组，排在图片生成模型和本地模型之间，一个都没有时只有「添加向量模型」" \
  "!!$V.group() && $V.rows().length === 0 && $V.group().querySelector('.set-add').textContent === '添加向量模型' && (() => {
    const at = $A.\$\$('.settings [data-group]').map((g) => g.dataset.group), i = at.indexOf('向量模型');
    return at[i - 1] === '图片生成模型' && at[i + 1] === '本地模型'; })()"

# —— 添加、测试、存好接着问同意
ab eval "$V.group().querySelector('.set-add').click()" >/dev/null
expect "打开的是添加向量模型的窗口，四行，没有「服务商」" "$A.\$('.sheet .sheet-title')?.textContent === '添加向量模型' && $A.\$\$('.sheet [data-field]').length === 4"
ab eval "$A.type('name', '向量甲'); $A.type('url', 'https://api.siliconflow.cn/v1'); $A.type('model', 'bge-m3'); $A.type('key', 'sk-good')" >/dev/null
expect "填好了能测试（检查自己的准备）" "!$A.button('测试').disabled"
ab eval "$A.button('测试').click()" >/dev/null
expect "测试：说明了试的是向量模型（防：当成接口模型问一句话，向量模型一直不通）" \
  "$A.status() === '连接正常 · 0.8 秒' && $A.posted('/v1/ai/test').at(-1).embedding === true"
ab eval "$A.button('添加').click()" >/dev/null
expect "添加好：语义搜索还空着，接着问允许不允许，写明以前的全部收藏也发、约多少字、大概多少钱（防：以为只发新存的）" \
  "$V.confirm()?.querySelector('.confirm-title').textContent === '允许将全部收藏发送给「硅基流动」？' && \
  $V.facts() === '发送全部收藏和知识库的文字（约 86 万字）/一同发送以后新存的内容、搜索时输入的文字/不发送图片、视频，和设为不给其他 AI 看的内容' && \
  $V.confirm().textContent.includes('接口费用约 1 元') && document.activeElement?.dataset.answer === 'no'"
ab eval "$V.answer('no')" >/dev/null
expect "点取消：模型加上了，没跟后台说选它" "JSON.stringify($V.lines()) === JSON.stringify(['向量甲：硅基流动 · 未分配功能']) && $V.uses().length === 0"

# —— 「AI 功能」里选
to_tab 'AI 功能'
expect "语义搜索那一行写着没选、只能按关键词搜，没有「思考深度」那个框" \
  "$V.value() === '不使用' && $V.desc('语义搜索') === '未选择模型，只能按关键词搜索' && $V.picks('语义搜索').length === 1"
ab eval "$V.open('语义搜索')" >/dev/null
expect "下拉框：不使用、本地模型（写着没下载）、向量模型一段；翻译用的模型不在里头（防：选了它，一段都算不出来）" \
  "JSON.stringify($V.heads()) === JSON.stringify(['向量模型']) && $V.items().length === 3 && \
  $V.menuItem('本地模型').textContent.includes('未下载') && !!$V.menuItem('向量甲')"
ab eval "$V.menuItem('本地模型').click()" >/dev/null
expect "本地模型还没下载：说清楚，带一颗去看的按钮；什么都没改（防：选上了，搜的时候才发现用不了）" \
  "$V.toasts().includes('本地模型尚未下载') && $V.value() === '不使用' && $V.uses().length === 0"
ab eval "$V.open('语义搜索')" >/dev/null
expect "菜单又开了" "!!$V.menuItem('向量甲')"
ab eval "$V.menuItem('向量甲').click()" >/dev/null
expect "从下拉框里选：同样先问" "!!$V.confirm()"
ab eval "$V.answer('yes')" >/dev/null
expect "允许：选上了，说还差几条、完成前可能搜不全（防：刚选上就搜，搜不到以为坏了）" \
  "$V.value() === '向量甲' && $V.uses().at(-1).agree === true && $V.toasts().includes('正在建立索引，剩余 33,760 条，完成前可能搜索不到部分内容')"
expect "说明写清搜不了画面；图片自动归类写着为什么停着（防：开关开着，图片却一直不归）" \
  "$V.desc('语义搜索') === '按含义搜索文字，图片和视频画面需使用本地模型才能搜索' && $V.desc('图片自动归类') === '「向量甲」不支持识别图片，图片不会自动归类'"
ab eval "$V.open('翻译')" >/dev/null
expect "翻译的下拉框里没有向量模型" "!!$A.menuItem('Claude 强') && !$A.menuItem('向量甲') && !$V.heads().includes('向量模型')"
ab press Escape >/dev/null

# —— 本地处理：停在哪
expect "本地处理照样写进度；什么时候处理只管本机的模型，不出（防：写着只在夜里处理，其实随时在算）" \
  "$A.\$('.q-num')?.textContent === '18,240 / 52,000 条' && !$V.schedule()"
ab eval "$V.stop('余额不足'); true" >/dev/null
expect "停住了：红字写为什么、几点再试，按钮是「重试」（防：停在那里不动，不知道要去充值）" \
  "/· 余额不足（.*[0-9]+:[0-9]{2} 自动重试）/.test($V.progress().textContent) && $V.progress().dataset.tone === 'error' && $V.run().textContent === '重试'"
ab eval "$pace.hold('localQueue'); $V.run().click(); true" >/dev/null
expect "点「重试」：接着算，原因不写了" "$V.run().textContent === '暂停' && $V.progress().textContent.endsWith('正在处理') && $V.progress().dataset.tone === undefined"
ab eval "$V.run().click(); true" >/dev/null
expect "点「暂停」：写已暂停" "$V.run().textContent === '立即开始' && $V.progress().textContent.endsWith('· 已暂停')"

# —— 改了模型名：以前算的对不上了，同意过的不再问、接着选上；试不通的说清楚
to_tab 模型
expect "「模型」里那一行写用在哪" "$V.lines()[0] === '向量甲：硅基流动 · 用于语义搜索'"
ab eval "$V.manage()" >/dev/null
expect "管理菜单开了" "!!$V.menuItem('编辑')"
ab eval "$V.menuItem('编辑').click()" >/dev/null
expect "编辑窗口开了" "$A.field('model')?.value === 'bge-m3'"
ab eval "$A.type('model', 'bge-large'); $A.button('保存').click()" >/dev/null
expect "改了模型名：同一家不再问，存好接着选上（防：改完以后语义搜索悄悄停了）" "!$V.confirm() && $V.used() === $V.rows()[0].dataset.model && $V.toasts().includes('已保存')"
ab eval "$A.fake().vectorProblem = '所选模型不适合语义搜索'; $V.manage()" >/dev/null
expect "管理菜单又开了" "!!$V.menuItem('编辑')"
ab eval "$V.menuItem('编辑').click()" >/dev/null
expect "编辑窗口又开了" "$A.field('model')?.value === 'bge-large'"
ab eval "$A.type('model', 'bge-small'); $A.button('保存').click()" >/dev/null
expect "新的那个试了不行：说原因，也说语义搜索要重新选" \
  "$V.toasts().some((t) => t.includes('所选模型不适合语义搜索')) && $V.toasts().includes('已保存，语义搜索需重新选择模型')"

# —— 本地模型下好了：能换过去、换回来
ab eval "$A.fake().vectorProblem = null; Object.assign($V.local().models.semantic, { state: 'ready', progress: 100, on: false }); true" >/dev/null
to_tab 'AI 功能'
expect "没选着的：又写回只能按关键词搜，进度那里说没开" "$V.value() === '不使用' && !!$V.row('没有活') && !$V.run()"
ab eval "$V.open('语义搜索')" >/dev/null
expect "下好了的不写「未下载」" "!!$V.menuItem('本地模型') && !$V.menuItem('本地模型').textContent.includes('未下载')"
ab eval "$V.menuItem('本地模型').click()" >/dev/null
expect "说什么时候算：电脑上的照设定的时间处理（防：说正在建立，其实等到夜里才动）" \
  "$V.toasts().includes('剩余 33,760 条将在设定的处理时间内建立索引，完成前可能搜索不到部分内容')"
expect "选本地模型：替他打开了，「处理方式」回来了，图片自动归类也接着做" \
  "$V.value() === '本地模型' && $V.local().models.semantic.on === true && !!$V.schedule() && $V.desc('图片自动归类').startsWith('在本机识别画面')"
ab eval "$V.open('语义搜索')" >/dev/null
expect "菜单再开" "!!$V.menuItem('不使用')"
ab eval "$V.menuItem('不使用').click()" >/dev/null
expect "改成不使用：本地模型还开着，只是不拿它搜（防：给别的程序用的那一份跟着关了）" "$V.value() === '不使用' && $V.local().models.semantic.on === true"
no_page_errors "设置里的向量模型"
