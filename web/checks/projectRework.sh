# 网页检查：设置「GitHub」的「重新整理」（GitHub这条线第 16 张；browserCheck.sh 拼进来跑，用 browserCheck.sh 里的 open_shell、$S 和 $pace）。
# 1 样本：先整理样本、对比新旧、放弃一个都不变、替换并整理其余；2 停着：暂停继续、没整理成的重试、侧栏那一行、出了毛病停住、没选模型。
# 假后台照后台的样子记（fakeRework.ts）：能整理的 9 个，样本头 4 个，nightshift 重挑标签挑出来和原来一样。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
rework_tools=$(cat <<'JS'
window.__rw = (() => {
  const S = window.__shell, F = window.__fakeShell, W = F.rework;
  const live = ':not([data-leaving])';
  const text = (el) => el?.textContent.trim() ?? null;
  const by = (list, name) => [...list].find((one) => text(one) === name);
  const row = (name) => S.$(`.set-group[data-group=重新整理] [data-row="${name}"]`);
  const label = (name = '重新整理') => text(row(name)?.querySelector('.set-label'));
  const desc = (name = '重新整理') => text(row(name)?.querySelector('.set-desc'));
  const buttons = (name = '重新整理') => [...(row(name)?.querySelectorAll('button') ?? [])].map(text).join(' ');
  const press = (what, name = '重新整理') => by(row(name).querySelectorAll('button'), what).click();
  const sheet = () => S.$(`.sheet-wrap${live} .sheet`);
  const answer = (what) => by(sheet().querySelectorAll('.sheet-foot button'), what).click();
  const names = () => [...(sheet()?.querySelectorAll('.rework-sample') ?? [])].map((one) => one.getAttribute('aria-label')).join();
  const side = (name, which) =>
    [...(sheet()?.querySelectorAll(`.rework-sample[aria-label="${name}"] [data-side=${which}]`) ?? [])].map((one) => text(one.querySelector('p, ul')));
  const item = (name) => F.items.find((one) => one.source === 'github' && one.lead === name);
  const intro = (name) => F.articles.get(item(name).id).project.intro;
  const sent = () => F.sent.filter((one) => one.method === 'POST' && one.path === '/v1/github/rework').map((one) => JSON.parse(one.body));
  const toast = () => text(S.$$(`.toast${live} .toast-message`).at(-1));
  const task = () => text(S.$('.sb-task [data-task=rework]'));
  const back = () => by(S.$$('.sb button'), '返回').click();
  const tab = () => { S.$('[data-foot=settings]').click(); requestAnimationFrame(() => S.$('.set-nav [data-tab=GitHub]').click()); };
  const entry = (name) => by(S.$$(`.menu${live} .menu-name`), name)?.closest('.menu-item');
  return { S, F, W, row, label, desc, buttons, press, sheet, answer, names, side, item, intro, sent, toast, task, back, tab, entry };
})(); true
JS
)
R=window.__rw
ALL=重新生成介绍和标签 TAGS=仅重新选择标签
open_rework() {
  open_shell "?sources=all&projects=60"
  ab eval "$rework_tools" >/dev/null
  ab eval "$R.F.ai.uses.projectIntro = 'm00000001'; $R.W.first = 4; $R.W.perStep = 40; $1; $pace.hold('rework'); $R.tab()" >/dev/null
  expect "到设置「GitHub」（检查自己的准备）" "$R.buttons('$ALL') === '开始' && $R.buttons('$TAGS') === '开始'"
}

if section 1 样本; then
open_rework true
check "两种各写着共几个、大概多少钱（防：点了才知道要花钱）" \
  "['$ALL', '$TAGS'].every((name) => $R.desc(name).includes('共 9 个项目') && $R.desc(name).includes('接口费用')) || $R.desc('$ALL')"
ab eval "window.__was = $R.intro('tidepool'); $R.press('开始', '$ALL')" >/dev/null
expect "先只整理样本，写几分之几，能暂停；两行「开始」收起来（防：正整理着又开一趟）" \
  "$R.label() === '正在整理样本 0/4' && $R.buttons() === '暂停' && !$R.row('$ALL') && !$R.row('$TAGS') || $R.label()"
ab eval "$pace.step('rework')" >/dev/null
expect "样本好了：写明项目还没改，等着看" \
  "$R.label() === '4 个样本已整理完成' && $R.desc() === '项目尚未更改，查看后再决定是否替换' && $R.buttons() === '查看样本' || $R.label()"
ab eval "$R.press('查看样本')" >/dev/null
expect "四个样本都列着，新旧并排，只列不一样的三样" "$R.names() === 'tidepool,nightshift,lens-ocr,tidepool-2' && $R.side('tidepool', 'old').length === 3 \
  && $R.side('tidepool', 'old')[0] === window.__was.line && $R.side('tidepool', 'new')[0] === window.__was.line + '，装好就能用' || $R.names()"
check "底下写着其余几个、大概多少钱（防：点「替换」时不知道还要花多少）" \
  "$R.sheet().querySelector('.rework-fee').textContent.startsWith('其余 5 个：接口费用')"
ab press Escape >/dev/null
expect "Esc 只关窗口，样本还在（防：看一眼就没了，得重花一次钱）" "!$R.sheet() && $R.buttons() === '查看样本'"
ab eval "$R.press('查看样本')" >/dev/null
expect "又打开了（检查自己的准备）" "$R.side('tidepool', 'new').length === 3"
ab eval "$R.answer('放弃')" >/dev/null
expect "放弃：回到两行「开始」，项目一个字没变（防：说了不要还是换掉）" \
  "!$R.sheet() && !$R.row('重新整理') && $R.buttons('$ALL') === '开始' && $R.intro('tidepool') === window.__was && $R.sent().at(-1).action === 'finish'"

ab eval "$R.press('开始', '$TAGS')" >/dev/null
expect "只重挑标签的，也先整理样本" "$R.label() === '正在整理样本 0/4' && $R.sent().at(-1).mode === 'tags'"
ab eval "$pace.step('rework')" >/dev/null
expect "样本好了（检查自己的准备）" "$R.buttons() === '查看样本'"
ab eval "$R.press('查看样本')" >/dev/null
expect "只列用途标签；和原来一样的不列，收成一句" "$R.names() === 'tidepool,lens-ocr,tidepool-2' && $R.side('tidepool', 'new').join() === '开发工具、知识库问答' \
  && $R.sheet().querySelector('.rework-note').textContent === '1 个项目与现有内容相同：nightshift' || $R.names()"
ab eval "$R.answer('替换并整理其余')" >/dev/null
expect "替换：样本当场换上，接着整理剩下的" \
  "!$R.sheet() && $R.label() === '正在重新整理 4/9' && $R.intro('tidepool').tags.join() === '开发工具,知识库问答' || $R.label()"
check "介绍没动（防：只说重挑标签，介绍也给换了）" "$R.intro('tidepool').line === window.__was.line && $R.intro('tidepool').about === window.__was.about"
ab eval "$pace.step('rework')" >/dev/null
expect "都好了：写换了几个，两种又能开始" "$R.label() === '已重新整理 9 个项目' && $R.buttons() === '完成' && $R.buttons('$ALL') === '开始' || $R.label()"
ab eval "$R.press('完成')" >/dev/null
expect "「完成」：那一行收走" "!$R.row('重新整理') && $R.buttons('$TAGS') === '开始'"
no_page_errors "重新整理：样本"
fi

if section 2 停着; then
open_rework "$R.W.failing = new Set(['tidepool', 'nightshift'])"
ab eval "$R.press('开始', '$ALL')" >/dev/null
expect "在整理样本（检查自己的准备）" "$R.buttons() === '暂停'"
ab eval "$R.press('暂停')" >/dev/null
expect "暂停：写做到哪了，能继续、能结束" "$R.label() === '重新整理已暂停，已完成 0/4' && $R.buttons() === '结束 继续' || $R.label()"
ab eval "$pace.step('rework'); $R.press('继续')" >/dev/null
expect "继续：停着的时候一个都没多整理（防：点了暂停还在花钱）" "$R.label() === '正在整理样本 0/4' || $R.label()"
ab eval "$pace.step('rework')" >/dev/null
expect "没整理成的列着名字和原因，能单个重试、一起重试（防：悄悄少了几个）" "$R.label() === '2 个样本已整理完成' && $R.label('未能整理') === '2 个项目未能整理' \
  && $R.buttons('未能整理') === '全部重试' && $R.desc('未能整理-tidepool').startsWith('模型的回复不符合要求') && $R.buttons('未能整理-nightshift') === '重试' || $R.label()"
ab eval "$R.W.failing.clear(); $R.press('重试', '未能整理-tidepool')" >/dev/null
expect "单个重试：只再来这一个" "$R.label() === '正在整理样本 3/4' && $R.sent().at(-1).action === 'retry' && $R.sent().at(-1).id === $R.item('tidepool').id || $R.label()"
ab eval "$pace.step('rework')" >/dev/null
expect "它好了，剩一个没整理成的" "$R.label() === '3 个样本已整理完成' && $R.label('未能整理') === '1 个项目未能整理' && !$R.row('未能整理-tidepool') || $R.label()"

ab eval "$R.back()" >/dev/null
expect "回到收藏：侧栏底部写着样本待查看（防：关掉设置就忘了这回事）" "$R.task() === '重新整理的样本待查看' || $R.task()"
ab eval "$S.\$('.sb-task').click()" >/dev/null
expect "点开：能去看（检查自己的准备）" "!!$R.entry('查看样本')"
ab eval "$R.entry('查看样本').click()" >/dev/null
expect "「查看样本」：到设置「GitHub」" "$R.buttons() === '查看样本'"
ab eval "$R.press('查看样本')" >/dev/null
expect "样本开了（检查自己的准备）" "$R.side('tidepool', 'new').length === 3"
ab eval "$R.answer('替换并整理其余')" >/dev/null
expect "在整理其余的（检查自己的准备）" "$R.label() === '正在重新整理 4/9' || $R.label()"
ab eval "$R.W.stop('余额不足')" >/dev/null
expect "出了毛病停住：红字写为什么（防：停在那里不知道怎么了）" \
  "$R.desc() === '余额不足' && !!$R.row('重新整理').querySelector('[data-tone=error]') && $R.buttons() === '结束 继续' || $R.desc()"
ab eval "$R.press('结束')" >/dev/null
expect "结束：已经换上的留着，没整理成的还是原来的" \
  "!$R.row('重新整理') && $R.intro('tidepool').line.endsWith('装好就能用') && !$R.intro('nightshift').line.endsWith('装好就能用')"

ab eval "delete $R.F.ai.uses.projectIntro; $R.press('开始', '$TAGS')" >/dev/null
expect "模型在别处取消了：点「开始」说一句，能去选（防：点了没反应）" \
  "$R.toast() === '未选择生成中文介绍的模型' && $S.\$('.toast:not([data-leaving]) .toast-action')?.textContent === '选择模型' || $R.toast()"
ab eval "$R.back()" >/dev/null
expect "回到收藏（检查自己的准备）" "!$S.\$('.set-nav')"
ab eval "$R.tab()" >/dev/null
expect "再进来：两行都写着未选择模型，按钮是「选择模型」" \
  "['$ALL', '$TAGS'].every((name) => $R.desc(name) === '未选择生成中文介绍的模型' && $R.buttons(name) === '选择模型') || $R.desc('$ALL')"
ab eval "$R.press('选择模型', '$ALL')" >/dev/null
expect "「选择模型」：到「AI 功能」" "$S.\$('.set-nav [data-tab=\"AI 功能\"]')?.getAttribute('aria-current') === 'page'"
no_page_errors "重新整理：停着"
fi
