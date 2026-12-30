# 网页检查：第一次把 GitHub 星标收进来，在首页上一步步走完（GitHub这条线第 19 张；browserCheck.sh 拼进来跑，用 browserCheck.sh 里的 open_shell、$S 和 $pace）。
# 1 从「开始使用」过来：填错、填对、统计、选收哪些、收着、暂停、关掉再开接着、收完点「完成」；2 收着时当场选模型、补写介绍、一个模型都没有时去设置；
# 3 什么时候让开、什么时候不出：在找、贴了网址、在一个分类里、平时新点的几个；要用户去改的（主页私密）说清怎么办。
ab set viewport 1440 900 >/dev/null
start_tools=$(cat <<'JS'
window.__st = (() => {
  const S = window.__shell, F = window.__fakeShell;
  const block = () => S.$('.home-start');
  const step = () => block()?.dataset.step ?? '';
  const text = (el) => el?.innerText.replace(/\s+/g, ' ').trim() ?? '';
  const type = (el, value) => {
    el.focus();
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(el, value);
    el.dispatchEvent(new Event('input', { bubbles: true }));
  };
  const button = (name) => [...(block()?.querySelectorAll('button') ?? [])].find((one) => one.textContent === name);
  const acts = () => [...(block()?.querySelectorAll('.home-start-acts button') ?? [])].map((one) => one.textContent).join('|');
  const need = (name) => block()?.querySelector(`[data-need="${name}"]`);
  const menu = () => [...document.querySelectorAll('.menu:not([data-leaving]) .menu-item')];
  const toast = () => S.$$('.toast:not([data-leaving]) .toast-message').at(-1)?.textContent ?? '';
  const stars = () => [...(block()?.querySelectorAll('.star-sky g') ?? [])];
  const lit = () => stars().filter((one) => one.hasAttribute('data-on')).length;
  const posted = (path, body) => F.sent.some((one) => one.type === 'request' && one.path === path && one.body === JSON.stringify(body));
  const go = (source) => S.$(`.sb-nav [data-source="${source}"]`).click();
  return {
    S, F, block, step, text, type, button, acts, need, menu, toast, lit, stars, posted, go,
    title: () => text(block()?.querySelector('h2')), field: () => block()?.querySelector('input'),
    count: () => text(block()?.querySelector('.home-start-count')), note: () => text(block()?.querySelector('.home-start-words > p:last-of-type')),
  };
})(); true
JS
)
G=window.__st
X="window.__fakeShell.stars"
# 有 30 个项目、正在收 128 个里剩下的 86 个：先摆好再点进 GitHub
open_going() {
  local more=${1:-"{}"}  # 上一回走到哪记在本机网页里，先清掉：当成头一回
  open_shell "?sources=all&projects=30"
  ab eval "$start_tools" >/dev/null
  ab eval "$pace.hold('stars'); localStorage.removeItem('github-start'); \
    Object.assign($X, { stage: 'following', on: true, user: 'made-up-reader', total: 128, got: 42, left: 86, ...$more }); $G.go('github')" >/dev/null
}

# 从侧栏「开始使用」点「收藏 GitHub 星标」过去
from_list() {
  ab eval "$S.\$('[data-start] .sb-task').click()" >/dev/null
  expect "「开始使用」里有「收藏 GitHub 星标」" "$G.menu().some((one) => one.querySelector('.menu-name')?.textContent === '收藏 GitHub 星标')"
  ab eval "$G.menu().find((one) => one.querySelector('.menu-name')?.textContent === '收藏 GitHub 星标').click()" >/dev/null
}

if section 1 从填用户名到收完; then
open_shell "?sources=all&projects=0&start"
ab eval "$start_tools" >/dev/null
check "一个项目都没有：侧栏不列 GitHub（收进第一个才出现）" "!$S.\$('.sb-nav [data-source=github]')"
from_list
expect "点它：到 GitHub 首页，侧栏列出这一行，框就在眼前（防：第一次用的人根本找不到从哪开始）" \
  "$G.step() === 'ask' && !!$G.field() && $S.\$('.sb-nav [data-source=github]')?.getAttribute('aria-current') === 'page' || $G.step()"
check "说清要不要登录；没填时按不了；不另说「尚无项目」（防：一页上两处说法）" "$G.text($G.block()).includes('不需要登录') && $G.button('开始统计').disabled && !$S.\$('.empty-state')"
ab eval "$G.type($G.field(), 'no-such-reader')" >/dev/null
ab eval "$G.button('开始统计').click()" >/dev/null
expect "没有这个用户：就地红字写为什么，填的还在（防：要重新填一遍）" "$G.block().querySelector('[role=alert]')?.textContent === 'GitHub 上没有「no-such-reader」这个用户，请核对后重试' \
  && $G.field().value === 'no-such-reader' && $G.field().getAttribute('aria-invalid') === 'true'"
ab eval "$G.type($G.field(), 'https://github.com/made-up-reader')" >/dev/null
expect "一改字，红字收起来" "!$G.block().querySelector('[role=alert]')"
ab eval "$pace.hold('stars'); $X.kept = 0; $G.button('开始统计').click()" >/dev/null
expect "正在核对：按钮转圈、框点不了（防：连按几下发好几回）" "$G.button('开始统计')?.getAttribute('aria-busy') === 'true' && $G.field().disabled"
ab eval "$pace.step('stars')" >/dev/null
expect "有这个人：换成正在统计（检查自己的准备）" "$G.step() === 'counting' && $G.title() === '正在统计 made-up-reader 的星标' || $G.step()"
ab eval "$X.counted = 420" >/dev/null
expect "数到几个跟着变，能更换用户名（防：几千个要数一会儿，像卡住了；填成别人的只能干等）" "$G.count() === '420 个' && $G.acts() === '更换用户名' || $G.count()"
ab eval "$pace.release('stars')" >/dev/null
expect "数完：说一共几个，让用户选，不自己开始收" "$G.step() === 'choosing' && $G.count() === '128 个' && $G.acts() === '全部收藏|仅收藏以后标星的|更换用户名' && $X.left === 0 \
  || $G.count() + $G.acts()"
ab eval "$pace.hold('stars'); $G.button('全部收藏').click()" >/dev/null
expect "点「全部收藏」：还在这一块里，写收了几个、一共几个" "$G.posted('/v1/github/stars/start', { all: true }) && $G.step() === 'running' && $G.count() === '0 / 128' \
  && $G.block().querySelector('[role=progressbar]')?.getAttribute('aria-valuemax') === '128' || $G.step() + $G.count()"
check "刚开始一颗星都没亮" "$G.lit() === 0"
ab eval "Object.assign($X, { got: 64, left: 64 })" >/dev/null
expect "收到一半：数字跟着走，星亮了一半上下" "$G.count() === '64 / 128' && $G.lit() > 0 && $G.lit() < $G.stars().length \
  || $G.count() + ' ' + $G.lit()"
ab eval "Object.assign($X, { paused: 'GitHub 限制了访问频率', pausedUntil: new Date(new Date().setHours(23, 58, 0, 0)).toISOString() })" >/dev/null
expect "停着等的时候写为什么、几点接着（防：半天不动，以为坏了）" "$G.note() === 'GitHub 限制了访问频率，23:58 自动继续' || $G.note()"
ab eval "$X.paused = null; $G.button('暂停').click()" >/dev/null
expect "暂停：后台记下，说还剩几个、新标星的也先不收" "$X.on === false && $G.step() === 'paused' && $G.note().includes('其余 64 个尚未收藏') && $G.note().includes('新标星的也暂不收藏') || $G.note()"
ab eval "$G.button('继续收藏').click()" >/dev/null
expect "继续：接着收" "$X.on === true && $G.step() === 'running'"
ab eval "$G.go('x')" >/dev/null
expect "去看推文（检查自己的准备）" "!$G.block()"
ab eval "Object.assign($X, { got: 125, left: 3 })" >/dev/null
from_list
expect "离开再回来：从收着的那一步接着，只剩几个也还在（防：换一页就不见了，不知道收没收完）" "$G.step() === 'running' && $G.count() === '125 / 128' || $G.step() + $G.count()"
ab eval "Object.assign($X, { got: 128, left: 0 })" >/dev/null
expect "收完：说清以后标星的自动收，等用户点「完成」" "$G.step() === 'done' && $G.count() === '128 个' && $G.acts() === '完成' && $G.note().includes('自动收藏') || $G.step() + $G.note()"
check "星全亮了" "$G.lit() > 0 && $G.lit() === $G.stars().length || String($G.lit())"
ab eval "$G.button('完成').click()" >/dev/null
expect "点「完成」：这一块收走，不再记着" "!$G.block() && localStorage.getItem('github-start') === null"
no_page_errors "GitHub 引导：从填用户名到收完"
fi

if section 2 收着时选模型; then
open_going
expect "收着：两行说还缺什么，各有一颗「选择模型」" "$G.step() === 'running' \
  && ['中文介绍', '封面'].every((name) => $G.need(name)?.querySelector('button')?.textContent === '选择模型' && !('done' in $G.need(name).dataset))"
check "下面那条「没有中文介绍」不再说一遍（防：一页上两处说同一件事）" "!$S.\$('.home-notice')"
ab eval "$G.need('中文介绍').querySelector('button').click()" >/dev/null
expect "点「选择模型」：当场弹出能选的，最下面能去设置（防：被带去设置，回不来原来那一步）" \
  "$G.menu().some((one) => one.textContent.includes('Gemini 轻量')) && $G.menu().at(-1)?.textContent === '更多选项' && !$S.\$('.settings') \
  || $G.menu().map((one) => one.textContent).join()"
ab eval "$G.menu().find((one) => one.textContent.includes('Gemini 轻量')).click()" >/dev/null
expect "选好：记下、说一声，还在这一页；那一行改成早收的几个还没有介绍" "!!$G.F.ai.uses.projectIntro && $G.toast() === '已选择 Gemini 轻量' && $G.step() === 'running' \
  && /^\\d+ 个较早收藏的项目尚未生成。$/.test($G.need('中文介绍').querySelector('b + span').textContent) || $G.toast() + $G.text($G.need('中文介绍'))"
ab eval "$G.need('中文介绍').querySelector('button').click()" >/dev/null
expect "点「生成介绍」：补写早收的" "$G.posted('/v1/github/intros', { action: 'fill' }) \
  || $G.F.sent.some((one) => one.path === '/v1/github/intros' && one.body?.includes('fill'))"
ab eval "$G.F.ai.models = []; $G.F.ai.uses = {}; $G.need('封面').querySelector('button').click()" >/dev/null
expect "一个能用的都没有：到设置「模型」去添加（防：弹出一个空菜单）" "!!$S.\$('.settings[data-tab=\"模型\"]') && $G.menu().length === 0"
no_page_errors "GitHub 引导：收着时选模型"
fi

if section 3 什么时候让开; then
open_going
expect "正收着（检查自己的准备）" "$G.step() === 'running'"
ab eval "$G.type($S.\$('.home-find-input'), '网页')" >/dev/null
expect "在找：让开，先看找到的" "!$G.block() && $S.\$\$('.home-tile').length > 0"
ab eval "$G.type($S.\$('.home-find-input'), 'https://github.com/made-up/not-yet')" >/dev/null
expect "贴着网址：让给「收藏此项目」" "!$G.block() && $G.text($S.\$('.empty-state')).includes('收藏此项目')"
ab eval "$G.type($S.\$('.home-find-input'), '')" >/dev/null
expect "清掉：又出来" "$G.step() === 'running'"
ab eval "$S.\$\$('.home-cat')[1].click()" >/dev/null
expect "在一个分类里：让开" "!$G.block()"

open_going "{ got: 0, left: 3 }"
expect "平时新点的三个：不出这一块（防：每标一个星就占掉半屏）" "$S.\$\$('.home-tile').length > 0 && !$G.block()"
ab eval "Object.assign($X, { left: 80 }); $G.go('x')" >/dev/null
ab eval "$G.go('github')" >/dev/null
expect "一下子剩八十个：出来" "$G.step() === 'running'"
ab eval "Object.assign($X, { trouble: 'hidden' })" >/dev/null
expect "主页私密：说清怎么办，能去设置、能重试" "$G.step() === 'stuck' && $G.note().includes('主页可能设为私密') && $G.acts() === '前往设置|重试' || $G.step() + $G.note()"
ab eval "$G.button('前往设置').click()" >/dev/null
expect "「前往设置」：直接到「GitHub 星标」" "$S.\$('.settings') && $S.\$('.list-pane .tb-h')?.textContent === 'GitHub 星标' || $S.\$('.list-pane .tb-h')?.textContent"
no_page_errors "GitHub 引导：什么时候让开"
fi
