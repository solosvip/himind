# 网页检查：收藏菜单里的「整理提示词」和设置里那一行（browserCheck.sh 拼进来跑，提示词第 01 张；用 browserCheck.sh 的 open_shell、$S、$pace）。
# 1 右键：没选模型指路去设置、选了说正在整理、整理完说几条、没有的和没成的说为什么、停下来等的也说一声、几条一起先问；
# 2 没放出来（?live）时菜单、设置里都没有。假后台记在内存里（fakePrompts.ts）。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 1600 >/dev/null
P=window.__pg
G=window.__fakeShell.prompts
prompt_helpers() {
  ab eval "$(cat <<'JS'
window.__pg = (() => {
  const S = window.__shell, F = window.__fakeShell;
  const rowOf = (id) => S.$('.list-pane .item-row[data-item-id="' + id + '"]');
  const ids = () => S.rows().slice(0, 3).map((row) => Number(row.dataset.itemId));
  const right = (id) => {
    const r = rowOf(id).getBoundingClientRect();
    rowOf(id).dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: r.left + 40, clientY: r.top + 20 }));
  };
  const menu = () => S.$$('.menu:not([data-leaving]) .menu-item');
  const names = () => menu().map((one) => one.querySelector('.menu-name')?.textContent);
  const pick = (name = '整理提示词') => menu().find((one) => one.querySelector('.menu-name')?.textContent === name).click();
  const toasts = () => S.$$('.toast:not([data-leaving])');
  const said = () => toasts().at(-1)?.querySelector('.toast-message').textContent ?? null;
  const act = () => toasts().at(-1)?.querySelector('button') ?? null;
  const asked = () => F.sent.filter((one) => one.type === 'request' && one.path === '/v1/prompts/gather').map((one) => JSON.parse(one.body).id);
  const dialog = () => S.$('.confirm-backdrop:not([data-leaving]) .confirm');
  const answer = (label) => [...dialog().querySelectorAll('.confirm-actions button')].find((one) => one.textContent === label).click();
  const setting = () => S.$('.settings [data-row="整理提示词"]');
  const desc = () => setting()?.querySelector('.set-desc')?.textContent ?? null;
  return { rowOf, ids, right, names, pick, said, act, asked, dialog, answer, setting, desc };
})(); true
JS
)" >/dev/null
}
# 右键第几条、点「整理提示词」；找完什么样先摆好
gather_as() {
  ab eval "$G.outcome = $1; $P.right(window.__ids[$2])" >/dev/null
  expect "右键（检查自己的准备）" "$P.names().includes('整理提示词')"
  ab eval "$P.pick()" >/dev/null
}
two_steps() { ab eval "$pace.step('prompts'); $pace.step('prompts')" >/dev/null; }

if section 1 右键; then
open_shell ""
prompt_helpers
expect "列表在（检查自己的准备）" "$S.rows().length > 3"
ab eval "window.__ids = $P.ids(); $P.right(window.__ids[0])" >/dev/null
expect "右键有「整理提示词」，挨着「存到知识库」" "$P.names().indexOf('整理提示词') === $P.names().indexOf('存到知识库') + 1"
ab eval "$P.pick()" >/dev/null
expect "没选模型：说没选，按钮去选（防：点了没反应）" "$P.said() === '未选择整理提示词的模型' && $P.act()?.textContent === '选择模型'"
ab eval "$P.act().click()" >/dev/null
expect "点它：到设置「AI 功能」，有「整理提示词」这一行，写着没选会怎样" "$P.desc() === '未选择模型，无法整理提示词'"
ab eval "$P.setting().querySelector('.select').click()" >/dev/null
expect "点下拉（检查自己的准备）" "$P.names().includes('Gemini 轻量')"
ab eval "$P.pick('Gemini 轻量')" >/dev/null
expect "选上了：自动归类还没选，写着不会自己认（防：写着「自动找出」，一直等不到）" \
  "window.__fakeShell.ai.uses.promptGather === 'm00000001' && $P.desc() === '未选择自动归类的模型，新收藏中的提示词不会自动识别'"
ab press Escape >/dev/null
expect "按 Esc 回到列表（检查自己的准备）" "!!$P.rowOf(window.__ids[0]) && !$P.setting()"

ab eval "$pace.hold('prompts')" >/dev/null
gather_as "{ phase: 'done', made: 3 }" 0
expect "点了：说正在整理、完成后在哪看，叫后台整理的就是这一条" \
  "$P.said() === '正在整理提示词，完成后显示在「提示词」中' && $P.asked().at(-1) === window.__ids[0]"
two_steps
expect "整理完：说整理出几条（防：做完了一声不吭，不知道成没成）" "$P.said() === '已整理出 3 条提示词'"
gather_as "{ phase: 'done', made: 0, none: '只讲了思路，没有给出全文' }" 1
two_steps
expect "一条都没有：照实说，写明为什么" "$P.said() === '未找到可直接复制的提示词：只讲了思路，没有给出全文'"
gather_as "{ phase: 'failed', problem: '模型的回复不符合要求' }" 1
ab eval "$G.put(window.__ids[1], { phase: 'waiting', problem: '模型繁忙，稍后自动继续' })" >/dev/null
expect "停下来等的：说为什么、还会自己接着来" "$P.said() === '提示词尚未整理完成：模型繁忙，稍后自动继续'"
two_steps
expect "没成的：写明原因" "$P.said() === '提示词整理失败：模型的回复不符合要求'"

ab eval "window.__n = $P.asked().length;
  $P.rowOf(window.__ids[1]).dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, metaKey: true }))" >/dev/null
expect "再选上一条（检查自己的准备）" "$S.rows().filter((row) => row.hasAttribute('data-selected')).length === 2"
gather_as "{ phase: 'done', made: 2 }" 1
expect "几条一起：先问，写着几条、用哪个模型、每条会发什么（防：不小心全选了，悄悄花一大笔钱）" \
  "$P.dialog()?.querySelector('.confirm-title').textContent === '整理 2 条收藏中的提示词？' && $P.dialog().querySelector('.facts').textContent === '使用模型Gemini 轻量' \
  && $P.dialog().querySelector('.confirm-detail').textContent.includes('图片和视频会下载到本机')"
ab eval "$P.answer('取消')" >/dev/null
expect "取消：一条都没发" "!$P.dialog() && $P.asked().length === window.__n"
gather_as "{ phase: 'done', made: 2 }" 1
expect "再问（检查自己的准备）" "!!$P.dialog()"
ab eval "$P.answer('开始整理')" >/dev/null
expect "确认：两条都排上，说一句" "$P.asked().length === window.__n + 2 && $P.said() === '正在整理 2 条收藏中的提示词，完成后显示在「提示词」中'"
ab eval "$pace.release('prompts')" >/dev/null
expect "全整理完才说，合成一句（防：几十条一条条往外弹）" "$P.said() === '已从 2 条收藏中整理出 4 条提示词'"
no_page_errors "整理提示词：右键"
fi

if section 2 没放出来; then
open_shell "?live"
prompt_helpers
expect "照正式版的样子（检查自己的准备）" "$S.rows().length > 3 && !$G.shown"
ab eval "$P.right($P.ids()[0])" >/dev/null
expect "右键没有「整理提示词」，别的都在（防：没做完的先露出来）" "$P.names().includes('存到知识库') && !$P.names().includes('整理提示词')"
ab press Escape >/dev/null
ab eval "$S.\$('[data-foot=settings]').click()" >/dev/null
expect "进了设置（检查自己的准备）" "!!$S.\$('.sb [data-tab=\"AI 功能\"]')"
ab eval "$S.\$('.sb [data-tab=\"AI 功能\"]').click()" >/dev/null
expect "设置里也没有这一行，别的功能都在" "!!$S.\$('.settings [data-row=\"GitHub 项目介绍\"]') && !$P.setting()"
no_page_errors "整理提示词：没放出来"
fi
