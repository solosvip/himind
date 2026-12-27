# 网页检查：翻译（browserCheck.sh 拼进来跑，接在 comments.sh 后面、用 browserCheck.sh 里的 open_shell 和 $S；第 1 段第 23 张工单）。
# 编一条外文的对话换上（第一条英文、引用日文、推文串、作者补充、别人的英文和中文评论），看：外文的出「翻译」、中文的不出；
# 点一次翻第一条、推文串、引用、作者补充，别人的评论不动、各自点；翻好标「译」能切回原文；列表那一行换成译文标「译」；
# 没选模型提示条带「去设置」到 AI 功能；模型那边没成说原因、那一行变「重试翻译」。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell ""
ab eval "$(cat <<'JS'
window.__tr = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$, $$ = S.$$;
  const post = (it, id, handle, text, extra = {}) => ({ id, url: `https://x.com/${handle}/status/${id}`, author_handle: handle, author_name: handle, text, published_at: it.published_at, media: [], quote: [], ...extra });
  const foreign = (it, id, handle, text, extra = {}) => post(it, id, handle, text, { translatable: true, ...extra });
  // more：多一条中文的作者补充（看「还在翻的时候这条又变了」时用，它画出来了就是新要的那回详情画好了）
  const conversation = (it, more = false) => ({
    id: it.id, source: 'x', url: it.url, saved_at: it.saved_at, file: '/Users/me/himind资料库/收藏/X/内容.md',
    root: foreign(it, 'r', it.author_handle, 'Hello world from the author', { quote: [foreign(it, 'q', 'erin', 'こんにちは、引用です')] }),
    thread: [foreign(it, 't', it.author_handle, 'Second post in the thread')],
    comments: [
      { post: foreign(it, 'a', it.author_handle, 'Author adds a note'), by_author: true, replies: [] },
      { post: foreign(it, 'b', 'bob', 'Nice idea from bob'), by_author: false, replies: [] },
      { post: post(it, 'c', 'carol', '中文的评论'), by_author: false, replies: [] },
      ...(more ? [{ post: post(it, 'e', it.author_handle, '作者又补了一句中文的'), by_author: true, replies: [] }] : []),
    ],
  });
  const at = (id) => $(`.detail-pane [data-post-id="${id}"]`);
  const line = (id) => (id === 'r' ? $('.detail-pane .tweet-detail > .td-translate') : at(id)?.querySelector('.td-translate'));
  const state = (id) => line(id)?.dataset.translate ?? null;
  const button = (id) => line(id)?.querySelector('button');
  const text = (id) => (id === 'r' ? $('.detail-pane .tweet-detail-text') : at(id)?.querySelector('.tw-text'))?.textContent ?? null;
  const asks = () => F().sent.filter((m) => m.type === 'request' && m.path === '/v1/items/translate').map((m) => m.body);
  const toasts = () => $$('.toast:not([data-leaving]) .toast-message').map((t) => t.textContent);
  const toastButton = (label) => $$('.toast:not([data-leaving]) button').find((b) => b.textContent === label);
  const blue = () => { const probe = document.createElement('i'); probe.style.color = 'var(--c-x-blue)'; document.body.append(probe); const c = getComputedStyle(probe).color; probe.remove(); return c; };
  return { conversation, line, state, button, text, asks, toasts, toastButton, blue };
})();
JS
)" >/dev/null
R=window.__tr
first="window.__fakeShell.items[0]"
ab eval "window.__fakeShell.setDetail($first.id, $R.conversation($first)); $S.rows()[0].click()" >/dev/null
expect "打开一条外文的：第一条、推文串、作者补充下面都是「翻译」" "$R.state('r') === 'idle' && $R.state('t') === 'idle' && $R.state('a') === 'idle' && $R.button('r').textContent === '翻译'"
check "中文的评论下面没有「翻译」（防：中文的也出一个点了没用的按钮）" "$R.state('c') === null"
check "「翻译」是 X 的蓝字，紧跟在正文下面（防：放到配图、引用的下面，长的要滚到底才看得到）" "getComputedStyle($R.button('r')).color === $R.blue() && $R.line('r').previousElementSibling?.classList.contains('tweet-detail-text')"

# 先压着不回，看完「正在翻译」再放开：机器慢时也看得到（待定第 55 张）
ab eval "$pace.hold('translate'); $R.button('r').click()" >/dev/null
expect "点「翻译」：这一组都写「正在翻译」、前面一颗呼吸的点、点不了（防：连点几下问好几回模型）" "$R.state('r') === 'running' && $R.state('t') === 'running' && $R.button('r').getAttribute('aria-disabled') === 'true' && !!$R.button('r').querySelector('.status-dot[data-state=running]')"
check "发给后台的是这一条、part 是 main" "$R.asks().at(-1) === JSON.stringify({ id: $first.id, part: 'main' })"
# 还在翻的时候这条又变了（作者又补了一句，后台推来「这条变了」，详情重要一回）：真后台翻完才存译文，这时拿到的还是原文，照样「正在翻译」。
# 新的作者补充画出来了，就是新要的那回详情画好了（待定 88：假外框原来一点就存译文，这时详情就成了「翻好了」）
ab eval "window.__fakeShell.setDetail($first.id, $R.conversation($first, true))" >/dev/null
expect "还在翻的时候这条又变了、详情重要了一回：照样写「正在翻译」（防：没翻完就显示成翻好了，或者变回「翻译」又能点）" "$R.text('e') === '作者又补了一句中文的' && $R.state('r') === 'running' && $R.state('t') === 'running' && $R.state('e') === null"
ab eval "$pace.release('translate')" >/dev/null
expect "翻好了：第一条、推文串、作者补充换成中文" "$R.text('r') === '译文：Hello world from the author' && $R.text('t') === '译文：Second post in the thread' && $R.text('a') === '译文：Author adds a note'"
check "引用的那条也翻了（防：引用的外文还留着没翻）" "document.querySelector('.detail-pane .td-quote-text')?.textContent === '译文：こんにちは、引用です'"
check "翻好的那几条下面是「译」小标和「显示原文」" "['r', 't', 'a'].every((id) => $R.state(id) === 'translated' && $R.line(id).querySelector('.tw-translated')?.textContent === '译' && $R.button(id).textContent === '显示原文')"
check "只问了模型一回" "window.__fakeShell.translate.asked === 1"
check "列表那一行换成译文（防：列表里还是外文）；「译」字标记只在详情里（界面整理第 02 张）" "$S.rows()[0].querySelector('.item-row-lead')?.textContent === '译文：Hello world from the author' \
  && !$S.rows()[0].querySelector('.tw-translated')"

ab eval "$R.button('r').click()" >/dev/null
expect "点「显示原文」：第一条和它引用的换回原文，那一行写「显示译文」" "$R.text('r') === 'Hello world from the author' && document.querySelector('.detail-pane .td-quote-text')?.textContent === 'こんにちは、引用です' && $R.button('r').textContent === '显示译文'"
check "只切点的那一条：推文串还是中文（防：点一条，整页都换回原文）" "$R.text('t') === '译文：Second post in the thread'"
check "切回原文不再问后台（原文本来就在）" "window.__fakeShell.translate.asked === 1 && $R.asks().length === 1"
ab eval "$R.button('r').click()" >/dev/null
expect "点「显示译文」：又是中文" "$R.text('r') === '译文：Hello world from the author' && $R.state('r') === 'translated'"

# —— 别人的评论各自点
ab eval "document.querySelector('.replies-toggle')?.click()" >/dev/null
expect "展开其他人的评论：bob 的还是原文、下面是「翻译」（防：点第一条的「翻译」把别人的评论也翻了）" "$R.text('b') === 'Nice idea from bob' && $R.state('b') === 'idle'"
ab eval "$R.button('b').click()" >/dev/null
expect "点 bob 那条的「翻译」：只翻它，发给后台的 part 是它的编号" "$R.text('b') === '译文：Nice idea from bob' && $R.asks().at(-1) === JSON.stringify({ id: $first.id, part: 'b' })"

# —— 还没选模型、模型那边没成
second="window.__fakeShell.items[1]"
ab eval "window.__fakeShell.ai.uses = {}; window.__fakeShell.setDetail($second.id, $R.conversation($second)); $S.rows()[1].click()" >/dev/null
expect "换一条外文的：第一条下面是「翻译」" "$R.state('r') === 'idle' && $S.\$('.detail-pane .tweet-detail-text')?.textContent === 'Hello world from the author'"
ab eval "$R.button('r').click()" >/dev/null
expect "还没给外文翻译选模型：提示条说清楚，带「去设置」" "$R.toasts().some((t) => t.startsWith('尚未选择翻译模型')) && !!$R.toastButton('打开设置')"
check "那一行还是「翻译」（防：没选模型也写成「重试翻译」，以为是模型坏了）" "$R.state('r') === 'idle'"
ab eval "$R.toastButton('打开设置').click()" >/dev/null
expect "点「去设置」：打开设置的 AI 功能那一页" "$S.title() === 'AI 功能' && !!document.querySelector('.settings[data-tab=\"AI 功能\"]')"
ab eval "window.__fakeShell.ai.uses = { translate: 'm00000001' }; document.querySelector('.sb [data-leave]').click()" >/dev/null
expect "选好模型点「返回」：回到刚才那一条，还是「翻译」（防：去了趟设置，回来要重新找那一条）" "$R.state('r') === 'idle' && $S.\$('.detail-pane .tweet-detail-text')?.textContent === 'Hello world from the author'"
ab eval "window.__fakeShell.translate.fail = '模型那边说：额度用完了'; $R.button('r').click()" >/dev/null
expect "模型那边没成：提示条说原因，那一行变「重试翻译」" "$R.toasts().some((t) => t === '翻译失败：模型那边说：额度用完了') && $R.state('r') === 'failed' && $R.button('r').textContent === '重试翻译'"
check "没翻成的不显示半份中文" "$R.text('r') === 'Hello world from the author' && $R.text('t') === 'Second post in the thread'"
ab eval "window.__fakeShell.translate.fail = null; $R.button('r').click()" >/dev/null
expect "再点「重试翻译」：翻好了" "$R.text('r') === '译文：Hello world from the author' && $R.state('r') === 'translated'"

# —— 翻好一段换一段：一篇长文，假后台停住，叫它「又翻好了几段」（translate.advance），看换上的、翻到几成、正在读的那行动没动、断在半路
third="window.__fakeShell.items[2]"
ab eval "$(cat <<'JS'
window.__flow = (() => {
  const F = () => window.__fakeShell, R = window.__tr, $ = window.__shell.$;
  const it = F().items[2];
  const LONG = 'Small tools survive because they do one thing and get out of the way. '
    + 'The trick is to notice the moment when a helper starts asking for attention, and to cut it back before it grows a settings page.';
  const blocks = Array.from({ length: 30 }, (_, k) => ({ kind: 'paragraph', text: `Paragraph ${k + 1}. ${LONG}` }));
  const root = { id: 'r', url: 'https://x.com/alice/status/1', author_handle: 'alice', author_name: 'alice', text: 'https://x.com/i/article/1',
    published_at: it.published_at, media: [], quote: [], translatable: true, article: { title: 'How I ship small tools', cover: null, blocks } };
  const put = () => F().setDetail(it.id, { id: it.id, source: 'x', url: it.url, saved_at: it.saved_at,
    file: '/Users/me/himind资料库/收藏/X/内容.md', root, thread: [], comments: [] });
  const line = () => $('.detail-pane .td-translate');
  const bar = () => line()?.querySelector('[role=progressbar]');
  const para = (k) => [...document.querySelectorAll('.detail-pane p')].find((p) => p.textContent.includes(`Paragraph ${k}.`) || p.textContent === `第 ${k} 段`);
  const pane = () => { let n = line(); while (n && !/auto|scroll/.test(getComputedStyle(n).overflowY)) n = n.parentElement; return n; };
  const badge = () => $('.translate-badge');
  const box = (el) => el.getBoundingClientRect();
  return { it, put, line, bar, para, pane, badge, box, note: () => line()?.querySelector('.td-translate-note')?.textContent ?? null };
})();
window.__fakeShell.translate.say = (text) => { const k = /Paragraph (\d+)/.exec(text)?.[1]; return k ? `第 ${k} 段` : '我怎么做小工具'; };
window.__flow.put(); window.__shell.rows()[2].click()
JS
)" >/dev/null
W=window.__flow
expect "打开一篇英文长文：「翻译」" "$W.line()?.dataset.translate === 'idle' && !!$W.para(1)"
ab eval "$pace.hold('translate'); $W.line().querySelector('button').click()" >/dev/null
expect "刚点：正在翻译（检查自己的准备）" "$W.line()?.dataset.translate === 'running' && !$W.badge()"
ab eval "window.__fakeShell.translate.advance($W.it.id, 4)" >/dev/null
expect "翻好四段：这四段当场换成中文，后面的先是原文（防：全部翻完才显示）" \
  "$W.para(3)?.textContent === '第 3 段' && $W.para(4)?.textContent.startsWith('Paragraph 4.') && $W.line()?.dataset.translate === 'running'"
check "写着翻到百分之几，后面一条一样长短的进度条" \
  "/^正在翻译\\d+%\$/.test($W.line().textContent) && $W.bar()?.getAttribute('aria-valuenow') === $W.line().dataset.percent && Number($W.line().dataset.percent) > 5"
ab eval "$W.pane().scrollTop = $W.pane().scrollTop + $W.box($W.para(15)).top - 300" >/dev/null
expect "往下读、「翻译」那一行滚出去了：工具栏上有一个小的进度，写的一样" "$W.badge()?.textContent === $W.line().dataset.percent + '%'"
ab eval "window.__was = $W.box($W.para(16)).top; window.__high = $W.pane().scrollHeight; window.__fakeShell.translate.advance($W.it.id, 11)" >/dev/null
expect "上面又有几段换成短的中文（检查自己的准备）" "$W.para(10)?.textContent === '第 10 段' && $W.pane().scrollHeight < window.__high - 100"
check "正在读的那一段停在原处（防：上面变短，正在读的字被带走）" "Math.abs($W.box($W.para(16)).top - window.__was) <= 1"
expect "工具栏上的数跟着变" "$W.badge()?.textContent === $W.line().dataset.percent + '%' && Number($W.line().dataset.percent) > 25"
ab eval "$W.badge().querySelector('button').click()" >/dev/null
expect "点它：滑回「翻译」那一行，工具栏上的收走" "!$W.badge() && $W.box($W.line()).top > 0 && $W.box($W.line()).top < innerHeight"
ab eval "window.__fakeShell.translate.fail = '模型那边说：额度用完了'; $pace.release('translate')" >/dev/null
expect "断在半路：翻好的留着，写「已翻译百分之几」和「继续翻译」，提示条说原因（防：白翻了，又从头来）" "$W.line()?.dataset.translate === 'paused' && $W.note() === '已翻译 ' + $W.line().dataset.percent + '%' \
  && $W.line().querySelector('button').textContent === '继续翻译' && $W.para(10)?.textContent === '第 10 段' && $R.toasts().includes('翻译中断：模型那边说：额度用完了。已翻译的部分已保留')"
check "停下了没有进度条、工具栏上也没有" "!$W.bar() && !$W.badge()"
ab eval "window.__fakeShell.translate.fail = null; $W.line().querySelector('button').click()" >/dev/null
expect "点「继续翻译」：剩下的翻完，换成「显示原文」，进度收走" "$W.line()?.dataset.translate === 'translated' && $W.para(30)?.textContent === '第 30 段' && !$W.bar()"
ab eval "window.__fakeShell.translate.say = null" >/dev/null
no_page_errors "翻译"
