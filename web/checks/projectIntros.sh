# 网页检查：AI 写 GitHub 项目的中文介绍（browserCheck.sh 拼进来跑，GitHub这条线第 08 张；用 browserCheck.sh 的 open_shell、$S，lib/settingsPage.zsh 的 open_settings_page、$T）。
# 1 点开一个还没有介绍的：没选模型的指路、点「生成」、写好了换上、「更多 → 生成中文介绍」重新写、写不成留着原来那份、写好了先看再换（怎么换见 projectEdit.sh）；
# 2 设置「AI 功能」：没选模型一行都不多，选了先说几个没有、大概多少钱，点了才写，能停、能重试；侧栏底部那一行跟着。
# 假后台写介绍记在内存里（fakeIntroWriting.ts）。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
I="window.__fakeShell.intros"
intro_posts="window.__fakeShell.sent.filter((one) => one.type === 'request' && one.method === 'POST' && one.path.startsWith('/v1/github/intros'))"

if section 1 点开; then
open_shell "?sources=all&projects=48"
ab eval "$(cat <<'JS'
window.__in = (() => {
  const S = window.__shell, F = window.__fakeShell;
  const d = (sel) => S.$('.detail-pane .detail-body:not(.detail-ghost) ' + sel);
  const go = () => S.$('.sb-nav [data-source="github"]').click();
  let id = 0;
  // 头一张还没有介绍的
  const open = () => {
    const card = S.$$('.list-pane .note-card').find((one) => !F.articles.get(Number(one.dataset.itemId)).project.intro);
    id = Number(card.dataset.itemId);
    card.click();
  };
  const put = (introState) => {
    const was = F.articles.get(id);
    F.articles.set(id, { ...was, project: { ...was.project, introState } });
    F.refresh(id, F.items.find((one) => one.id === id).lead);
  };
  const note = () => d('.project-intro-note');
  const said = () => note()?.querySelector('span:not(.status-dot)').textContent ?? null;
  const act = () => note()?.querySelector('button') ?? null;
  const top = () => d('.project-detail-acts').getBoundingClientRect().top;
  const toast = () => S.$$('.toast:not([data-leaving]) .toast-message').at(-1)?.textContent ?? null;
  return { d, go, open, put, note, said, act, top, toast, id: () => id };
})(); true
JS
)" >/dev/null
N=window.__in
ab eval "$N.go()" >/dev/null
expect "墙在（检查自己的准备）" "$S.\$\$('.list-pane .note-card').length > 4"
ab eval "$N.open()" >/dev/null
expect "点开一个有原简介、没有介绍的（检查自己的准备）" "$S.detail() === 'split' && !$S.animating() && !!$N.d('.project-detail-line') && !$N.note()"
ab eval "$N.put({ phase: 'idle', problem: null })" >/dev/null
expect "没写过的：一句话下面写着尚无中文介绍，能点「生成」" "$N.said() === '尚无中文介绍' && $N.act()?.textContent === '生成' \
  && $N.note().getBoundingClientRect().left === $N.d('.project-detail-line').getBoundingClientRect().left"
ab eval "$N.act().click()" >/dev/null
expect "没选模型就点：提示条说没选、能去选，那一句不变（防：点了没反应）" \
  "$N.toast() === '未选择生成中文介绍的模型' && $S.\$('.toast:not([data-leaving]) button')?.textContent === '选择模型' && $N.said() === '尚无中文介绍'"
ab eval "window.__fakeShell.ai.uses.projectIntro = 'm00000001'; $pace.hold('intros'); window.__top = $N.top(); $N.act().click()" >/dev/null
expect "选了再点：写正在生成，按钮收起，下面的东西不跳（防：点一下整页往上蹦）" \
  "$N.said() === '正在生成中文介绍，完成后显示在此处' && !$N.act() && $N.top() === window.__top || JSON.stringify([$N.said(), $N.top(), window.__top])"
check "写的是点开的这一个" "$intro_posts.at(-1).path === '/v1/github/intros/write' && JSON.parse($intro_posts.at(-1).body).id === $N.id()"
ab eval "$pace.step('intros')" >/dev/null
expect "写好了自己换上：一句话、几块介绍都在，那一句收起（防：写好了还要关掉再打开才看得到）" \
  "!$N.note() && $N.d('.project-detail-line').textContent === '一句命令开关桌上那盏编出来的台灯' && $N.d('.project-intro')?.innerText.includes('半夜写代码，不想起身')"
menu_entry="$S.\$\$('.menu:not([data-leaving]) .menu-item').find((one) => one.textContent.includes('生成中文介绍'))"
ab eval "$S.\$('.detail-pane .tb [aria-label=\"更多\"]').click()" >/dev/null
expect "「更多」里有「生成中文介绍」" "!!($menu_entry)"
ab eval "$I.problem = '模型的回复不符合要求'; $menu_entry.click()" >/dev/null
expect "点它：原来那份还在，下面写正在重新生成（防：一点就把旧的抹掉，写不成就什么都没了）" \
  "$N.said() === '正在重新生成中文介绍，完成后可对照新旧两份' && !!$N.d('.project-intro') && $N.toast() === '正在生成中文介绍，完成后显示在详情中'"
ab eval "$pace.step('intros')" >/dev/null
expect "没写成：写明原因、能重试，原来那份还在" \
  "$N.said() === '未能生成中文介绍：模型的回复不符合要求' && $N.act()?.textContent === '重试' && !!$N.d('.project-intro')"
ab eval "$I.problem = null; $I.written = { ...$I.written, line: '重新写过的一句话' }; $N.act().click()" >/dev/null
expect "点「重试」：又在写" "$N.said() === '正在重新生成中文介绍，完成后可对照新旧两份' && !$N.act()"
ab eval "$pace.release('intros')" >/dev/null
expect "写好了先摆出新旧两份，原来那份没动（防：没看过就换掉了）" "!$N.note() && $N.d('.intro-draft')?.innerText.includes('重新写过的一句话') \
  && $N.d('.project-detail-line').textContent === '一句命令开关桌上那盏编出来的台灯'"
ab eval "$N.put({ phase: 'unset', problem: null })" >/dev/null
expect "没选模型的：写选了模型就有，按钮去选（防：不知道怎么才有介绍）" "$N.said() === '选择模型后，可生成中文介绍' && $N.act()?.textContent === '选择模型'"
ab eval "$N.act().click()" >/dev/null
expect "点「选择模型」：直接到设置「AI 功能」，有「GitHub 项目介绍」这一行" "!!$S.\$('.settings [data-row=\"GitHub 项目介绍\"] .select')"
no_page_errors "项目介绍：点开"
fi

if section 2 设置和侧栏; then
open_settings_page
intro_row() { print -r -- "$T.row('项目介绍-$1')"; }
intro_label() { print -r -- "($(intro_row $1)?.querySelector('.set-label')?.textContent ?? '')"; }
intro_desc() { print -r -- "($(intro_row $1)?.querySelector('.set-desc')?.textContent ?? '')"; }
ab eval "$I.missing = 357" >/dev/null
enter_settings 'AI 功能'
expect "没选模型：写清没有它会怎样，下面不多出一行" \
  "$T.row('GitHub 项目介绍')?.querySelector('.set-desc').textContent === '未选择模型，项目仅显示原有的简介' && !$(intro_row missing)"
ab eval "$T.row('GitHub 项目介绍').querySelector('.select').click()" >/dev/null
gemini="[...document.querySelectorAll('.menu:not([data-leaving]) .menu-item')].find((one) => one.textContent.includes('Gemini 轻量'))"
expect "点下拉（检查自己的准备）" "!!($gemini)"
ab eval "$gemini.click()" >/dev/null
expect "选了：写明项目会自动发给它；以前存的先说几个、大概多少钱（防：几百个悄悄发出去，花了一笔钱）" \
  "$T.row('GitHub 项目介绍').querySelector('.set-desc').textContent === '新项目自动发送给所选模型，生成中文介绍并归类' \
  && $(intro_label missing) === '357 个项目没有中文介绍' && $(intro_desc missing) === '接口费用约 12 元，按低价模型估算，以实际账单为准'"
check "没点「全部生成」以前什么都没发" "$intro_posts.length === 0"
ab eval "$pace.hold('intros'); $(intro_row missing).querySelector('button').click()" >/dev/null
expect "点「全部生成」：写还剩几个，能停" \
  "$(intro_label now) === '正在生成中文介绍，还剩 357 个' && $(intro_row now).querySelector('button')?.textContent === '停止' && !$(intro_row missing)"
ab eval "$pace.step('intros')" >/dev/null
expect "写着：数自己往下走" "$(intro_label now) === '正在生成中文介绍，还剩 337 个'"
ab eval "$(intro_row now).querySelector('button').click()" >/dev/null
expect "点「停止」：剩下的回到「没有中文介绍」，想写再点" "!$(intro_row now) && $(intro_label missing) === '337 个项目没有中文介绍'"
to_tab 模型
ab eval "Object.assign($I, { waiting: 12, filling: 12, failed: 0, stopped: '密钥不对' })" >/dev/null
to_tab 'AI 功能'
expect "停住了：红字写原因，能重试（防：半天不动，不知道要做什么）" "$(intro_label now) === '中文介绍已停止生成，还剩 12 个' && $(intro_desc now) === '密钥不对' \
  && !!$(intro_row now).querySelector('[data-tone=error]') && $(intro_row now).querySelector('button').textContent === '重试'"
ab eval "Object.assign($I, { stopped: null, failed: 3 })" >/dev/null
expect "没写成的另起一行；几行的字左边对齐（防：有标记的和没标记的参差不齐）" "$(intro_label failed) === '3 个项目未能生成中文介绍' && (() => { \
  const lefts = ['now', 'failed', 'missing'].map((one) => $T.box($T.row('项目介绍-' + one).querySelector('.set-label')).left); \
  return lefts.every((one) => Math.abs(one - lefts[0]) < 0.25); })()"

# —— 出了设置：侧栏底部那一行
open_shell "?sources=all&projects=48"
task="document.querySelector('.sb-task [data-task=intros]')"
entries="[...document.querySelectorAll('.menu:not([data-leaving]) .menu-item')]"
online_again="window.__fakeShell.setOnline(false); window.__fakeShell.setOnline(true)"
ab eval "window.__fakeShell.ai.uses.projectIntro = 'm00000001'; $pace.hold('intros'); Object.assign($I, { waiting: 1 }); $online_again" >/dev/null
expect "新收的自己在写：侧栏不占一行（防：每存一个项目底下就闪一行）" \
  "window.__fakeShell.sent.filter((one) => one.path === '/v1/github/intros').length > 1 && !$task"
ab eval "Object.assign($I, { waiting: 40, filling: 39 }); $online_again" >/dev/null
expect "补写以前的：写还剩几个" "$task?.textContent === '正在生成项目介绍，还剩 40 个'"
ab eval "Object.assign($I, { stopped: '密钥不对' })" >/dev/null
expect "停住了：那一行跟着换" "$task?.textContent === '项目介绍已停止生成，还剩 40 个'"
ab eval "document.querySelector('.sb-task').click()" >/dev/null
expect "点它：写着为什么，能重试、取消、去设置" "$entries.map((one) => one.textContent).join() === '重试,取消生成,AI 功能设置' \
  && document.querySelector('.menu:not([data-leaving]) .menu-head')?.textContent === '密钥不对'"
ab eval "${entries}[0].click()" >/dev/null
expect "点「重试」：接着写" "$task?.textContent === '正在生成项目介绍，还剩 40 个'"
menus_gone
ab eval "document.querySelector('.sb-task').click()" >/dev/null
expect "再点它：能停" "$entries.map((one) => one.textContent).join() === '停止生成,AI 功能设置'"
ab eval "${entries}[0].click()" >/dev/null
expect "点「停止生成」：那一行收起来" "!$task && $I.filling === 0 && $I.missing === 39"
no_page_errors "项目介绍：设置和侧栏"
fi
