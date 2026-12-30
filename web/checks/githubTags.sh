# 网页检查：设置「GitHub」的标签表和待确认的建议（GitHub这条线第 15 张；browserCheck.sh 拼进来跑，用 browserCheck.sh 里的 open_shell 和 $S）。
# 1 标签：改名、写说明、重名、合并、删除、添加、搜索、在首页看，都能撤销；2 待确认：首页说一声、添加、改用已有的、忽略。
# 假后台照后台的样子记（fakeProjectTags.ts）。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
tag_tools=$(cat <<'JS'
window.__gt = (() => {
  const S = window.__shell, F = window.__fakeShell, T = F.projectTags;
  const live = ':not([data-leaving])';
  const text = (el) => el?.textContent.trim() ?? null;
  const by = (list, name) => [...list].find((one) => text(one) === name);
  const names = () => S.$$('.set-tags .tag:not([data-add]) .tag-label').map((one) => one.firstChild.textContent);
  const tag = (name) => S.$$('.set-tags .tag:not([data-add])').find((one) => one.querySelector('.tag-label').firstChild.textContent === name);
  const count = (name) => Number(tag(name)?.querySelector('.set-tag-n')?.textContent ?? 0);
  const menu = (name) => by(S.$$(`.menu${live} .menu-name`), name)?.closest('.menu-item');
  const sheet = () => S.$(`.sheet-wrap${live} .sheet, .sheet${live}`);
  const field = (name) => sheet()?.querySelector(`[data-field=${name}] input, [data-field=${name}] textarea`);
  const button = (name) => by(sheet().querySelectorAll('button'), name);
  const type = (el, value) => {
    el.focus();
    const kind = el instanceof HTMLTextAreaElement ? HTMLTextAreaElement : HTMLInputElement;
    Object.getOwnPropertyDescriptor(kind.prototype, 'value').set.call(el, value);
    el.dispatchEvent(new Event('input', { bubbles: true }));
  };
  const status = () => text(sheet()?.querySelector('.set-form-status'));
  const toast = () => text(S.$$(`.toast${live} .toast-message`).at(-1));
  const undo = () => S.$$(`.toast${live} button`).findLast((one) => text(one) === '撤销').click();
  const sent = () => F.sent.filter((one) => one.path === '/v1/github/tags/change').map((one) => JSON.parse(one.body));
  const row = (name) => S.$(`.set-group[data-group=待确认] [data-row="${name}"]`);
  const act = (name, what) => by(row(name).querySelectorAll('button'), what);
  const asks = () => S.$$('.set-group[data-group=待确认] [data-row]').map((one) => one.dataset.row);
  const picks = () => S.$$(`.panel${live} .pick-row, .float${live} .pick-row`);
  const pick = (name) => picks().find((one) => text(one.querySelector('.pick-name')) === name);
  const tab = () => { S.$('[data-foot=settings]').click(); requestAnimationFrame(() => S.$('.set-nav [data-tab=GitHub]').click()); };
  const project = (name) => { const one = F.items.find((item) => item.source === 'github' && item.lead === name); return { id: one.id, name }; };
  return { S, F, T, names, tag, count, menu, sheet, field, button, type, status, toast, undo, sent, row, act, asks, picks, pick, tab, project };
})(); true
JS
)
G=window.__gt
open_tags() {
  open_shell "?sources=all&projects=60"
  ab eval "$tag_tools" >/dev/null
  ab eval "$1; $G.tab()" >/dev/null
  expect "到设置「GitHub」（检查自己的准备）" "$G.names().length > 0"
}

if section 1 标签; then
open_tags true
expect "表里的都在，用得多的在前、写着几个项目用；没有待确认的，那一组不出现" \
  "$G.names().includes('开发工具') && $G.count('知识库问答') > 0 && $G.count('开发工具') === 0 && $G.names().indexOf('知识库问答') < $G.names().indexOf('开发工具') \
  && !$S.\$('.set-group[data-group=待确认]') || $G.names().join()"
ab eval "window.__n = $G.count('知识库问答'); $G.tag('知识库问答').click()" >/dev/null
expect "点一颗：开菜单（检查自己的准备）" "!!$G.menu('编辑')"
ab eval "$G.menu('编辑').click()" >/dev/null
expect "「编辑」：名称照现在的填好" "$G.field('name')?.value === '知识库问答' && $G.field('note').value === ''"
ab eval "$G.type($G.field('name'), '本地 ai'); $G.button('保存').click()" >/dev/null
expect "改成别的标签的名字：写已经有了，窗口不关、写的字还在（防：悄悄并成一个）" "$G.status() === '保存失败：已有标签「本地 AI」' && $G.field('name').value === '本地 ai'"
ab eval "$G.type($G.field('name'), '一'.repeat(21))" >/dev/null
expect "名字太长：当场说最多几个字，存不了" "$G.status() === '名称最多 20 个字' && $G.button('保存').disabled"
ab eval "$G.type($G.field('name'), '资料问答'); $G.type($G.field('note'), '能对着自己的资料提问的'); $G.button('保存').click()" >/dev/null
expect "改名、写说明：用着它的一起换，说了几个" \
  "!$G.sheet() && $G.count('资料问答') === window.__n && !$G.tag('知识库问答') && $G.toast() === '已改名为「资料问答」，' + window.__n + ' 个项目随之更改' || $G.toast()"
check "发出去的只有改了的两样" "JSON.stringify($G.sent().at(-1)) === JSON.stringify({ action: 'edit', name: '知识库问答', to: '资料问答', note: '能对着自己的资料提问的' })"
ab eval "$G.undo()" >/dev/null
expect "撤销：名字换回来，页上马上跟着变（防：撤了，这一页还是新名字）" "$G.count('知识库问答') === window.__n && !$G.tag('资料问答')"

# 合并
ab eval "window.__m = $G.count('文档处理'); $G.tag('图片处理').click()" >/dev/null
expect "菜单开了（检查自己的准备）" "!!$G.menu('合并')"
ab eval "$G.menu('合并').click()" >/dev/null
expect "「合并」：先只有它一个，合并不了、写着还要挑" "$G.field('to')?.value === '图片处理' && $G.button('合并').disabled && $G.status() === '请再添加至少一个标签'"
ab eval "$G.sheet().querySelector('[data-add]').click()" >/dev/null
expect "挑别的：它自己已经勾着" "$G.pick('图片处理')?.dataset.state === 'on' && $G.pick('文档处理')?.dataset.state === 'off'"
ab eval "$G.type($S.\$('.pick-field input'), '没有的标签')" >/dev/null
expect "打一个没有的：不能新建，写没有找到（防：合并时冒出一个空标签）" "$G.picks().length === 0"
ab eval "$G.type($S.\$('.pick-field input'), ''); $G.pick('文档处理').click()" >/dev/null
expect "勾上一个：能合并了" "$G.sheet().querySelectorAll('.set-merge-tags .tag[data-has-x]').length === 2 && !$G.button('合并').disabled"
ab press Escape >/dev/null
expect "Esc 只关小面板，窗口还在" "$G.picks().length === 0 && !!$G.sheet()"
ab eval "$G.type($G.field('to'), '识别与转换'); $G.button('合并').click()" >/dev/null
expect "合成一个新名字：两个都没了，项目换过去，一个项目只算一回" \
  "!$G.sheet() && !$G.tag('图片处理') && !$G.tag('文档处理') && $G.count('识别与转换') === window.__m \
  && $G.toast() === '已将 2 个标签合并为「识别与转换」，' + window.__m + ' 个项目随之更改' || $G.toast()"
ab eval "$G.undo()" >/dev/null
expect "撤销：两个都回来" "$G.count('图片处理') === window.__m && $G.count('文档处理') === window.__m && !$G.tag('识别与转换')"

# 删除、添加
ab eval "$G.tag('智能体').click()" >/dev/null
expect "菜单开了（检查自己的准备）" "!!$G.menu('删除')"
ab eval "$G.menu('删除').click()" >/dev/null
expect "删除用着的：先问，写着几个项目" "/^删除标签「智能体」？[^]*个项目/.test($S.\$('.confirm')?.innerText)"
ab eval "$S.\$\$('.confirm-actions button').find((one) => one.textContent === '删除').click()" >/dev/null
expect "确认：没了" "!$G.tag('智能体') && /^已删除标签「智能体」，\\d+ 个项目随之移除\$/.test($G.toast()) || $G.toast()"
ab eval "$S.\$('.set-tags [data-add]').click()" >/dev/null
expect "「添加」：空的窗口" "$G.field('name')?.value === ''"
ab eval "$G.type($G.field('name'), ' 出差用 '); $G.button('添加').click()" >/dev/null
expect "添加：两头的空格不要，表里多一颗" "!$G.sheet() && !!$G.tag('出差用') && $G.sent().at(-1).name === '出差用' && !('note' in $G.sent().at(-1))"

# 在首页看
ab eval "$G.tag('本地 AI').click()" >/dev/null
expect "菜单开了（检查自己的准备）" "!!$G.menu('查看项目')"
ab eval "$G.menu('查看项目').click()" >/dev/null
expect "「查看项目」：到 GitHub 首页找它" "$S.\$('.home-find-input')?.value === '本地 AI' && $S.\$\$('.home-tile:not([data-leaving])').length > 0"

# 多了能搜
open_tags "$G.T.table = Object.fromEntries(Array.from({ length: 30 }, (_, n) => ['编的标签 ' + n, n === 7 ? '写着台灯的' : '']))"
ab eval "$G.type($S.\$('.set-tags-find input'), '台灯')" >/dev/null
expect "标签多了有搜索框，说明里的字也找得到" "$G.names().join() === '编的标签 7'"
ab eval "$G.type($S.\$('.set-tags-find input'), '找不到的')" >/dev/null
expect "找不到：写没有找到" "$S.\$('.set-tags').textContent === '没有找到标签'"
no_page_errors "GitHub 标签：标签表"
fi

if section 2 待确认; then
open_shell "?sources=all&projects=60"
ab eval "$tag_tools" >/dev/null
ab eval "$G.T.proposals = [{ id: 1, kind: 'tag', name: '台灯', projects: [$G.project('tidepool'), $G.project('nightshift')] }, \
  { id: 2, kind: 'category', name: '硬件', projects: [$G.project('tidepool')] }, { id: 3, kind: 'tag', name: '夜灯', projects: [$G.project('lens-ocr')] }, \
  { id: 4, kind: 'tag', name: '落地灯', projects: [$G.project('tidepool')] }]; $S.\$('.sb-nav [data-source=github]').click()" >/dev/null
expect "首页说一声：几个等确认（防：AI 提了，没人知道去哪里点）" "$S.\$('.home-notice')?.dataset.kind === 'proposed' && $S.\$('.home-notice').innerText.includes('4 个新标签或分类')"
ab eval "$S.\$\$('.home-notice button').find((one) => one.textContent === '查看').click()" >/dev/null
expect "点「查看」：到设置「GitHub」，一条一条列着，写着谁提的" \
  "$G.asks().join() === '台灯,硬件,夜灯,落地灯' && $G.row('台灯').querySelector('.set-desc').textContent === '标签 · 来自 tidepool、nightshift' \
  && $G.row('硬件').querySelector('.set-desc').textContent === '分类 · 来自 tidepool' || $G.asks().join()"
check "没同意的不在标签表里" "!$G.tag('台灯') && !$G.tag('夜灯')"
ab eval "$G.act('台灯', '添加').click()" >/dev/null
expect "添加标签：进表、贴到项目上；满四个的没贴，说清几个（防：点了添加，以为都贴上了）" \
  "$G.asks().join() === '硬件,夜灯,落地灯' && $G.count('台灯') === 1 && $G.toast() === '已添加标签「台灯」，1 个项目已加上；1 个项目的标签已满，未加上' || $G.toast()"
ab eval "$G.undo()" >/dev/null
expect "撤销：那一条回来，表里没有了" "$G.asks().join() === '台灯,硬件,夜灯,落地灯' && !$G.tag('台灯')"
ab eval "$G.act('硬件', '添加').click()" >/dev/null
expect "添加分类：说新建了、放进几个" "$G.toast() === '已新建分类「硬件」，1 个项目已归入' || $G.toast()"
ab eval "$G.act('夜灯', '改用已有').click()" >/dev/null
expect "改用已有的：挑一个（检查自己的准备）" "!!$G.pick('开发工具')"
ab eval "$G.pick('开发工具').click()" >/dev/null
expect "用那个替它：贴的是挑的那个，提的名字没进表" "$G.asks().join() === '台灯,落地灯' && $G.count('开发工具') === 1 && !$G.tag('夜灯') \
  && $G.toast() === '已改用标签「开发工具」，1 个项目已加上' || $G.toast()"
ab eval "$G.act('落地灯', '忽略').click()" >/dev/null
expect "忽略：收走，不进表" "$G.asks().join() === '台灯' && !$G.tag('落地灯') && $G.toast() === '已忽略「落地灯」，不再列出' || $G.toast()"
ab eval "$G.T.problem = '后台说不行'; $G.act('台灯', '忽略').click()" >/dev/null
expect "没改成：照后台的原话说，那一条还在" "$G.toast() === '后台说不行' && $G.asks().join() === '台灯' && !$G.act('台灯', '忽略').disabled"
no_page_errors "GitHub 标签：待确认"
fi
