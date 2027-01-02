# 网页检查：设置「模型」里的决策模型（browserCheck.sh 拼进来跑，自己开页；快速决策和技能第 10 张）。
# 添加窗口选服务商自动填、阿里云百炼的地址没换好存不了、测试；存好接着问同意不同意发给它；同意过的换回来不再问、开在本机的不问；
# 编辑改成另一家再问；别的功能的下拉框里没有决策模型；创建副本、删除。每个 ✓ 后面写着它防什么问题。
A=window.__ai
ab set viewport 1440 1100 >/dev/null
open_settings_page
ab eval "$(cat $here/aiModelsHelpers.js)" >/dev/null
ab eval "window.__dm = (() => {
  const { \$, \$\$, fake, menuItem } = window.__ai;
  const group = () => \$('.settings [data-group=\"决策模型\"]');
  const rows = () => \$\$('[data-model]', group());
  const row = (name) => rows().find((r) => \$('.set-label', r).textContent === name);
  const lines = () => rows().map((r) => \$('.set-label', r).textContent + '：' + \$('.set-desc', r).textContent);
  const pick = (feature) => \$('.settings [data-row=\"' + feature + '\"] .select');
  const value = (feature) => \$('.select-value', pick(feature)).textContent;
  const desc = (feature) => \$('.settings [data-row=\"' + feature + '\"] .set-desc').textContent;
  const service = () => \$('.sheet [data-field=service] .select');
  const confirm = () => \$('.confirm:not([data-leaving])');
  const answer = (which) => \$('[data-answer=' + which + ']', confirm()).click();
  const heads = () => \$\$('.menu:not([data-leaving]) .menu-head').map((h) => h.textContent);
  const uses = () => fake().asked.filter((one) => one.path === '/v1/ai/uses').map((one) => one.body);
  return { group, rows, row, lines, pick, value, desc, service, confirm, answer, heads, uses, menuItem };
})()" >/dev/null
D=window.__dm
enter_settings 'AI 功能'
expect "「AI 功能」里自动归类写着没选、不会归类" "!!$D.pick('自动归类') && $D.value('自动归类') === '不使用' && $D.desc('自动归类') === '未选择模型，新收藏不会自动归类'"
to_tab 模型
expect "「模型」里决策模型自己一组，一个都没有时只有「添加决策模型」" \
  "!!$D.group() && $D.rows().length === 0 && $D.group().querySelector('.set-add').textContent === '添加决策模型'"

# —— 添加：选服务商自动填
ab eval "$D.group().querySelector('.set-add').click()" >/dev/null
expect "打开添加窗口：服务商还没选，测试、添加都点不了（防：himind 替用户定了用哪家）" \
  "$A.\$('.sheet .sheet-title')?.textContent === '添加决策模型' && $D.service().textContent === '选择服务商' && $A.button('测试').disabled && $A.button('添加').disabled"
ab eval "$D.service().click()" >/dev/null
expect "服务商里五家和三种格式都在" \
  "['阿里云百炼', 'Google', '火山方舟', 'OpenAI', 'TypeSafe', 'TypeSafe 格式', 'Google 格式', 'OpenAI 格式'].every((name) => !!$D.menuItem(name))"
ab eval "$D.menuItem('阿里云百炼').click()" >/dev/null
expect "选阿里云百炼：地址、模型名自动填好；地址里还有一段没换，下面写怎么换、存不了" \
  "$A.field('url').value.includes('{WorkspaceId}') && $A.field('model').value === 'decision-model' && \
  $A.status().includes('业务空间 ID') && $A.button('添加').disabled"
ab eval "$A.type('url', 'https://ws-1.cn-beijing.maas.aliyuncs.com/compatible-mode/v1'); $A.type('key', 'sk-good'); $A.type('name', '百炼')" >/dev/null
expect "换好了：提醒没了，能测试" "$A.status() === '' && !$A.button('测试').disabled"
ab eval "$A.button('测试').click()" >/dev/null
expect "测试：通了写几秒，照这一家的写法问（防：当成接口模型去问，一直不通）" \
  "$A.status() === '连接正常 · 0.8 秒' && $A.posted('/v1/ai/test').at(-1).format === 'typesafe'"

# —— 存好接着问同意不同意
ab eval "$A.button('添加').click()" >/dev/null
expect "添加好：接着问允许不允许发给这一家，写清发什么、不发什么，焦点停在「取消」（防：多按一下 ↩ 就算同意了）" \
  "$D.confirm()?.querySelector('.confirm-title').textContent === '允许将收藏发送给「阿里云百炼」？' && \
  [...$D.confirm().querySelectorAll('.facts-row')].map((r) => r.textContent).join('/') === '发送标题、正文、文字稿、图片中的文字/一同发送分类的名称和说明、收藏原因的名称、拆解方向的说明/不发送图片、视频' && \
  document.activeElement?.dataset.answer === 'no'"
ab eval "$D.answer('no')" >/dev/null
expect "点取消：模型加上了，一句都没跟后台说选它" \
  "JSON.stringify($D.lines()) === JSON.stringify(['百炼：阿里云百炼 · 未分配功能']) && $D.uses().length === 0"
to_tab 'AI 功能'
expect "自动归类还是没选" "!!$D.pick('自动归类') && $D.value('自动归类') === '不使用'"
ab eval "$D.pick('自动归类').click()" >/dev/null
expect "自动归类的下拉框：决策模型排在最前面，接口模型也能选" "JSON.stringify($D.heads()) === JSON.stringify(['决策模型', '接口模型'])"
ab eval "$D.menuItem('百炼').click()" >/dev/null
expect "从下拉框里选：同样先问" "!!$D.confirm()"
ab eval "$D.answer('yes')" >/dev/null
expect "允许：选上了（防：点了允许还是没选上）" "$D.value('自动归类') === '百炼' && $D.uses().at(-1).agree === true"

# —— 同意过的不再问；没同意过的、开在本机的
ab eval "$D.pick('自动归类').click()" >/dev/null
expect "菜单开了" "!!$D.menuItem('Claude 强')"
ab eval "$D.menuItem('Claude 强').click()" >/dev/null
expect "换成接口模型是另一家：再问，写的是那一家" "$D.confirm()?.querySelector('.confirm-title').textContent.includes('「Anthropic」')"
ab eval "$D.answer('no')" >/dev/null
expect "取消：还是原来的百炼" "!$D.confirm() && $D.value('自动归类') === '百炼'"
ab eval "$D.pick('自动归类').click()" >/dev/null
expect "菜单又开了" "!!$D.menuItem('Freetoken 免费')"
ab eval "$D.menuItem('Freetoken 免费').click()" >/dev/null
expect "开在这台电脑上的不问，直接选上；下面写准确度不如决策模型" "!$D.confirm() && $D.value('自动归类') === 'Freetoken 免费' && $D.desc('自动归类').includes('准确度不如')"
ab eval "$D.pick('自动归类').click()" >/dev/null
expect "菜单再开" "!!$D.menuItem('百炼')"
ab eval "$D.menuItem('百炼').click()" >/dev/null
expect "换回同意过的：不再问，直接选上" "$D.value('自动归类') === '百炼' && !$D.confirm()"
# 以前同意的那句里没有「图片中的文字」（图片文字第 01 张）：归类时先不看，多一行说明，点「允许」再同意一回
check "同意的时候就写着图片中的文字：没有这一行" "!$A.\$('.settings [data-row=\"参考图片文字\"]')"
ab eval "$A.fake().wordsHeld = true" >/dev/null
to_tab 模型
to_tab 'AI 功能'
expect "以前同意的：自动归类下面多一行，说清没允许发给谁、归类时不参考（防：图里的字没经同意就发出去，或者一直不看也不说）" \
  "$D.desc('参考图片文字') === '尚未允许将图片中的文字发送给「阿里云百炼」，归类时不参考'"
ab eval "$A.\$('.settings [data-row=\"参考图片文字\"] .button').click()" >/dev/null
expect "点「允许」：先问一句，写清多发哪一样" "!!$D.confirm() && $D.confirm().textContent.includes('图片中的文字')"
ab eval "$D.answer('yes')" >/dev/null
expect "允许了：带着同意再选一回原来的，这一行收走" \
  "!$A.\$('.settings [data-row=\"参考图片文字\"]') && $D.uses().at(-1).agree === true && $D.value('自动归类') === '百炼'"

# —— 别的功能里没有决策模型
ab eval "$D.pick('翻译').click()" >/dev/null
expect "翻译的下拉框里没有决策模型（防：选了它，翻译一句都翻不出来）" "!!$D.menuItem('Claude 强') && !$D.menuItem('百炼') && !$D.heads().includes('决策模型')"
ab press Escape >/dev/null
to_tab 模型
expect "「模型」里百炼那一行写用在哪" "$D.lines()[0] === '百炼：阿里云百炼 · 用于自动归类'"

# —— 编辑改成另一家、创建副本、删除
ab eval "$A.\$('[aria-label^=\"管理\"]', $D.row('百炼')).click()" >/dev/null
expect "管理菜单开了" "!!$D.menuItem('编辑')"
ab eval "$D.menuItem('编辑').click()" >/dev/null
expect "编辑：服务商认得出是阿里云百炼，密钥不回填" "$D.service().textContent === '阿里云百炼' && $A.field('key').value === '' && $A.field('key').placeholder.includes('留空则不更改')"
ab eval "$D.service().click()" >/dev/null
expect "服务商菜单开了" "!!$D.menuItem('Google')"
ab eval "$D.menuItem('Google').click()" >/dev/null
expect "换成 Google：地址、模型名跟着换" "$A.field('url').value.includes('generativelanguage') && $A.field('model').value === 'gemini-decision-1'"
ab eval "$A.button('保存').click()" >/dev/null
expect "正用着的改成了另一家：存好接着问（防：没同意就开始往新的一家发）" "$D.confirm()?.querySelector('.confirm-title').textContent.includes('「Google」')"
ab eval "$D.answer('no')" >/dev/null
expect "不允许：自动归类空出来，提示要重新选" "!$A.fake().uses.quickDecide && $A.last() === '已保存，自动归类需重新选择模型'"
ab eval "$A.\$('[aria-label^=\"管理\"]', $D.row('百炼')).click()" >/dev/null
expect "管理菜单又开了" "!!$D.menuItem('创建副本')"
ab eval "$D.menuItem('创建副本').click()" >/dev/null
expect "创建副本：还是决策模型，留在这一组（防：副本跑到接口模型里）" "JSON.stringify($D.rows().map((r) => r.querySelector('.set-label').textContent)) === JSON.stringify(['百炼', '百炼 副本'])"
ab eval "$A.\$('[aria-label^=\"管理\"]', $D.row('百炼 副本')).click()" >/dev/null
expect "副本的管理菜单开了" "!!$D.menuItem('删除')"
ab eval "$D.menuItem('删除').click()" >/dev/null
expect "删除先问一句" "!!$D.confirm()"
ab eval "$D.answer('yes')" >/dev/null
expect "删掉了副本，原来的还在" "$D.rows().length === 1 && !!$D.row('百炼')"
no_page_errors "设置「模型」的决策模型"
